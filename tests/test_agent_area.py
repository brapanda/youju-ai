from datetime import date

import pytest
from pydantic import ValidationError

from app.services import agent_area as area


def test_market_compares_first_and_last_month_not_listing_mix_or_positive_declines(monkeypatch):
    q = area.AreaQuestion(topics=["trend", "growth", "leastDecline"], city="Toronto", category="Condo",
                          language="zh", startMonth="2026-10", endMonth="2026-11")
    def aggregates(db, query, city, first, last, **kwargs):
        if not kwargs.get("by_region"):
            return [("2026-10", 14, 12, 600000), ("2026-11", 14, 12, 602000)]
        return [(region, month, 4, count, price) for region, count, last_price in [
            ("Gain", 3, 110), ("Small loss", 3, 98), ("Large loss", 4, 70), ("Thin", 2, 200)]
                for month, price in [("2026-10", 100), ("2026-11", last_price)]]
    monkeypatch.setattr(area, "_aggregates", aggregates)
    report = "\n".join(area._market(None, q, q.city, None, date(2026, 12, 8)))
    assert "12/14" in report and "+10.0%" in report and "Thin" not in report
    assert report.index("Small loss") < report.index("Large loss")
    assert "| Gain" not in report.split("下跌区域中跌幅最小")[-1]


def test_operating_return_is_separate_from_debt_service_and_unknown_costs():
    sc = area.Scenario(purchasePrice=600000, monthlyRent=2500, annualTax=3000, monthlyFees=300,
                       annualInsurance=1200, annualRepairs=1200, vacancyPct=0,
                       downPct=20, interestPct=0, years=25)
    result = "\n".join(area._cash_flow(sc, None, None, True))
    assert "21,000.00" in result and "3.50%" in result and "1,600.00" in result and "150.00" in result
    result = "\n".join(area._cash_flow(sc.model_copy(update={"annualTax": None}), None, None, True))
    assert "净回报还缺：年地税" in result and "现金流" not in result


def test_census_and_school_scope_and_sources_are_distinct():
    q = area.AreaQuestion(topics=["income", "language", "populationGroups", "schools"],
                          city="Toronto", language="zh")
    report = area.report(q, [], date(2026, 12, 8))
    assert all(t in report for t in ["2020", "84,000", "50.2%", "55.7%", "全市", "tdsb.on.ca"])
    other = area.report(q.model_copy(update={"city": "Markham"}), [], date(2026, 12, 8))
    assert "84,000" not in other and "yrdsb.ca" in other


def test_invalid_report_inputs_are_not_silently_accepted():
    with pytest.raises(ValidationError):
        area.AreaQuestion(topics=["growth"], language="zh", sort_by="race")
    with pytest.raises(ValidationError):
        area.Scenario(interestPct=-1)
    q = area.AreaQuestion(topics=["trend"], language="en", startMonth="2026-10", endMonth="2025-01")
    with pytest.raises(ValueError):
        area.period(q, date(2026, 12, 8))


def test_retain_previous_explicit_month_and_all_requested_sources():
    q = area.AreaQuestion(topics=["investment"], language="zh")
    messages = [{"role": "user", "content": "分析 101 Agent Fixture Lane，2026 年 2 月的成交。"},
                {"role": "assistant", "content": "已定位。"},
                {"role": "user", "content": "那这附近投资回报怎样？和全市同类比。"}]
    report = area.ground_question(q, messages)
    assert report.startMonth == report.endMonth == "2026-02"
    messages[-1]["content"] = "多伦多市的族群、语言、收入数据能看吗？学区房入学归属要去哪里确认？"
    q = q.model_copy(update={"topics": ["populationGroups", "language", "income"]})
    assert area.ground_question(q, messages).topics == [*q.topics, "schools"]
