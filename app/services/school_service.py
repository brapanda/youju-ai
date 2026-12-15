"""School directory, EQAO scores, ranks, and published attendance areas.

Ranks in this module are computed by Youju from EQAO results. They are not
Fraser Institute rankings, and the source field says so explicitly.
"""
from __future__ import annotations

import re
from contextlib import contextmanager
from datetime import datetime, timezone
from typing import Any, Iterator

from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.api.errors import ApiError, data_unavailable
from app.api.pagination import decode_cursor, page_info
from app.core.db import SessionLocal
from app.models.schools import School as SchoolRow
from app.repositories import school_repository
from app.schemas.generated import (
    Availability,
    Boundary,
    ListingFilters,
    ListingPage,
    ListingSelection,
    LocalizedText,
    School as SchoolModel,
    SchoolDetail,
    SchoolPage,
    SchoolRank,
    SchoolScore,
)
from app.schemas.generated import Provenance
from app.services import listing_service
from app.services.config_service import pending_boundary

_AS_OF = datetime(2026, 12, 11, tzinfo=timezone.utc)
_DIRECTORY = Provenance(
    provider="Ontario Ministry of Education school contact list (November 2026)",
    asOf=_AS_OF,
    referenceUrl=(
        "https://data.ontario.ca/dataset/"
        "fb3a7c18-90af-453e-bc0a-a76ecc471862"
    ),
)
_EQAI = Provenance(
    provider="Youju (self-computed from EQAO results)",
    asOf=_AS_OF,
    referenceUrl="https://www.eqao.com/results/",
)


@contextmanager
def _session() -> Iterator[Session]:
    session = SessionLocal()
    try:
        yield session
    except SQLAlchemyError:
        raise data_unavailable("学校数据源或数据库暂不可用。") from None
    finally:
        session.close()


def _location(row: SchoolRow) -> dict[str, float] | None:
    if row.latitude is None or row.longitude is None:
        return None
    latitude = float(row.latitude)
    longitude = float(row.longitude)
    if not (-90 <= latitude <= 90 and -180 <= longitude <= 180):
        return None
    return {"latitude": latitude, "longitude": longitude}


def _rank(row: SchoolRow) -> dict[str, Any] | None:
    level = row.level or "all levels"
    if row.qualified and row.rank_province_qualified:
        position = row.rank_province_qualified
        scope = (
            f"Ontario · {level} · qualified schools "
            "(≥3 years, no small cohort)"
        )
    elif row.rank_province:
        position = row.rank_province
        scope = f"Ontario · {level} · all rated schools"
    else:
        return None
    return SchoolRank.model_validate(
        {
            "position": int(position),
            "source": _EQAI.model_dump(mode="json", warnings=False),
            "year": None,
            "scope": scope,
        }
    ).model_dump(mode="json", warnings=False)


def _year(value: str | None) -> int | None:
    match = re.search(r"(\d{4})", value or "")
    return int(match.group(1)) if match else None


def _scores(row: SchoolRow) -> list[SchoolScore]:
    scores: list[SchoolScore] = []
    if row.eqao_avg5_rating is not None:
        scores.append(
            SchoolScore.model_validate(
                {
                    "label": LocalizedText.model_validate(
                        {
                            "zh": "EQAO 五年综合指数（0–10）",
                            "en": "EQAO 5-year composite index (0–10)",
                        }
                    ).model_dump(mode="json", warnings=False),
                    "value": float(row.eqao_avg5_rating),
                    "scale": "0-10 index",
                    "year": None,
                    "source": _EQAI.model_dump(mode="json", warnings=False),
                }
            )
        )
    if row.latest_rating is not None:
        scores.append(
            SchoolScore.model_validate(
                {
                    "label": LocalizedText.model_validate(
                        {
                            "zh": "最近学年 EQAO 指数（0–10）",
                            "en": "Latest-year EQAO index (0–10)",
                        }
                    ).model_dump(mode="json", warnings=False),
                    "value": float(row.latest_rating),
                    "scale": "0-10 index",
                    "year": _year(row.latest_year),
                    "source": _EQAI.model_dump(mode="json", warnings=False),
                }
            )
        )
    return scores


