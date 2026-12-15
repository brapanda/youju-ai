from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Path

from app.api.deps import Limit, OptionalCursor, current_subject
from app.schemas.generated import (
    ListingMapPage,
    ListingPage,
    MapRequest,
    SchoolMapPage,
    SchoolPage,
    SchoolSearchRequest,
)
from app.services import map_service

router = APIRouter(tags=["Map"])


@router.post(
    "/v1/map/listings",
    operation_id="getListingMap",
    response_model=ListingMapPage,
)
def get_listing_map(
    body: MapRequest,
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str | None = Depends(current_subject),
) -> ListingMapPage:
    return map_service.listing_map(
        body.selection.root,
        body.bounds,
        body.zoom,
        subject=subject,
        limit=body.page.limit if body.page and body.page.limit is not None else limit,
        cursor=body.page.cursor if body.page and body.page.cursor is not None else cursor,
    )


@router.get(
    "/v1/map/clusters/{cluster_id}/listings",
    operation_id="getClusterListings",
    response_model=ListingPage,
)
def get_cluster_listings(
    cluster_id: Annotated[str, Path(min_length=1)],
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str | None = Depends(current_subject),
) -> ListingPage:
    return map_service.cluster_listings(
        cluster_id, subject=subject, limit=limit, cursor=cursor
    )


@router.post(
    "/v1/map/schools",
    operation_id="getSchoolMap",
    response_model=SchoolMapPage,
)
def get_school_map(
    body: SchoolSearchRequest,
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str | None = Depends(current_subject),
) -> SchoolMapPage:
    return map_service.school_map(
        body.bounds,
        body.zoom,
        subject=subject,
        limit=body.page.limit if body.page and body.page.limit is not None else limit,
        cursor=body.page.cursor if body.page and body.page.cursor is not None else cursor,
    )


@router.get(
    "/v1/map/clusters/{cluster_id}/schools",
    operation_id="getClusterSchools",
    response_model=SchoolPage,
)
def get_cluster_schools(
    cluster_id: Annotated[str, Path(min_length=1)],
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str | None = Depends(current_subject),
) -> SchoolPage:
    return map_service.cluster_schools(
        cluster_id, subject=subject, limit=limit, cursor=cursor
    )
