"""Read-only, server-calculated area reports for the guest JSON conversation."""
from __future__ import annotations

import math
import re
from datetime import date
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import case, func, select

from app.core.config import get_settings
from app.models.domain import Listing, ListingPoint, Source
from app.repositories.listing_repository import public_address_location, text_condition
from app.services import listing_service


class Scenario(BaseModel):
    model_config = ConfigDict(extra="forbid", allow_inf_nan=False)
    purchasePrice: float | None = Field(default=None, gt=0)
    monthlyRent: float | None = Field(default=None, gt=0)
    annualTax: float | None = Field(default=None, ge=0)
    monthlyFees: float | None = Field(default=None, ge=0)
    annualInsurance: float | None = Field(default=None, ge=0)
    annualRepairs: float | None = Field(default=None, ge=0)
    vacancyPct: float | None = Field(default=None, ge=0, le=100)
    downPct: float | None = Field(default=None, ge=0, le=100)
    interestPct: float | None = Field(default=None, ge=0, le=100)
    years: int | None = Field(default=None, ge=1, le=50)


class AreaQuestion(BaseModel):
    model_config = ConfigDict(extra="forbid", allow_inf_nan=False)
    topics: list[Literal["trend", "growth", "leastDecline", "investment", "schools",
                         "language", "income", "populationGroups"]] = Field(min_length=1, max_length=8)
    language: Literal["zh", "en"]
    city: str = Field(default="", max_length=120)
    region: str = Field(default="", max_length=160)
    address: str = Field(default="", max_length=256)
    radiusKm: float = Field(default=5, gt=0, le=100)
    category: Literal["Condo", "Freehold", "Commercial"] | None = None
    bedrooms: int | None = Field(default=None, ge=0, le=30)
    startMonth: str | None = Field(default=None, pattern=r"^20\d\d-(0[1-9]|1[0-2])$")
    endMonth: str | None = Field(default=None, pattern=r"^20\d\d-(0[1-9]|1[0-2])$")
    scenario: Scenario | None = None


_MONTH = re.compile(r"(?<!\d)(20\d{2})\s*[-年]\s*(1[0-2]|0?[1-9])(?!\d)\s*月?")
_MONTH_END = re.compile(r"\s*(?:至|到|和|—|~|–)\s*(1[0-2]|0?[1-9])\s*月")


def ground_question(q: AreaQuestion, messages) -> AreaQuestion:
    """Keep explicit month scopes for elliptical follow-ups, and mixed lookup topics."""
    users = [m["content"] for m in messages if m["role"] == "user"]
    current = users[-1]
    update = {}
    source = current
    if (not _MONTH.search(current) and not (q.startMonth or q.endMonth)
            and re.search(r"这附近|同一|同样|换成|刚才|沿用|same area|same period", current, re.I)
            and not re.search(r"最近|去年|今年|过去|近\d|last |past |this year", current, re.I)):
        source = users[-2] if len(users) >= 2 else current
    dates = list(_MONTH.finditer(source))
    # Respect open-ended or explicitly different comparisons interpreted by the
    # model; a single named month on its own means that month, not a trailing year.
    if dates and not re.search(r"以来|至今|之前|之后|同比|环比|since|before|after|year.over.year", source, re.I):
        first, last = dates[0], dates[-1]
        start = f"{first[1]}-{int(first[2]):02d}"
        end = f"{last[1]}-{int(last[2]):02d}"
        short_end = _MONTH_END.match(source[last.end():])
        if short_end:
            end = f"{last[1]}-{int(short_end[1]):02d}"
        if source == current or not (q.startMonth or q.endMonth):
            update.update(startMonth=start, endMonth=end)
    # A combined research request can otherwise lose one of its clauses during
    # extraction. Only add explicitly requested factual lookup clauses.
    topics = list(q.topics)
    for clause in re.split(r"[，,。；;？?！!]", current):
        if re.search(r"不(?:要|用|必|查|看|含)|无需|忽略|exclude|without|not |ignore", clause, re.I):
            continue
        for topic, pattern in (("schools", r"学区|入学归属|catchment"),
                               ("populationGroups", r"族群|族裔|人种|ethnic composition"),
                               ("language", r"母语|家庭语言|语言分布|人口.{0,8}语言"),
                               ("income", r"家庭收入|住户收入|居民收入|household income")):
            if topic not in topics and re.search(pattern, clause, re.I):
                topics.append(topic)
    return q.model_copy(update={**update, "topics": topics})


def shift_month(day: date, n: int) -> date:
    year, month = divmod(day.year * 12 + day.month - 1 + n, 12)
    return date(year, month + 1, 1)