def _school(row: SchoolRow) -> SchoolModel:
    return SchoolModel.model_validate(
        {
            "id": row.bsid,
            "name": row.name,
            "location": _location(row),
            "rank": _rank(row),
            "source": _DIRECTORY.model_dump(mode="json", warnings=False),
        }
    )


def _boundary(session: Session, bsid: str) -> Boundary:
    meta = school_repository.boundary_metadata(session, bsid)
    geometry = school_repository.boundary_geojson(session, bsid)
    if meta is None or geometry is None:
        return pending_boundary()
    reference = meta.source_url
    if not isinstance(reference, str) or not reference.startswith("https://"):
        reference = None
    return Boundary.model_validate(
        {
            "availability": Availability.available.value,
            "geometry": geometry,
            "source": Provenance.model_validate(
                {
                    "provider": f"{meta.board} published attendance area",
                    "asOf": _AS_OF,
                    "referenceUrl": reference,
                }
            ).model_dump(mode="json", warnings=False),
            "version": meta.effective or meta.source_layer or meta.source_file,
        }
    )


def school_model(row: SchoolRow) -> SchoolModel:
    return _school(row)


def schools_in_bounds(bounds: Any) -> list[SchoolRow]:
    with _session() as session:
        return school_repository.schools_in_bounds(session, bounds)


def schools_by_ids(ids: list[str]) -> list[SchoolRow]:
    with _session() as session:
        return school_repository.by_ids(session, ids)


def school_data_available() -> bool:
    with _session() as session:
        return school_repository.has_data(session)


def search_schools(
    bounds: Any,
    zoom: float,
    *,
    subject: str | None,
    limit: int,
    cursor: str | None,
) -> SchoolPage:
    context = {
        "operation": "schools.search",
        "subject": subject or "anonymous",
        "bounds": bounds.model_dump(mode="json", warnings=False),
        "zoom": float(zoom),
    }
    offset = decode_cursor(context, cursor)
    with _session() as session:
        rows, total = school_repository.search(
            session, bounds, limit=limit, offset=offset
        )
        items = [_school(row) for row in rows]
    return SchoolPage.model_validate(
        {
            "items": [item.model_dump(mode="json", warnings=False) for item in items],
            "page": page_info(
                limit=limit, offset=offset, total=total, context=context
            ).model_dump(mode="json", warnings=False),
        }
    )


def get_school(bsid: str) -> SchoolDetail:
    with _session() as session:
        row = school_repository.get(session, bsid)
        if row is None:
            raise ApiError(404, "NOT_FOUND", "未找到该学校。")
        boundary = _boundary(session, bsid)
        return SchoolDetail.model_validate(
            {
                "id": row.bsid,
                "name": row.name,
                "location": _location(row),
                "rank": _rank(row),
                "source": _DIRECTORY.model_dump(mode="json", warnings=False),
                "scores": [
                    score.model_dump(mode="json", warnings=False)
                    for score in _scores(row)
                ],
                "boundary": boundary.model_dump(mode="json", warnings=False),
            }
        )


def get_boundary(bsid: str) -> Boundary:
    try:
        with _session() as session:
            row = school_repository.get(session, bsid)
            if row is None:
                raise ApiError(404, "NOT_FOUND", "未找到该学校。")
            return _boundary(session, bsid)
    except ApiError as exc:
        if exc.status_code == 503:
            # Never fabricate a geometry; report an unconfirmed boundary when
            # the school data source cannot be reached.
            return pending_boundary()
        raise


def search_school_listings(
    bsid: str,
    filters: ListingFilters,
    *,
    subject: str | None,
    limit: int,
    cursor: str | None,
) -> ListingPage:
    with _session() as session:
        row = school_repository.get(session, bsid)
        if row is None:
            raise ApiError(404, "NOT_FOUND", "未找到该学校。")
        wkt = school_repository.boundary_wkt(session, bsid)

    if not wkt:
        raise data_unavailable(
            "该校暂无已确认的招生边界，未用附近半径替代学区。"
        )
    selection = ListingSelection.model_validate(
        {
            "kind": "filters",
            "filters": filters.model_dump(mode="json", exclude_unset=True, warnings=False),
        }
    )
    return listing_service.search_listings(
        selection,
        subject=subject,
        limit=limit,
        cursor=cursor,
        school_boundary_wkt=wkt,
        context_extra={
            "operation": "schools.listings",
            "schoolBsid": bsid,
        },
    )
