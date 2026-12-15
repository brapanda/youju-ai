"""Wire types from the frozen review.3 contract, not the production OpenAPI."""
import json
import re
from datetime import datetime
from decimal import Decimal, ROUND_HALF_UP, localcontext
from pathlib import Path

from jsonschema import Draft202012Validator, FormatChecker, validators

from app.api.errors import ApiError

UI = "application/vnd.youju.agent-ui.v1+json"
SSE = "text/event-stream"
CONTRACT = json.loads((Path(__file__).parent / "contracts/openapi.yaml").read_bytes())
TIMING = CONTRACT["paths"]["/v1/agent/runs/{runId}/events"]["get"]["x-recovery"]["fixtureTiming"]
SCENARIO = {"id": "mortgage-zero", "description": "合成测试月供，可显式重算；不调用模型。",
            "source": "test-only-fixture"}
DEFAULT_LOAN = {"principal": 120000, "annualRate": 0, "years": 10}


def invalid():
    return ApiError(422, "INVALID_COMPONENT_INPUT", "请检查场景、操作和输入参数。")


def loads(raw):
    def reject(_):
        raise ValueError("non-finite number")
    return json.loads(raw, parse_float=Decimal, parse_constant=reject)


def dumps(value):
    """Preserve decimal JSON numbers in both SQLite and HTTP, including half-cent inputs."""
    if isinstance(value, Decimal):
        return str(value)
    if isinstance(value, dict):
        return "{" + ",".join(json.dumps(k) + ":" + dumps(v) for k, v in value.items()) + "}"
    if isinstance(value, list):
        return "[" + ",".join(map(dumps, value)) + "]"
    return json.dumps(value, allow_nan=False)


_types = Draft202012Validator.TYPE_CHECKER.redefine(
    "integer", lambda checker, x: (Draft202012Validator.TYPE_CHECKER.is_type(x, "integer")
                                   or isinstance(x, Decimal) and x == x.to_integral_value()))
_validator = validators.extend(Draft202012Validator, type_checker=_types)
_formats = FormatChecker()


@_formats.checks("date-time", raises=ValueError)
def timestamp(value):
    if not isinstance(value, str):
        return True
    if not re.fullmatch(r"\d{4}-\d\d-\d\d[Tt]\d\d:\d\d:\d\d(?:\.\d+)?(?:[Zz]|[+-]\d\d:\d\d)", value):
        return False
    return datetime.fromisoformat(value.upper().replace("Z", "+00:00")).tzinfo is not None


REQUESTS = {name: _validator({"components": CONTRACT["components"], "$ref": "#/components/schemas/" + name},
                             format_checker=_formats)
            for name in ("UiAgentRequest", "UiInteraction", "AgentMessageRequest")}


def payment(params):
    """fixture-monthly-v1. The annuity sum also works for zero or extremely small rates."""
    with localcontext() as ctx:
        ctx.prec = 64
        discount = 1 / (1 + Decimal(params["annualRate"]) / 1200)
        months = int(params["years"]) * 12
        factor = sum((discount ** month for month in range(1, months + 1)), Decimal(0))
        return (Decimal(params["principal"]) / factor).quantize(Decimal(".01"), rounding=ROUND_HALF_UP)
