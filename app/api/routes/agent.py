from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Path, Request
from sqlalchemy.orm import Session

from app.api.deps import (
    IdempotencyKey,
    Limit,
    OptionalCursor,
    current_subject,
    require_subject,
)
from app.api.errors import ApiError
from app.core.db import get_session
from app.services import agent_history, agent_service
from app.schemas.generated import (
    AgentMessageRequest,
    AgentReply,
    ConversationPage,
    GuestStateSyncRequest,
    GuestStateSyncResult,
    MessagePage,
)
router = APIRouter(tags=["Agent"])


def _accepts_json(value: str) -> bool:
    choices: dict[str, float] = {}
    for entry in value.lower().split(","):
        media, *params = (part.strip() for part in entry.split(";"))
        if media in ("application/json", "application/*", "*/*"):
            try:
                q = float(next((p[2:] for p in params if p.startswith("q=")), "1"))
            except ValueError:
                q = 0
            choices[media] = max(choices.get(media, 0), q if 0 <= q <= 1 else 0)
    return choices.get("application/json", choices.get("application/*", choices.get("*/*", 0))) > 0


@router.post(
    "/v1/agent/messages",
    operation_id="sendAgentMessage",
    response_model=AgentReply,
    response_model_exclude_unset=True,
)
def send_agent_message(
    body: AgentMessageRequest,
    request: Request,
    subject: str | None = Depends(current_subject),
) -> AgentReply:
    if request.headers.get("content-type", "").partition(";")[0].strip().lower() != "application/json":
        raise ApiError(415, "UNSUPPORTED_MEDIA_TYPE", "此入口仅接受 JSON 对话请求。")
    if not _accepts_json(request.headers.get("accept", "*/*")):
        raise ApiError(406, "NOT_ACCEPTABLE", "此入口仅提供 JSON 对话回复。")
    return agent_service.reply(body, subject)


@router.get(
    "/v1/me/conversations",
    operation_id="listConversations",
    response_model=ConversationPage,
)
def list_conversations(
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str = Depends(require_subject),
    db: Session = Depends(get_session),
) -> ConversationPage:
    return agent_history.conversations(db, subject, cursor, limit)


@router.get(
    "/v1/me/conversations/{conversation_id}/messages",
    operation_id="listConversationMessages",
    response_model=MessagePage,
)
def list_conversation_messages(
    conversation_id: Annotated[str, Path(min_length=1)],
    cursor: OptionalCursor = None,
    limit: Limit = 20,
    subject: str = Depends(require_subject),
    db: Session = Depends(get_session),
) -> MessagePage:
    return agent_history.messages(db, subject, conversation_id, cursor, limit)


@router.post(
    "/v1/me/guest-state/sync",
    operation_id="syncGuestState",
    response_model=GuestStateSyncResult,
)
def sync_guest_state(
    body: GuestStateSyncRequest,
    idempotency_key: IdempotencyKey,
    subject: str = Depends(require_subject),
) -> GuestStateSyncResult:
    raise ApiError(
        409,
        "SYNC_POLICY_UNCONFIRMED",
        "同步合并规则尚待确认。",
        retryable=False,
        pending_decisions=["SYNC-01"],
    )
