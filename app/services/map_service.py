"""Map endpoints: public-only points and query-bound clusters."""
from __future__ import annotations

import math
import time
import uuid
from collections import OrderedDict
from dataclasses import dataclass
from threading import Lock
from typing import Any

from app.api.errors import ApiError, data_unavailable
from app.api.pagination import _fingerprint, decode_cursor, page_info
from app.schemas.generated import (
    ListingCluster,
    ListingMapPage,
    ListingSelection,
    PublicListing,
    SchoolCluster,
    SchoolMapPage,
    SchoolMapPoint,
    SchoolPage,
)
from app.services import listing_service, school_service
from app.services.config_service import config_value


@dataclass(frozen=True)
class _ClusterSnapshot:
    ids: list[Any]
    fingerprint: str
    expires_at: float


_CLUSTERS: OrderedDict[str, _ClusterSnapshot] = OrderedDict()
_CLUSTER_LOCK = Lock()
_CLUSTER_TTL_SECONDS = 3600


def _discard_expired_clusters(now: float) -> None:
    # Call under _CLUSTER_LOCK. All entries use the same TTL and are inserted
    # in clock order, so a pan needn't scan all of the user's active clusters.
    while _CLUSTERS:
        oldest = next(iter(_CLUSTERS.values()))
        if oldest.expires_at >= now:
            break
        _CLUSTERS.popitem(last=False)


def _threshold() -> int:
    from app.core.config import get_settings

    return int(config_value("map.listing_threshold", get_settings().listing_map_threshold))


def _school_threshold() -> int | None:
    """Independent school threshold; never fall back to the listing threshold."""
    from app.core.config import get_settings

    value = config_value("map.school_threshold", get_settings().school_map_threshold)
    if value is None:
        return None
    try:
        threshold = int(value)
    except (TypeError, ValueError):
        return None
    return threshold if threshold >= 1 else None


def _grid_key(latitude: float, longitude: float, zoom: float) -> tuple[int, int]:
    pixels = 256 * 2 ** min(zoom, 52)
    lat = math.radians(max(-85.05112878, min(85.05112878, latitude)))
    return (
        math.floor((longitude + 180) / 360 * pixels / 72),
        math.floor((1 - math.asinh(math.tan(lat)) / math.pi) / 2 * pixels / 72),
    )


def _points(models: list[PublicListing]) -> list[tuple[float, float, str]]:
    points: list[tuple[float, float, str]] = []
    for model in models:
        if model.location is None:
            continue
        points.append(
            (
                float(model.location.latitude),
                float(model.location.longitude),
                str(getattr(model.id, "root", model.id)),
            )
        )
    return points


def listing_map(
    selection: ListingSelection,
    bounds: Any,
    zoom: float,
    *,
    subject: str | None,
    limit: int,
    cursor: str | None,
) -> ListingMapPage:
    request_context = {
        "operation": "map.listings",
        "subject": subject or "anonymous",
        "selection": selection.model_dump(mode="json", warnings=False),
        "bounds": bounds.model_dump(mode="json", warnings=False),
        "zoom": zoom,
    }
    offset = decode_cursor(request_context, cursor)
    # Cursor offsets, totals and cluster counts must all refer to the same
    # set of visible markers, even when the source contains unmappable rows.
    models = [
        model for model in listing_service.public_listings(selection, subject=subject, bounds=bounds)
        if model.location is not None
    ]
    items: list[dict[str, Any]] = []
    groups: dict[Any, list[PublicListing]] = {}
    cluster = len(models) > _threshold()
    # Beyond double precision further zoom cannot distinguish coordinates.
    pixels = 256 * 2 ** min(zoom, 52)
    for model in models:
        if cluster:
            lat = math.radians(max(-85.05112878, min(85.05112878, model.location.latitude)))
            key = (math.floor((model.location.longitude + 180) / 360 * pixels / 72),
                   math.floor((1 - math.asinh(math.tan(lat)) / math.pi) / 2 * pixels / 72))
        else:
            key = str(getattr(model.id, "root", model.id))
        groups.setdefault(key, []).append(model)
    page_total = len(groups)
    for group in list(groups.values())[offset:offset + limit]:
        if len(group) == 1:
            model = group[0]
            items.append({"kind": "listing", "position": model.location.model_dump(mode="json", warnings=False),
                          "listing": model.model_dump(mode="json", warnings=False)})
            continue
        points = _points(group)
        statuses = {getattr(model, "status", None) for model in group}
        status = statuses.pop() if len(statuses) == 1 else None
        latitudes = [point[0] for point in points]
        longitudes = [point[1] for point in points]
        cluster_id = str(uuid.uuid4())
        snapshot_context = {
            "operation": "map.cluster.listings",
            "subject": subject or "anonymous",
            "clusterId": cluster_id,
        }
        ids = [point[2] for point in points]
        fingerprint = _fingerprint(snapshot_context)
        with _CLUSTER_LOCK:
            now = time.monotonic()
            _discard_expired_clusters(now)
            _CLUSTERS[cluster_id] = _ClusterSnapshot(ids, fingerprint, now + _CLUSTER_TTL_SECONDS)
        cluster_bounds = {
            "southWest": {
                "latitude": min(latitudes),
                "longitude": min(longitudes),
            },
            "northEast": {
                "latitude": max(latitudes),
                "longitude": max(longitudes),
            },
        }
        items.append(
            ListingCluster.model_validate(
                {
                    "kind": "cluster",
                    "id": cluster_id,
                    "domain": "listing",
                    "count": len(points),
                    "listingStatus": getattr(status, "value", status),
                    "position": {
                        "latitude": sum(latitudes) / len(latitudes),
                        "longitude": sum(longitudes) / len(longitudes),
                    },
                    "bounds": cluster_bounds,
                    "expansionZoom": None,
                }
            ).model_dump(mode="json", warnings=False)
        )

    return ListingMapPage.model_validate(
        {
            "items": items,
            "page": page_info(
                limit=limit,
                offset=offset,
                total=page_total,
                context=request_context,
                has_more=(offset + limit) < page_total,
            ).model_dump(mode="json", warnings=False),
        }
    )


