from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Path

from app.api.deps import Limit, OptionalCursor, current_subject
from app.schemas.generated import ListingDetail, ListingPage, ListingSearchRequest
from app.services import listing_service

router = APIRouter(tags=["Listings"])


@router.post(
    "/v1/listings/search",
    operation_id="searchListings",
    response_model=ListingPage,
)
def search_listings(
    body: ListingSearchRequest,
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str | None = Depends(current_subject),
) -> ListingPage:
    return listing_service.search_listings(
        body.selection.root,
        subject=subject,
        limit=body.page.limit if body.page and body.page.limit is not None else limit,
        cursor=body.page.cursor if body.page and body.page.cursor is not None else cursor,
    )


@router.get(
    "/v1/listings/{listing_id}",
    operation_id="getListing",
    response_model=ListingDetail,
    response_model_exclude_unset=True,
)
def get_listing(
    listing_id: Annotated[str, Path(min_length=1)],
    subject: str | None = Depends(current_subject),
) -> ListingDetail:
    return listing_service.get_listing(listing_id, subject=subject)
