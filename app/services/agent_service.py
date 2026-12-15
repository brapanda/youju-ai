"""The JSON guest Agent: model-authored text/filter intent, server-owned listing data."""
from __future__ import annotations

import json
import math
import uuid
from datetime import datetime, timezone
from decimal import Decimal
from functools import lru_cache
from pathlib import Path
from urllib.parse import urlsplit

import httpx
import yaml
from jsonschema import Draft202012Validator

from app.api.errors import ApiError, data_unavailable
from app.core.config import get_settings
from app.schemas.generated import AgentMessageRequest, AgentReply, ListingSelection, Message
from app.services import agent_area, listing_service


SYSTEM_MESSAGE = """You are the Youju real-estate assistant. Reply in the user's language.
For a listing search or ordinary conversation return {"answer": plain text, "filters": object or null}.
For price trends, historical area appreciation/ranking, investment comparisons, school catchments
and area census questions INSTEAD return one JSON object {"area":{...}}. This invokes a read-only
server tool; do not write the analysis yourself. Example:
{"area":{"topics":["growth","leastDecline"],"language":"zh","city":"Toronto","category":"Condo"}}
Available topics: trend (monthly sale medians), growth (largest positive median change),
leastDecline (smallest loss among declining areas), investment (sale and monthly rental medians,
gross yield and city benchmark), schools (official eligibility lookup), language (census languages),
populationGroups (aggregate racial/ethnic statistics), income (household income).
Use multiple topics for mixed questions. language is zh or en. Optional fields: city (English name),
region (exact area name), address (verbatim from user history), radiusKm, category (Condo,
Freehold, Commercial), bedrooms (exact count), startMonth and endMonth (YYYY-MM, inclusive).
Carry forward the latest unambiguous city/address, radius, property type and dates on follow-ups.
For 'this area', reuse the preceding user address rather than asking again. For a different home
type change only the type. Do not invent a city or address when none was supplied. Do not use a
generic city instead of an unambiguous earlier address for a nearby follow-up. For investment an
optional scenario object accepts ONLY numbers explicitly given by the user in this conversation:
purchasePrice, monthlyRent, annualTax, monthlyFees, annualInsurance, annualRepairs (CAD),
vacancyPct, downPct, interestPct (percent, e.g. 20), years (amortization years). Never treat
missing costs as zero or copy numbers from your own illustrative examples. Do not use a
citywide profile as a neighbourhood profile. Population facts describe aggregates, not individuals;
do not infer demographics from names, listings or prices, or recommend housing based on ethnicity.
Do not predict future rankings; offer observed change instead. If asked for a date range, pass
the requested dates; otherwise omit them. Do not invent data to fill missing costs or school boundaries.
Use null for filters for a conversation, a clarification, or a mortgage explanation.
For a supported property search, filters is an object with transaction ("sale" or "rent")
and only relevant fields among query (address/keyword), category (Freehold, Condo, Commercial),
statuses (Active, Sold, Delisted), minBedrooms, minBathrooms, minPrice, maxPrice, currency.
Price bounds must be nonnegative decimal strings with an explicit three-letter currency.
Omit unspecified fields. Ask for clarification if important constraints cannot be represented.
For a search explicitly in Toronto, use query "Toronto" if no narrower keyword is needed.
For a simple listing search, never offer
to search listing remarks for "good schools" or "high return" as a proxy for verified data.
Ask which property, address or school and radius to compare; official attendance boundaries
and school quality need independent verification. Distinguish gross rental yield (annual rent
divided by purchase price) from net yield after expenses and from future appreciation.
For a property with coordinates, its detail page offers Nearby sold and Nearby rentals.
If the user gives an exact property address and asks for nearby listings, rents or sold
prices, search the public catalog: include nearAddress (copy the address verbatim from
a user message, including unit if given), and optionally radiusKm (positive number,
default 5). Never supply coordinates. Use statuses ["Sold"] for completed sales/leases,
["Active"] for current offers. For example:
{"answer":"查询附近已售房源。","filters":{"transaction":"sale","statuses":["Sold"],"nearAddress":"123 Example Lane","radiusKm":2}}
Do not use the anchor address as query. Do not invent a center for a school or community,
claim a date range you cannot filter, or equate listing price filters with closing prices.
The server resolves the address and appends verified preview facts. Do not estimate yield
without the purchase price and a rent with confirmed period.
Offer those as comparables if available, distinguishing asking prices from closed sales;
do not promise a market report or invent prices, school ratings, rents or returns.
Example search JSON (example values only):
{"answer":"已按你的条件筛选。","filters":{"transaction":"sale","category":"Condo","minBedrooms":2,"maxPrice":"750000","currency":"CAD"}}
For explanatory follow-ups return {"answer":"...","filters":null}; keep any calculations concise
and state assumptions. Do not wrap the JSON in Markdown or include null-valued filter fields.
You do not have inventory: never invent listings, identifiers, counts or current market facts.
The application, not the model, obtains listing cards and map results from its public catalog."""

