from __future__ import annotations

import json

from app.core.config import Settings
from app.schemas.generated import DictionaryEntry
from scripts.fetch_proptx_lookups import discover_lookup_names
from scripts.generate_proptx_docs import write_readme
from scripts.seed_test_fixtures import FIXTURE_MARKER
from app.services.property_types import dictionary_entries


def test_fixtures_are_allowed_only_in_isolated_test_database() -> None:
    prod = Settings(
        app_env="local",
        test_fixtures_enabled=True,
        database_url="postgresql+psycopg://u:p@127.0.0.1:5432/youju_ai",
        proptx_api_key="",
    )
    assert not prod.is_test_database
    assert not prod.test_fixtures_allowed

    test = Settings(
        app_env="test",
        test_fixtures_enabled=True,
        database_url="postgresql+psycopg://u:p@127.0.0.1:5432/youju_ai_test",
        proptx_api_key="",
    )
    assert test.is_test_database
    assert test.test_fixtures_allowed

    with_token = Settings(
        app_env="test",
        test_fixtures_enabled=True,
        database_url="postgresql+psycopg://u:p@127.0.0.1:5432/youju_ai_test",
        proptx_api_key="must-not-be-used-in-test",
    )
    assert with_token.is_test_database
    assert not with_token.test_fixtures_allowed

    assert FIXTURE_MARKER == "test-only-fixture"


def test_property_type_dictionary_matches_contract_shape() -> None:
    entries = dictionary_entries()
    assert entries
    for entry in entries:
        model = DictionaryEntry.model_validate(entry)
        assert model.label is not None


def test_lookup_names_are_discovered_from_metadata(tmp_path) -> None:
    metadata_path = tmp_path / "metadata.json"
    metadata_path.write_text(
        json.dumps(
            {
                "us.ampre.webapi": {
                    "Property": {
                        "$Kind": "EntityType",
                        "StandardStatus": {
                            "$Type": "Edm.String",
                            "@RESO.OData.Metadata.LookupName": "StandardStatus",
                        },
                        "PropertySubType": {
                            "$Type": "Edm.String",
                            "@RESO.OData.Metadata.LookupName": "PropertySubType",
                        },
                    }
                }
            }
        ),
        encoding="utf-8",
    )

    assert discover_lookup_names(metadata_path) == {"StandardStatus", "PropertySubType"}


def test_docs_readme_records_source_without_secret(tmp_path) -> None:
    path = tmp_path / "README.md"
    write_readme(
        path,
        {},
        [],
        [],
        source_label="local JSON files `metadata.json` and `lookups.json`",
    )
    text = path.read_text(encoding="utf-8")
    assert "Generated from local JSON files" in text
    assert "PROPTX_API_KEY" not in text
