from __future__ import annotations

import pytest
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import dialect

from app.models.domain import Listing
from app.repositories import listing_repository
from app.schemas.generated import ListingSelection


@pytest.mark.parametrize("ids", [[], ["not-a-uuid"]])
def test_empty_or_unresolvable_id_selection_uses_sql_boolean_not_function(ids):
    selection = ListingSelection.model_validate({"kind": "ids", "listingIds": ids})
    statement, _, _ = listing_repository._build_stmt(
        selection, subject=None, bounds=None, public_only=True,
    )
    sql = str(statement.compile(dialect=dialect()))
    assert "false()" not in sql
    assert "WHERE false" in sql


def test_unresolvable_detail_id_uses_sql_false_literal():
    statement = select(Listing.id).where(listing_repository._id_condition("not-a-uuid"))
    sql = str(statement.compile(dialect=dialect()))
    assert "false()" not in sql
    assert "WHERE false" in sql