SEARCH_FIELDS = {"transaction", "query", "category", "statuses", "minBedrooms", "minBathrooms",
                 "minPrice", "maxPrice", "currency"}


@lru_cache(maxsize=1)
def _filter_validator(contract_path: Path) -> Draft202012Validator:
    if not contract_path.is_absolute():
        contract_path = Path(__file__).resolve().parents[2] / contract_path
    schemas = yaml.safe_load(contract_path.read_text(encoding="utf-8"))["components"]["schemas"]
    return Draft202012Validator({"components": {"schemas": schemas}, "$ref": "#/components/schemas/ListingFilters"})


def _input_messages(body: AgentMessageRequest) -> list[dict[str, str]]:
    # Keep the most recent whole turns within the context budget. Do not forward
    # local IDs, timestamps, bearer tokens, account history or database rows.
    budget = 24000 - len(body.message)
    if budget < 0 or not body.message.strip():
        raise ApiError(422, "INVALID_FILTER", "问题不能为空或超过 24000 个字符。")
    recent = []
    seen = {body.clientMessageId.root}
    for turn in reversed(body.context or []):
        if turn.id.root in seen:
            continue
        if len(turn.content) > budget:
            break
        seen.add(turn.id.root)
        budget -= len(turn.content)
        recent.append({"role": turn.role.value, "content": turn.content})
        if len(recent) == 16:
            break
    today = datetime.now(timezone.utc).date()
    return [{"role": "system", "content": SYSTEM_MESSAGE + f"\nToday's date: {today}."}, *reversed(recent),
            {"role": "user", "content": body.message}]


def _complete(messages: list[dict[str, str]]) -> str:
    settings = get_settings()
    base = settings.ai_base_url.rstrip("/")
    if not (base and settings.ai_agent_model.strip() and settings.ai_api_key.strip()):
        raise data_unavailable("Agent 模型服务尚未配置。")
    try:
        parts = urlsplit(base)
        # Accessing port validates bracketed literals and numeric port range.
        _ = parts.port
    except ValueError:
        raise data_unavailable("Agent 模型服务地址配置无效。") from None
    if (parts.scheme != "https" or not parts.hostname or parts.username is not None
            or parts.password is not None or parts.query or parts.fragment):
        raise data_unavailable("Agent 模型服务地址配置无效。")
    payload = {"model": settings.ai_agent_model, "messages": messages,
               "response_format": {"type": "json_object"}, "max_tokens": 1200}
    # DeepSeek counts reasoning and visible JSON against the same output limit.
    if parts.hostname == "api.deepseek.com" and settings.ai_agent_model == "deepseek-flash":
        payload.update(reasoning_effort="low", max_tokens=4096)
        # JSON mode can replace a plain-text continuation with spaces. Guest
        # history carries visible assistant text only; model the JSON reply
        # format without reconstructing or passing an old inventory selection.
        payload["messages"] = [
            {**turn, "content": json.dumps({"answer": turn["content"], "filters": None}, ensure_ascii=False)}
            if turn["role"] == "assistant" else turn
            for turn in messages
        ]
        if any(turn["role"] == "assistant" for turn in messages):
            payload["messages"][0] = {
                "role": "system",
                "content": messages[0]["content"] + "\nEarlier assistant messages contain only archived text; "
                "their null filters do not reset the user's prior search criteria. "
                "Even for a one-sentence answer, return the full JSON object.",
            }
    try:
        with httpx.Client(timeout=httpx.Timeout(30, connect=5), follow_redirects=False) as client:
            with client.stream("POST", base + "/chat/completions", json=payload,
                               headers={"Authorization": "Bearer " + settings.ai_api_key}) as response:
                if response.status_code == 402:
                    raise ApiError(503, "DATA_UNAVAILABLE", "Agent 模型服务暂不可用，请联系服务管理员。", retryable=False)
                if response.status_code == 429:
                    raise ApiError(429, "RATE_LIMITED", "模型服务繁忙，请稍后重试。", retryable=True)
                response.raise_for_status()
                raw = bytearray()
                for chunk in response.iter_bytes(chunk_size=8192):
                    raw.extend(chunk)
                    if len(raw) > 256 * 1024:
                        raise ValueError("Large provider response")
        choice = json.loads(raw)["choices"][0]
        if choice["finish_reason"] == "length":
            raise data_unavailable("本次回答达到生成长度上限。请指定最想比较的项目，再继续追问。")
        if choice["finish_reason"] != "stop" or not isinstance(choice["message"]["content"], str):
            raise ValueError("Incomplete provider response")
        if not choice["message"]["content"].strip():
            raise data_unavailable("模型没有生成可显示的回答，请手动重试。")
        return choice["message"]["content"]
    except httpx.TimeoutException:
        raise data_unavailable("等待模型回复超时，请稍后重试。") from None
    except (httpx.HTTPError, ValueError, IndexError, KeyError, TypeError):
        raise data_unavailable("Agent 模型服务暂时不可用。") from None