def cluster_listings(
    cluster_id: str,
    *,
    subject: str | None,
    limit: int,
    cursor: str | None,
) -> Any:
    with _CLUSTER_LOCK:
        _discard_expired_clusters(time.monotonic())
        snapshot = _CLUSTERS.get(cluster_id)
    if snapshot is None:
        raise ApiError(409, "CURSOR_EXPIRED", "请保持查询条件并重新读取第一页。")
    context = {
        "operation": "map.cluster.listings",
        "subject": subject or "anonymous",
        "clusterId": cluster_id,
    }
    if snapshot.fingerprint != _fingerprint(context):
        raise ApiError(409, "CURSOR_EXPIRED", "请保持查询条件并重新读取第一页。")
    return listing_service.by_ids(
        snapshot.ids, subject=subject, limit=limit, cursor=cursor, cursor_context=context
    )


def school_map(
    bounds: Any,
    zoom: float,
    *,
    subject: str | None,
    limit: int,
    cursor: str | None,
) -> SchoolMapPage:
    threshold = _school_threshold()
    if threshold is None or not school_service.school_data_available():
        raise data_unavailable("学校数据源或独立聚合阈值尚未配置，未使用房源阈值替代。")

    request_context = {
        "operation": "map.schools",
        "subject": subject or "anonymous",
        "bounds": bounds.model_dump(mode="json", warnings=False),
        "zoom": zoom,
    }
    offset = decode_cursor(request_context, cursor)
    rows = school_service.schools_in_bounds(bounds)
    models = [
        model for model in (school_service.school_model(row) for row in rows)
        if model.location is not None
    ]
    items: list[dict[str, Any]] = []
    groups: dict[Any, list[Any]] = {}
    cluster = len(models) > threshold
    for model in models:
        position = model.location
        if position is None:
            continue
        key = (
            _grid_key(position.latitude, position.longitude, zoom)
            if cluster
            else str(model.id.root)
        )
        groups.setdefault(key, []).append(model)

    page_total = len(groups)
    for group in list(groups.values())[offset:offset + limit]:
        if len(group) == 1:
            model = group[0]
            items.append(
                SchoolMapPoint.model_validate(
                    {
                        "kind": "school",
                        "position": model.location.model_dump(mode="json", warnings=False),
                        "school": model.model_dump(mode="json", warnings=False),
                    }
                ).model_dump(mode="json", warnings=False)
            )
            continue

        cluster_id = str(uuid.uuid4())
        snapshot_context = {
            "operation": "map.cluster.schools",
            "subject": subject or "anonymous",
            "clusterId": cluster_id,
        }
        ids = [str(model.id.root) for model in group]
        fingerprint = _fingerprint(snapshot_context)
        with _CLUSTER_LOCK:
            now = time.monotonic()
            _discard_expired_clusters(now)
            _CLUSTERS[cluster_id] = _ClusterSnapshot(
                ids, fingerprint, now + _CLUSTER_TTL_SECONDS
            )
        latitudes = [model.location.latitude for model in group]
        longitudes = [model.location.longitude for model in group]
        items.append(
            SchoolCluster.model_validate(
                {
                    "kind": "cluster",
                    "id": cluster_id,
                    "domain": "school",
                    "count": len(group),
                    "listingStatus": None,
                    "position": {
                        "latitude": sum(latitudes) / len(latitudes),
                        "longitude": sum(longitudes) / len(longitudes),
                    },
                    "bounds": {
                        "southWest": {
                            "latitude": min(latitudes),
                            "longitude": min(longitudes),
                        },
                        "northEast": {
                            "latitude": max(latitudes),
                            "longitude": max(longitudes),
                        },
                    },
                    "expansionZoom": None,
                }
            ).model_dump(mode="json", warnings=False)
        )

    return SchoolMapPage.model_validate(
        {
            "items": items,
            "page": page_info(
                limit=limit,
                offset=offset,
                total=page_total,
                context=request_context,
                has_more=(offset + limit) < page_total,
            ).model_dump(mode="json", warnings=False),
        }
    )


def cluster_schools(
    cluster_id: str,
    *,
    subject: str | None,
    limit: int,
    cursor: str | None,
) -> SchoolPage:
    with _CLUSTER_LOCK:
        _discard_expired_clusters(time.monotonic())
        snapshot = _CLUSTERS.get(cluster_id)
    if snapshot is None:
        raise ApiError(409, "CURSOR_EXPIRED", "请保持查询条件并重新读取第一页。")
    context = {
        "operation": "map.cluster.schools",
        "subject": subject or "anonymous",
        "clusterId": cluster_id,
    }
    if snapshot.fingerprint != _fingerprint(context):
        raise ApiError(409, "CURSOR_EXPIRED", "请保持查询条件并重新读取第一页。")
    offset = decode_cursor(context, cursor)
    rows = school_service.schools_by_ids(snapshot.ids)
    models = [
        school_service.school_model(row) for row in rows
        if row.latitude is not None and row.longitude is not None
    ]
    page_items = models[offset:offset + limit]
    return SchoolPage.model_validate(
        {
            "items": [
                model.model_dump(mode="json", warnings=False)
                for model in page_items
            ],
            "page": page_info(
                limit=limit,
                offset=offset,
                total=len(models),
                context=context,
            ).model_dump(mode="json", warnings=False),
        }
    )