def period(q: AreaQuestion, today: date) -> tuple[date, date]:
    last = date.fromisoformat(q.endMonth + "-01") if q.endMonth else (
        date.fromisoformat(q.startMonth + "-01") if q.startMonth else shift_month(today, -1))
    first = date.fromisoformat(q.startMonth + "-01") if q.startMonth else shift_month(
        last, -11 if "investment" in q.topics else -1)
    if first > last or shift_month(first, 36) <= last:
        raise ValueError("Invalid reporting window")
    return first, last


def _anchor(db, q, messages):
    if not any(q.address.casefold() in m["content"].casefold() for m in messages if m["role"] == "user"):
        return None
    return public_address_location(db, q.address.strip())


def _aggregates(db, q, city, first, last, *, point=None, by_region=False, investment=False):
    # Only aggregate facts that the public listing DTO exposes. No raw records,
    # restricted fields, listing remarks or individual census data are queried.
    month = func.to_char(Listing.close_date, "YYYY-MM")
    dimension = Listing.listing_type if investment else month
    dims = [Listing.city_region, dimension] if by_region else [dimension]
    amount = Listing.close_price
    if investment:
        amount = case((Listing.listing_type == "sale", amount),
                      (func.lower(Listing.normalized_payload["pricePeriod"].astext)
                       .in_(["month", "monthly"]), amount))
    valid = case((amount > 0, amount))
    stmt = (select(*dims, func.count(), func.count(valid), func.percentile_cont(0.5).within_group(valid))
            .select_from(Listing).join(Source)
            .where(Source.active.is_(True), Listing.access_locked.is_(False),
                   func.lower(Listing.city) == city.lower(), Listing.currency == "CAD",
                   Listing.status == "sold", Listing.close_date >= first,
                   Listing.close_date < shift_month(last, 1),
                   Listing.listing_type.in_(["sale", "rent"] if investment else ["sale"])))
    if q.category:
        stmt = stmt.where(Listing.normalized_payload["category"].astext == q.category)
    if q.bedrooms is not None:
        stmt = stmt.where(Listing.bedrooms == q.bedrooms)
    if by_region:
        stmt = stmt.where(Listing.city_region.is_not(None), Listing.city_region != "")
    if q.region:
        stmt = stmt.where(func.lower(Listing.city_region) == q.region.lower())
    if point:
        stmt = stmt.outerjoin(ListingPoint, ListingPoint.listing_id == Listing.id).where(text_condition({
            "near_latitude": point[0], "near_longitude": point[1], "near_radius_meters": q.radiusKm * 1000}))
    return db.execute(stmt.group_by(*dims).order_by(*dims)).all()


def _cell(value):
    return re.sub(r"[\n\r|]", " ", str(value))


def table(headers, rows):
    def line(fields):
        return "| " + " | ".join(map(_cell, fields)) + " |"
    return "\n".join([line(headers), line(["---"] * len(headers)), *(line(row) for row in rows)])


def _cash_flow(sc, median_price, median_rent, zh):
    labels = {
        "annualTax": "年地税", "monthlyFees": "月管理费", "annualInsurance": "年保险费",
        "annualRepairs": "年维修费", "vacancyPct": "空置率%", "downPct": "首付%",
        "interestPct": "年利率%", "years": "摊还年数", "purchasePrice": "买入价", "monthlyRent": "月租",
    }
    inputs = sc.model_dump(exclude_none=True)
    lines = [("输入假设：" if zh else "Scenario inputs (CAD / %): ") +
             " · ".join(f"{labels[k] if zh else k} {v:g}" for k, v in inputs.items())]
    price = sc.purchasePrice or median_price
    rent = sc.monthlyRent or median_rent
    if not price or not rent:
        return lines + ["计算还缺买入价或已确认的月租。" if zh else "A purchase price and confirmed monthly rent are needed."]
    price, rent = float(price), float(rent)
    lines.append((f"计算基数：买价 {price:,.2f}，月租 {rent:,.2f} CAD；未指定的基数采用表中本范围中位数。" if zh else
                  f"Basis: price {price:,.2f}, monthly rent {rent:,.2f} CAD; unspecified bases use local medians."))
    missing = [k for k in ("annualTax", "monthlyFees", "annualInsurance", "annualRepairs", "vacancyPct")
               if k not in inputs]
    if missing:
        return lines + [("净回报还缺：" if zh else "Net yield needs: ") +
                        "、".join(labels[k] if zh else k for k in missing)]
    noi = rent * 12 * (1 - sc.vacancyPct / 100) - sc.annualTax - sc.monthlyFees * 12 - sc.annualInsurance - sc.annualRepairs
    lines.append((f"年净运营收入 {noi:,.2f} CAD；融资前净收益率 {100 * noi / price:.2f}%。" if zh else
                  f"Annual net operating income CAD {noi:,.2f}; unlevered net yield {100 * noi / price:.2f}%."))
    if sc.downPct == 100:
        payment = 0
    elif None in (sc.downPct, sc.interestPct, sc.years):
        return lines + ["计算贷后现金流还需首付比例、年利率和摊还期。" if zh else
                        "For after-debt cash flow provide down %, annual interest % and amortization years."]
    else:
        principal = price * (1 - sc.downPct / 100)
        rate = math.expm1(math.log1p(sc.interestPct / 200) / 6)
        months = sc.years * 12
        payment = principal * rate / -math.expm1(-months * math.log1p(rate)) if rate else principal / months
    lines.append((f"每月按揭本息 {payment:,.2f} CAD；税前月现金流 {noi / 12 - payment:,.2f} CAD。"
                  "按固定利率半年复利、按月还款，不含贷款保险及交易税费。" if zh else
                  f"Monthly debt service CAD {payment:,.2f}; pre-tax monthly cash flow CAD {noi / 12 - payment:,.2f}. "
                  "Fixed nominal rate compounded semiannually; excludes mortgage insurance and closing costs."))
    return lines