def reply(body: AgentMessageRequest, subject: str | None) -> AgentReply:
    messages = _input_messages(body)
    content = _complete(messages)
    selection = None
    address = None
    try:
        result = json.loads(content)
        if isinstance(result, dict) and set(result) == {"area"}:
            query = agent_area.AreaQuestion.model_validate(result["area"])
            answer = agent_area.report(agent_area.ground_question(query, messages), messages,
                                       datetime.now(timezone.utc).date())
            result = {"answer": answer, "filters": None}
        if not isinstance(result, dict) or set(result) != {"answer", "filters"}:
            raise ValueError("Invalid response shape")
        answer = result["answer"]
        if not isinstance(answer, str) or not answer.strip():
            raise ValueError("Missing assistant answer")
        filters = result["filters"]
        if filters is not None:
            if isinstance(filters, dict) and "nearAddress" in filters:
                address = filters.pop("nearAddress")
                if not isinstance(address, str) or not address.strip() or len(address) > 256:
                    raise ValueError("Invalid anchor address")
                address = address.strip()
                radius = filters.pop("radiusKm", 5)
                if type(radius) not in (int, float) or radius <= 0 or not math.isfinite(radius):
                    raise ValueError("Invalid nearby radius")
            if (not isinstance(filters, dict) or not set(filters) <= SEARCH_FIELDS
                    or not _filter_validator(get_settings().openapi_path).is_valid(filters)):
                raise ValueError("Unsupported filter intent")
            selection = ListingSelection.model_validate({"kind": "filters", "filters": filters})
            prices = selection.root.filters
            if (prices.minPrice is not None or prices.maxPrice is not None) and not prices.currency:
                raise ValueError("Missing currency")
            if (prices.minPrice is not None and prices.maxPrice is not None
                    and Decimal(prices.minPrice.root) > Decimal(prices.maxPrice.root)):
                raise ValueError("Reversed price range")
    except (ValueError, TypeError, OverflowError):
        raise data_unavailable("Agent 未返回可用的回复或房源筛选。") from None
    preview = None
    if address is not None:
        # A model example or guessed geocode is never a valid center.
        supplied = any(address.casefold() in turn["content"].casefold()
                       for turn in messages if turn["role"] == "user")
        point = listing_service.public_address_point(address) if supplied else None
        chinese = any("\u3400" <= ch <= "\u9fff" for ch in body.message + answer)
        if point is None:
            selection = None
            answer = ("无法从公开房源唯一确定中心位置。请提供完整房源地址（含单元号，可附城市）。" if chinese else
                      "Please provide the full listing address, including unit and optionally city. "
                      "The public catalog could not identify a unique center.")
        else:
            selection = ListingSelection.model_validate({"kind": "filters", "filters": {
                **filters, "near": point, "radiusKm": radius}})
    if selection is not None:
        preview = listing_service.search_listings(selection, subject=subject, public_only=True,
                                                  limit=3, cursor=None)
        if address is not None:
            heading = (f"{address} · 半径 {radius} 公里" if chinese else f"{address} · within {radius} km")
            lines = [answer.strip(), heading]
            if not preview.items:
                lines.append("没有匹配的公开房源。" if chinese else "No matching public listings.")
            for item in preview.items:
                row = item.root
                if row.status and row.status.value == "Sold":
                    label = "成交价" if chinese else "Closed price"
                    unknown = "未提供" if chinese else "unavailable"
                    price = (f"{row.closePrice:,.2f} {row.price.currency}" if row.closePrice is not None
                             and row.price else unknown)
                    lines.append(f"{row.address or '—'} · {label}: {price} · {row.closeDate or unknown}")
            answer = "\n".join(lines)
    return AgentReply(clientConversationId=body.clientConversationId,
                      message=Message.model_validate({"id": str(uuid.uuid4()), "role": "assistant",
                                                      "content": answer.strip(), "createdAt": datetime.now(timezone.utc)}),
                      selection=selection, preview=preview)
