"""Transactional Credit ledger.

Only AI model calls should invoke `charge_credit`. Normal filters, map reads,
and cached report reads must not call this function. The caller must provide a
fresh Session (the FastAPI dependency and worker do).
"""
from __future__ import annotations

from datetime import date

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.db import SessionLocal
from app.core.errors import InsufficientCredit
from app.models.domain import CreditAccount, CreditLedger, CreditRate

settings = get_settings()


def _month() -> date:
    today = date.today()
    return today.replace(day=1)


def _quota(session: Session, subject_type: str) -> int:
    key = "credit.user_monthly_free" if subject_type == "user" else "credit.guest_monthly_free"
    rate = session.get(CreditRate, key)
    if rate is not None and rate.active:
        return rate.amount
    return settings.user_monthly_free_credit if subject_type == "user" else settings.guest_monthly_free_credit


def charge_credit(
    session: Session,
    *,
    subject_type: str,
    subject_id: str,
    amount: int,
    reason: str,
    idempotency_key: str,
    rate_code: str | None = None,
    reference_type: str | None = None,
    reference_id: str | None = None,
) -> CreditLedger:
    """Atomically debit Credit and write an idempotent ledger row.

    Repeating the same idempotency_key returns the existing ledger entry and
    never debits twice. Insufficient balance rolls back without partial writes.
    """
    if amount <= 0:
        raise ValueError("amount must be positive")

    try:
        with session.begin():
            existing = session.scalar(
                select(CreditLedger).where(CreditLedger.idempotency_key == idempotency_key)
            )
            if existing is not None:
                return existing

            month = _month()
            account = session.scalar(
                select(CreditAccount)
                .where(CreditAccount.subject_type == subject_type)
                .where(CreditAccount.subject_id == subject_id)
                .where(CreditAccount.month == month)
                .with_for_update()
            )
            if account is None:
                account = CreditAccount(
                    subject_type=subject_type,
                    subject_id=subject_id,
                    month=month,
                    free_quota=_quota(session, subject_type),
                    bonus_quota=0,
                    used=0,
                )
                session.add(account)
                session.flush()

            available = account.free_quota + account.bonus_quota - account.used
            if available < amount:
                raise InsufficientCredit(f"available={available}, required={amount}")

            entry = CreditLedger(
                account_id=account.id,
                delta=-amount,
                reason=reason,
                rate_code=rate_code,
                reference_type=reference_type,
                reference_id=reference_id,
                idempotency_key=idempotency_key,
            )
            session.add(entry)
            account.used += amount
            session.flush()
            return entry
    except IntegrityError:
        # Concurrent request with the same idempotency key won the race.
        session.rollback()
        with SessionLocal() as retry_session:
            entry = retry_session.scalar(
                select(CreditLedger).where(CreditLedger.idempotency_key == idempotency_key)
            )
            if entry is None:
                raise
            retry_session.expunge(entry)
            return entry


def credit_balance(session: Session, subject_type: str, subject_id: str) -> dict[str, int]:
    account = session.scalar(
        select(CreditAccount)
        .where(CreditAccount.subject_type == subject_type)
        .where(CreditAccount.subject_id == subject_id)
        .where(CreditAccount.month == _month())
    )
    if account is None:
        quota = _quota(session, subject_type)
        return {"quota": quota, "used": 0, "available": quota}
    available = account.free_quota + account.bonus_quota - account.used
    return {
        "quota": account.free_quota + account.bonus_quota,
        "used": account.used,
        "available": available,
    }


def rate_amount(session: Session, code: str, default: int) -> int:
    rate = session.get(CreditRate, code)
    if rate is not None and rate.active:
        return rate.amount
    return default