def _market(db, q, city, point, today):
    zh = q.language == "zh"
    try:
        first, last = period(q, today)
    except ValueError:
        return ["请选择顺序正确、最多 36 个月的比较区间。" if zh else "Choose an ordered window of up to 36 months."]
    if last >= today.replace(day=1):
        return ["请选择已结束的完整月份，不能用未结束或未来月份做比较。" if zh else "Select completed calendar months."]
    start, end = first.isoformat()[:7], last.isoformat()[:7]
    scope = " · ".join(filter(None, [city, q.region, f"{q.address} ({q.radiusKm:g} km)" if point else "",
                         q.category or ("全部房型" if zh else "All types"),
                         f"{q.bedrooms} 卧 / bedrooms" if q.bedrooms is not None else ""]))
    lines = [f"{scope} · {start} — {end} · CAD"]
    if get_settings().test_fixtures_allowed:
        lines.append("隔离测试目录，不代表真实市场。" if zh else "Isolated test catalog; not the real market.")
    if "trend" in q.topics:
        rows = {m: (n, k, price) for m, n, k, price in _aggregates(db, q, city, first, last, point=point)}
        series = []
        current = first
        while current <= last:
            m = current.isoformat()[:7]
            n, k, price = rows.get(m, (0, 0, None))
            series.append([m, f"{k}/{n}", f"{price:,.0f}" if price is not None else "—"])
            current = shift_month(current, 1)
        lines.append(table(["月份", "有效/已售", "成交中位价 CAD"] if zh else
                           ["Month", "Priced/sold", "Median close CAD"], series))
    if {"growth", "leastDecline"}.intersection(q.topics):
        changes = []
        groups = {}
        for region, m, n, k, price in _aggregates(db, q, city, first, last, point=point, by_region=True):
            groups.setdefault(region, {})[m] = (k, price)
        for region, months in groups.items():
            if first == last or min(months.get(m, (0,))[0] for m in (start, end)) < 3:
                continue
            a, b = months[start], months[end]
            changes.append(((b[1] / a[1] - 1) * 100, region, a, b))
        for topic in ("growth", "leastDecline"):
            if topic not in q.topics:
                continue
            growth = topic == "growth"
            lines.append((("成交中位价涨幅最大" if growth else "下跌区域中跌幅最小") if zh else
                          ("Largest observed increase" if growth else "Smallest decline among declining areas")))
            ranked = sorted((r for r in changes if (r[0] > 0 if growth else r[0] < 0)),
                            key=lambda r: (-r[0], r[1]))[:5]
            if not ranked:
                lines.append("没有符合方向且两期各有至少 3 个有效成交价的区域。" if zh else
                             "No eligible area in this direction with at least three valid prices in each period.")
                continue
            lines.append(table(["区域", start, end, "变动", "两期样本"] if zh else
                               ["Area", start, end, "Change", "Samples"],
                               [[r, f"{a[1]:,.0f}", f"{b[1]:,.0f}", f"{pct:+.1f}%", f"{a[0]}/{b[0]}"]
                                for pct, r, a, b in ranked]))
    if "investment" in q.topics:
        scopes = [(scope, q, point)]
        if point or q.region:
            scopes.append((city, q.model_copy(update={"region": ""}), None))
        summary = []
        scenario_lines = []
        for name, query, center in scopes:
            data = {t: (k, n, v) for t, n, k, v in
                    _aggregates(db, query, city, first, last, point=center, investment=True)}
            s, r = data.get("sale", (0, 0, None)), data.get("rent", (0, 0, None))
            gross = f"{1200 * r[2] / s[2]:.2f}%" if s[2] and r[2] else "—"
            if not summary and q.scenario is not None:
                scenario_lines = _cash_flow(q.scenario, s[2], r[2], zh)
            summary.append([name, f"{s[2]:,.0f}" if s[2] else "—", f"{s[0]}/{s[1]}",
                            f"{r[2]:,.0f}" if r[2] else "—", f"{r[0]}/{r[1]}", gross])
        lines += [table(["范围", "成交中位价", "有效/已售", "成交月租中位数", "有效/已租", "参考毛回报"] if zh else
                        ["Scope", "Median close", "Priced/sold", "Median monthly rent", "Valid/leased", "Gross proxy"],
                        summary),
                  ("参考值用两组中位数计算，不是单套房的回报。租金周期未确认的不年化。"
                   "净回报还需地税、管理费、保险、维修和空置；贷款本息另计入现金流。" if zh else
                   "Gross proxy uses separate medians, not one property's return. Unknown rent periods are excluded. "
                   "Net yield needs operating costs and vacancy; debt service also affects cash flow.")]
        lines.extend(scenario_lines)
    lines.append("来源：房源目录已成交记录。样本结构变化也会改变中位价，不等于单套房升值或预测。" if zh else
                 "Source: public closed listings. A change in mix affects medians; not same-home appreciation or a forecast.")
    return lines


