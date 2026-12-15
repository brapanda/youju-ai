from __future__ import annotations

from fastapi import APIRouter, Depends

from app.api.deps import Limit, OptionalCursor, current_subject
from app.schemas.generated import NewsPage
from app.services import news_service

router = APIRouter(tags=["News"])


@router.get(
    "/v1/news",
    operation_id="listNews",
    response_model=NewsPage,
)
def list_news(
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str | None = Depends(current_subject),
) -> NewsPage:
    return news_service.list_news(limit=limit, cursor=cursor)
