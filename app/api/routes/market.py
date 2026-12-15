from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query

from app.api.deps import Limit, OptionalCursor, current_subject
from app.schemas.generated import (
    ListingPage,
    MarketCategoryPage,
    MarketModulePage,
)
from app.services import module_service

router = APIRouter(tags=["Market"])


@router.get(
    "/v1/market/categories",
    operation_id="listMarketCategories",
    response_model=MarketCategoryPage,
)
def list_market_categories(
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str | None = Depends(current_subject),
) -> MarketCategoryPage:
    return module_service.categories(limit=limit, cursor=cursor)


@router.get(
    "/v1/market/modules",
    operation_id="listMarketModules",
    response_model=MarketModulePage,
)
def list_market_modules(
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    category_id: Annotated[str | None, Query(alias="categoryId", min_length=1)] = None,
    subject: str | None = Depends(current_subject),
) -> MarketModulePage:
    return module_service.modules(limit=limit, cursor=cursor, category_id=category_id)


@router.get(
    "/v1/market/modules/{module_id}/listings",
    operation_id="getMarketModuleListings",
    response_model=ListingPage,
)
def get_market_module_listings(
    module_id: Annotated[str, Path(min_length=1)],
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str | None = Depends(current_subject),
) -> ListingPage:
    return module_service.module_listings(
        module_id, subject=subject, limit=limit, cursor=cursor
    )
