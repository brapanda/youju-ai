from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query

from app.api.deps import Limit, OptionalCursor, current_subject
from app.schemas.generated import AppConfig, Boundary, ListingOptions, RegionPage
from app.services import config_service

router = APIRouter(tags=["Config"])


@router.get(
    "/v1/app-config",
    operation_id="getAppConfig",
    response_model=AppConfig,
)
def get_app_config(
    subject: str | None = Depends(current_subject),
) -> AppConfig:
    return config_service.app_config()


@router.get(
    "/v1/regions",
    operation_id="listRegions",
    response_model=RegionPage,
)
def list_regions(
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    parent_id: Annotated[str | None, Query(alias="parentId", min_length=1)] = None,
    subject: str | None = Depends(current_subject),
) -> RegionPage:
    return config_service.regions(limit=limit, cursor=cursor, parent_id=parent_id)


@router.get(
    "/v1/regions/{region_id}/boundary",
    operation_id="getRegionBoundary",
    response_model=Boundary,
)
def get_region_boundary(
    region_id: Annotated[str, Path(min_length=1)],
    subject: str | None = Depends(current_subject),
) -> Boundary:
    return config_service.pending_boundary()


@router.get(
    "/v1/listing-options",
    operation_id="getListingOptions",
    response_model=ListingOptions,
)
def get_listing_options(
    subject: str | None = Depends(current_subject),
) -> ListingOptions:
    return config_service.listing_options()
