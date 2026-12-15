"""Read contract-shaped text history for a previously authenticated account."""
from __future__ import annotations

from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.api.errors import ApiError, data_unavailable
from app.api.pagination import decode_cursor, page_info
from app.models.domain import Conversation, ConversationMessage
from app.schemas.generated import ConversationPage, ConversationSummary, Message, MessagePage


def _account_conversations(subject: str):
    return select(Conversation).where(Conversation.subject_type == "user", Conversation.subject_id == subject)


def conversations(db: Session, subject: str, cursor: str | None, limit: int) -> ConversationPage:
    context = {"operation": "listConversations", "subject": subject}
    offset = decode_cursor(context, cursor)
    query = _account_conversations(subject)
    try:
        total = db.execute(select(func.count()).select_from(query.subquery())).scalar_one()
        ordered = query.order_by(Conversation.updated_at.desc(), Conversation.id.asc())
        items = [
            ConversationSummary.model_validate({"id": str(row.id), "title": row.title or "", "updatedAt": row.updated_at})
            for row in db.scalars(ordered.offset(offset).limit(limit))
        ]
    except SQLAlchemyError:
        raise data_unavailable("对话历史暂时不可用。") from None
    return ConversationPage(items=items, page=page_info(limit=limit, offset=offset, total=total, context=context))


def _message(row: ConversationMessage) -> Message:
    # Older JSONB rows may hold the text itself. Never stringify non-text
    # payloads (which can include private metadata) into the public transcript.
    text = row.content
    if isinstance(text, dict):
        text = text.get("content", text.get("text"))
    if not isinstance(text, str) or not text or row.role not in ("user", "assistant"):
        raise data_unavailable("消息没有可读取的对话文本。")
    return Message.model_validate({"id": str(row.id), "role": row.role, "createdAt": row.created_at, "content": text})


def messages(db: Session, subject: str, conversation_id: str, cursor: str | None, limit: int) -> MessagePage:
    missing = ApiError(404, "NOT_FOUND", "对话不存在。")
    try:
        identifier = UUID(conversation_id)
    except ValueError:
        raise missing from None
    owned_id = _account_conversations(subject).where(Conversation.id == identifier).with_only_columns(Conversation.id)
    try:
        if db.scalar(owned_id) is None:
            raise missing
        context = {"operation": "listConversationMessages", "subject": subject, "conversation": str(identifier)}
        offset = decode_cursor(context, cursor)
        # Recheck ownership in each read without locking an account row.
        query = select(ConversationMessage).where(ConversationMessage.conversation_id.in_(owned_id))
        total = db.execute(select(func.count()).select_from(query.subquery())).scalar_one()
        ordered = query.order_by(ConversationMessage.created_at.asc(), ConversationMessage.id.asc())
        items = [_message(row) for row in db.scalars(ordered.offset(offset).limit(limit))]
    except SQLAlchemyError:
        raise data_unavailable("对话消息暂时不可用。") from None
    return MessagePage(items=items, page=page_info(limit=limit, offset=offset, total=total, context=context))
