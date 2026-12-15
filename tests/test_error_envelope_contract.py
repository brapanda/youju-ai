from __future__ import annotations

from pathlib import Path

import pytest
import yaml
from jsonschema import Draft202012Validator

from app.api.errors import envelope


SCHEMAS = yaml.safe_load(
    (Path(__file__).resolve().parents[1] / "contracts/openapi.yaml").read_text(encoding="utf-8")
)["components"]["schemas"]
VALIDATOR = Draft202012Validator({
    "components": {"schemas": SCHEMAS},
    "$ref": "#/components/schemas/ErrorEnvelope",
})


@pytest.mark.parametrize("extra", [
    {},
    {"violations": []},
    {"pending_decisions": []},
    {"violations": [{"path": "filters.near", "message": "invalid"}]},
    {"pending_decisions": ["AI-01"]},
])
def test_optional_error_arrays_are_never_serialized_as_null(extra):
    body = envelope(None, "INVALID_FILTER", "Invalid filters", **extra)
    VALIDATOR.validate(body)
    for field in ("violations", "pendingDecisions"):
        assert field not in body["error"] or isinstance(body["error"][field], list)
