"""Credit policy service.

Call sites must be limited to AI model invocations. Subscription saves are
structured once; scheduled matching must never call this service.
"""
from __future__ import annotations

from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.errors import InsufficientCredit
from app.repositories.credit import charge_credit, credit_balance, rate_amount

settings = get_settings()


def charge_for_agent_search(session: Session, subject_type: str, subject_id: str, reference_id: str) -> None:
    amount = rate_amount(session, "agent_search_sample", settings.agent_search_sample_cost)
    charge_credit(
        session,
        subject_type=subject_type,
        subject_id=subject_id,
        amount=amount,
        reason="agent_search",
        rate_code="agent_search_sample",
        reference_type="agent_search",
        reference_id=reference_id,
        idempotency_key=f"agent-search:{reference_id}",
    )


def charge_for_ai_analysis(session: Session, subject_type: str, subject_id: str, version_id: str) -> None:
    amount = rate_amount(session, "ai_analysis_sample", settings.ai_analysis_sample_cost)
    charge_credit(
        session,
        subject_type=subject_type,
        subject_id=subject_id,
        amount=amount,
        reason="ai_analysis",
        rate_code="ai_analysis_sample",
        reference_type="ai_analysis_version",
        reference_id=version_id,
        idempotency_key=f"ai-analysis:{version_id}",
    )


def ensure_credit_available(session: Session, subject_type: str, subject_id: str, amount: int) -> None:
    balance = credit_balance(session, subject_type, subject_id)
    if balance["available"] < amount:
        raise InsufficientCredit(
            f"available={balance['available']}, required={amount}"
        )
