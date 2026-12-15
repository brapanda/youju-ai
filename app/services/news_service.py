"""News service: only licensed, source-linked articles are exposed."""
from __future__ import annotations

from typing import Any

from sqlalchemy import select
from sqlalchemy.exc import SQLAlchemyError

from app.api.errors import data_unavailable
from app.api.pagination import decode_cursor, page_info
from app.core.db import SessionLocal
from app.models.domain import NewsArticle
from app.schemas.generated import NewsPage


def _localized(original: str, translated: str | None, language: str | None) -> dict[str, Any]:
    if language and language.lower().startswith("zh"):
        return {"zh": original, "en": translated}
    return {"zh": translated, "en": original}


def list_news(*, limit: int, cursor: str | None) -> NewsPage:
    context = {"operation": "news.list"}
    offset = decode_cursor(context, cursor)
    try:
        session = SessionLocal()
        try:
            rows = (
                session.execute(
                    select(NewsArticle)
                    .where(NewsArticle.license_status == "approved")
                    .order_by(NewsArticle.published_at.desc().nulls_last(), NewsArticle.id.asc())
                )
            ).scalars().all()
        finally:
            session.close()
    except SQLAlchemyError:
        raise data_unavailable("新闻数据源暂不可用。") from None

    if not rows:
        raise data_unavailable("新闻来源与授权待确认，没有返回开发样例。")

    items: list[dict[str, Any]] = []
    for article in rows:
        if not article.source_url.startswith("https://") or not article.summary:
            continue
        items.append(
            {
                "id": str(article.id),
                "title": _localized(
                    article.title, article.translated_title, article.original_language
                ),
                "summary": _localized(article.summary, None, article.original_language),
                "sourceUrl": article.source_url,
                "publishedAt": article.published_at,
                "source": {
                    "provider": article.source,
                    "asOf": article.translated_at or article.fetched_at,
                    "referenceUrl": article.source_url,
                },
            }
        )

    if not items:
        raise data_unavailable("已授权新闻缺少可公开原文链接。")

    return NewsPage.model_validate(
        {
            "items": items[offset : offset + limit],
            "page": page_info(
                limit=limit, offset=offset, total=len(items), context=context
            ).model_dump(mode="json", warnings=False),
        }
    )
