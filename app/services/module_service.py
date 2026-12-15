"""Backend-configurable market categories/modules from module_configs."""
from __future__ import annotations

from typing import Any

from pydantic import ValidationError
from sqlalchemy.exc import SQLAlchemyError

from app.api.errors import ApiError, data_unavailable
from app.api.pagination import decode_cursor, page_info
from app.core.db import SessionLocal
from app.models.domain import ModuleConfig
from app.schemas.generated import (
    ListingPage,
    ListingSelection,
    MarketCategory,
    MarketCategoryPage,
    MarketModule,
    MarketModulePage,
)
from app.services import listing_service


def _config_items(key: str) -> list[dict[str, Any]]:
    try:
        session = SessionLocal()
        try:
            row = session.get(ModuleConfig, key)
            if row is None or not row.enabled:
                return []
            values = row.config.get("items", [])
            return [value for value in values if isinstance(value, dict)]
        finally:
            session.close()
    except SQLAlchemyError:
        raise data_unavailable("市场模块配置暂不可用。") from None


def categories(*, limit: int, cursor: str | None) -> MarketCategoryPage:
    context = {"operation": "market.categories"}
    offset = decode_cursor(context, cursor)
    items: list[dict[str, Any]] = []
    for value in _config_items("market.categories"):
        try:
            model = MarketCategory.model_validate(value)
        except ValidationError:
            continue
        items.append(model.model_dump(mode="json", warnings=False))
    items.sort(key=lambda item: (int(item["order"]), str(item["id"])))
    return MarketCategoryPage.model_validate(
        {
            "items": items[offset : offset + limit],
            "page": page_info(
                limit=limit, offset=offset, total=len(items), context=context
            ).model_dump(mode="json", warnings=False),
        }
    )


def modules(
    *, limit: int, cursor: str | None, category_id: str | None
) -> MarketModulePage:
    context = {"operation": "market.modules", "categoryId": category_id}
    offset = decode_cursor(context, cursor)
    items: list[dict[str, Any]] = []
    for value in _config_items("market.modules"):
        try:
            model = MarketModule.model_validate(value)
        except ValidationError:
            continue
        if not model.visible:
            continue
        if category_id is not None and category_id not in [
            str(getattr(entry, "root", entry)) for entry in model.categoryIds
        ]:
            continue
        items.append(model.model_dump(mode="json", warnings=False))
    items.sort(key=lambda item: (int(item["order"]), str(item["id"])))
    return MarketModulePage.model_validate(
        {
            "items": items[offset : offset + limit],
            "page": page_info(
                limit=limit, offset=offset, total=len(items), context=context
            ).model_dump(mode="json", warnings=False),
        }
    )


def module_listing(module_id: str) -> ListingSelection | None:
    for value in _config_items("market.modules"):
        try:
            model = MarketModule.model_validate(value)
        except ValidationError:
            continue
        if str(getattr(model.id, "root", model.id)) != module_id:
            continue
        if not model.visible:
            raise ApiError(404, "NOT_FOUND", "资源不可用。")
        return model.selection.root if model.selection is not None else None
    raise ApiError(404, "NOT_FOUND", "资源不可用。")


def module_listings(
    module_id: str,
    *,
    subject: str | None,
    limit: int,
    cursor: str | None,
) -> ListingPage:
    selection = module_listing(module_id)
    if selection is None:
        raise data_unavailable("模块未配置房源选择条件，未返回猜测结果。")
    return listing_service.search_listings(
        selection, subject=subject, limit=limit, cursor=cursor
    )
