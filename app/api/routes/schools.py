from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Path

from app.api.deps import Limit, OptionalCursor, current_subject
from app.api.errors import ApiError
from app.schemas.generated import (
    Boundary,
    ListingFilters,
    ListingPage,
    SchoolDetail,
    SchoolListingSearchRequest,
    SchoolPage,
    SchoolSearchRequest,
)
from app.services import school_service

router = APIRouter(tags=["Schools"])


@router.post(
    "/v1/schools/search",
    operation_id="searchSchools",
    response_model=SchoolPage,
)
def search_schools(
    body: SchoolSearchRequest,
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str | None = Depends(current_subject),
) -> SchoolPage:
    return school_service.search_schools(
        body.bounds,
        body.zoom,
        subject=subject,
        limit=body.page.limit if body.page and body.page.limit is not None else limit,
        cursor=body.page.cursor if body.page and body.page.cursor is not None else cursor,
    )


@router.get(
    "/v1/schools/{school_id}",
    operation_id="getSchool",
    response_model=SchoolDetail,
)
def get_school(
    school_id: Annotated[str, Path(min_length=1)],
    subject: str | None = Depends(current_subject),
) -> SchoolDetail:
    return school_service.get_school(school_id)


@router.get(
    "/v1/schools/{school_id}/boundary",
    operation_id="getSchoolBoundary",
    response_model=Boundary,
)
def get_school_boundary(
    school_id: Annotated[str, Path(min_length=1)],
    subject: str | None = Depends(current_subject),
) -> Boundary:
    return school_service.get_boundary(school_id)


@router.post(
    "/v1/schools/{school_id}/listings",
    operation_id="searchSchoolListings",
    response_model=ListingPage,
)
def search_school_listings(
    school_id: Annotated[str, Path(min_length=1)],
    body: SchoolListingSearchRequest,
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str | None = Depends(current_subject),
) -> ListingPage:
    if body.filters is None:
        raise ApiError(422, "INVALID_FILTER", "请提供房源筛选条件。")
    if isinstance(body.filters, dict):
        forbidden = {
            "schoolId",
            "near",
            "radiusKm",
            "municipalityId",
            "communityId",
        } & set(body.filters)
        if forbidden:
            raise ApiError(
                422,
                "INVALID_FILTER",
                "学校房源查询不接受地理条件；学校边界由路径中的 schoolId 决定。",
            )
    filters = ListingFilters.model_validate(body.filters)
    return school_service.search_school_listings(
        school_id,
        filters,
        subject=subject,
        limit=body.page.limit if body.page and body.page.limit is not None else limit,
        cursor=body.page.cursor if body.page and body.page.cursor is not None else cursor,
    )
