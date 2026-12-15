from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Path

from app.api.deps import (
    IdempotencyKey,
    Limit,
    OptionalCursor,
    require_subject,
)
from app.api.errors import not_confirmed
from app.schemas.generated import (
    AnalysisCreateRequest,
    ErrorEnvelope,
    SubscriptionCreateRequest,
)

router = APIRouter()

_PENDING_RESPONSES = {501: {"model": ErrorEnvelope}}


@router.get(
    "/v1/subscriptions",
    operation_id="listSubscriptions",
    tags=["Subscriptions"],
    responses=_PENDING_RESPONSES,
)
def list_subscriptions(
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str = Depends(require_subject),
) -> ErrorEnvelope:
    raise not_confirmed("SUB-01")


@router.post(
    "/v1/subscriptions",
    operation_id="createSubscription",
    tags=["Subscriptions"],
    responses=_PENDING_RESPONSES,
)
def create_subscription(
    body: SubscriptionCreateRequest,
    idempotency_key: IdempotencyKey,
    subject: str = Depends(require_subject),
) -> ErrorEnvelope:
    raise not_confirmed("SUB-01")


@router.delete(
    "/v1/subscriptions/{subscription_id}",
    operation_id="cancelSubscription",
    tags=["Subscriptions"],
    responses=_PENDING_RESPONSES,
)
def cancel_subscription(
    subscription_id: Annotated[str, Path(min_length=1)],
    idempotency_key: IdempotencyKey,
    subject: str = Depends(require_subject),
) -> ErrorEnvelope:
    raise not_confirmed("SUB-01")


@router.get(
    "/v1/credits",
    operation_id="getCredits",
    tags=["Credit"],
    responses=_PENDING_RESPONSES,
)
def get_credits(subject: str = Depends(require_subject)) -> ErrorEnvelope:
    raise not_confirmed("CREDIT-01")


@router.get(
    "/v1/credits/transactions",
    operation_id="listCreditTransactions",
    tags=["Credit"],
    responses=_PENDING_RESPONSES,
)
def list_credit_transactions(
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str = Depends(require_subject),
) -> ErrorEnvelope:
    raise not_confirmed("CREDIT-01")


@router.post(
    "/v1/analyses",
    operation_id="createAnalysis",
    tags=["Analysis"],
    responses=_PENDING_RESPONSES,
)
def create_analysis(
    body: AnalysisCreateRequest,
    idempotency_key: IdempotencyKey,
    subject: str = Depends(require_subject),
) -> ErrorEnvelope:
    raise not_confirmed("AI-01")


@router.get(
    "/v1/analyses/{analysis_id}",
    operation_id="getAnalysis",
    tags=["Analysis"],
    responses=_PENDING_RESPONSES,
)
def get_analysis(
    analysis_id: Annotated[str, Path(min_length=1)],
    subject: str = Depends(require_subject),
) -> ErrorEnvelope:
    raise not_confirmed("AI-01")
