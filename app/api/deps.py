"""Contract-shaped request dependencies.

The OpenAPI contract models Bearer auth but leaves the identity provider and
token format unconfirmed. No token format is invented here: a supplied token is
rejected until a real provider is configured, and anonymous public reads stay
anonymous.
"""
from __future__ import annotations

from typing import Annotated

from fastapi import Header, Query, Request

from app.api.errors import authentication_required

OptionalCursor = Annotated[str | None, Query(min_length=1)]
Limit = Annotated[int, Query(ge=1, le=100)]


def current_subject(request: Request) -> str | None:
    authorization = request.headers.get("authorization")
    if not authorization:
        return None
    scheme, _, token = authorization.partition(" ")
    if scheme.lower() != "bearer" or not token.strip():
        raise authentication_required()
    # Identity provider/token format is pending (AUTH-01). Treating every
    # supplied credential as invalid avoids silently downgrading or guessing.
    raise authentication_required()


def require_subject(request: Request) -> str:
    subject = current_subject(request)
    if subject is None:
        raise authentication_required()
    return subject


IdempotencyKey = Annotated[
    str,
    Header(alias="Idempotency-Key", min_length=1),
]
