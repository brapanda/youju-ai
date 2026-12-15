from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Path, Response

from app.api.deps import Limit, OptionalCursor, require_subject
from app.schemas.generated import Favorite, FavoritePage

router = APIRouter(tags=["Favorites"])


@router.get(
    "/v1/me/favorites",
    operation_id="listFavorites",
    response_model=FavoritePage,
)
def list_favorites(
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str = Depends(require_subject),
) -> FavoritePage:
    raise AssertionError("unreachable: identity provider is not confirmed")


@router.put(
    "/v1/me/favorites/{listing_id}",
    operation_id="saveFavorite",
    response_model=Favorite,
)
def save_favorite(
    listing_id: Annotated[str, Path(min_length=1)],
    subject: str = Depends(require_subject),
) -> Favorite:
    raise AssertionError("unreachable: identity provider is not confirmed")


@router.delete(
    "/v1/me/favorites/{listing_id}",
    operation_id="removeFavorite",
    status_code=204,
)
def remove_favorite(
    listing_id: Annotated[str, Path(min_length=1)],
    subject: str = Depends(require_subject),
) -> Response:
    raise AssertionError("unreachable: identity provider is not confirmed")