CENSUS = {
    "income": ("2020 年私人住户税前总收入中位数为 84,000 加元。", "Median total household income in 2020: CAD 84,000.",
               "2022/07/9877-City-Planning-2021-Census-Backgrounder-Families-Hhlds-Marital-Status-Income.pdf"),
    "language": ("50.2% 的居民只报告英语为母语。母语和在家使用的语言是不同指标。",
                 "50.2% reported English as their sole mother tongue. Mother tongue differs from home language.",
                 "2022/08/868f-2021-Census-Backgrounder-Language-FINAL.pdf"),
    "populationGroups": ("按普查中的 racialized group 口径，占比为 55.7%；南亚裔 14.0%、华裔 10.7%、黑人 9.6%。",
                         "55.7% identified with racialized groups: South Asian 14.0%, Chinese 10.7%, Black 9.6%.",
                         "2023/03/8ff2-2021-Census-Backgrounder-Immigration-Ethnoracial-Mobility-Migration-Religion-FINAL1.1-corrected.pdf"),
}


def report(q: AreaQuestion, messages, today: date) -> str:
    zh = q.language == "zh"
    city, point = q.city.strip(), None
    market = bool({"trend", "growth", "leastDecline", "investment"}.intersection(q.topics))
    lines = []
    if market or q.address:
        listing_service._require_provider()
        with listing_service._session() as db:
            if q.address:
                anchor = _anchor(db, q, messages)
                if not anchor or not anchor[0]:
                    return ("没有唯一匹配的公开地址，请选一套房或提供含单元号的地址。" if zh else
                            "No unique public location. Which listing or full address should I use?")
                city, *point = anchor
            if market and city:
                lines.extend(_market(db, q, city, point, today))
    if not city:
        return "你想查哪个城市或哪个房源地址？" if zh else "Which city or listing address should I use?"
    if "schools" in q.topics:
        lines.append((f"{q.address or city} 的入学归属要按教育局、年级、课程和入学年份核实，距离不等于学区。"
                      if zh else f"For {q.address or city}, check board, grade, program and entry year; proximity is not eligibility."))
        if city.casefold() == "toronto":
            lines += ["TDSB · https://www.tdsb.on.ca/Find-your/School/By-Home-Address",
                      "TCDSB (elementary) · https://www.tcdsb.org/page/school-locator/"]
        elif city.casefold() == "markham":
            lines.append("YRDSB · https://schoollocator.yrdsb.ca/")
        lines.append("Ontario · https://www.ontario.ca/page/find-elementary-or-secondary-school")
    for topic in dict.fromkeys(q.topics):
        if topic not in CENSUS:
            continue
        if city.casefold() != "toronto":
            lines.append(f"{city}：没有已核实的此项普查数据。" if zh else f"No verified {topic} profile for {city}.")
            continue
        fact = CENSUS[topic]
        lines.append(("多伦多市全市 · 2021 年普查（不能代表街区或个人）： " if zh else
                      "City of Toronto · 2021 Census (citywide, not neighbourhood or individual): ") + fact[0 if zh else 1]
                     + "\nhttps://www.toronto.ca/wp-content/uploads/" + fact[2])
    return "\n\n".join(lines)
