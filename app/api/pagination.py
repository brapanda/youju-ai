"""Opaque, query-bound cursors and PageInfo construction."""
from __future__ import annotations

import base64
import hashlib
import hmac
import json
import secrets
from functools import lru_cache
from typing import Any

from app.api.errors import cursor_expired
from app.core.config import get_settings
from app.schemas.generated import PageInfo


@lru_cache(maxsize=1)
def _signing_key() -> bytes:
    configured = get_settings().cursor_signing_secret
    return (configured or secrets.token_urlsafe(48)).encode("utf-8")


def _fingerprint(context: dict[str, Any]) -> str:
    canonical = json.dumps(context, sort_keys=True, separators=(",", ":"), default=str)
    return hmac.new(_signing_key(), canonical.encode("utf-8"), hashlib.sha256).hexdigest()


def encode_cursor(context: dict[str, Any], offset: int) -> str:
    payload = json.dumps(
        {"offset": offset, "fingerprint": _fingerprint(context)},
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")
    return base64.urlsafe_b64encode(payload).decode("ascii").rstrip("=")


def decode_cursor(context: dict[str, Any], cursor: str | None) -> int:
    if cursor is None:
        return 0
    padded = cursor + "=" * (-len(cursor) % 4)
    try:
        payload = json.loads(base64.urlsafe_b64decode(padded.encode("ascii")))
        offset = int(payload["offset"])
        if offset < 0 or payload.get("fingerprint") != _fingerprint(context):
            raise ValueError
    except (KeyError, TypeError, ValueError, UnicodeDecodeError):
        raise cursor_expired() from None
    return offset


def page_info(
    *,
    limit: int,
    offset: int,
    total: int,
    context: dict[str, Any],
    has_more: bool | None = None,
) -> PageInfo:
    more = (offset + limit) < total if has_more is None else has_more
    data: dict[str, Any] = {
        "limit": limit,
        "nextCursor": encode_cursor(context, offset + limit) if more else None,
        "hasMore": more,
        "total": total,
    }
    return PageInfo.model_validate(data)


def empty_page(limit: int, context: dict[str, Any]) -> PageInfo:
    return page_info(limit=limit, offset=0, total=0, context=context, has_more=False)
