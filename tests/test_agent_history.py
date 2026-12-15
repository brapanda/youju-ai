from datetime import datetime, timezone
from uuid import UUID

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import Session

from app.api.deps import require_subject
from app.core.db import get_session
from app.main import app
from app.models.domain import Conversation, ConversationMessage


def seed(db):
    when = datetime(2026, 1, 1, tzinfo=timezone.utc)
    for key, kind, owner in [(3, "user", "A"), (2, "user", "B"), (4, "guest", "A"), (1, "user", "A")]:
        db.add(Conversation(id=UUID(int=key), subject_type=kind, subject_id=owner,
                            created_at=when, updated_at=when, title=None))
    db.flush()
    for key, conversation, role, content in [
        (12, 1, "assistant", {"content": "我的回复", "internal": "不应返回"}),
        (11, 1, "user", "旧文本"),
        (13, 2, "user", {"text": "B 的提问"}),
    ]:
        db.add(ConversationMessage(id=UUID(int=key), conversation_id=UUID(int=conversation), role=role,
                                   content=content, created_at=when))
    db.commit()


@pytest.fixture
def history_client(tmp_path, monkeypatch):
    engine = create_engine(f"sqlite:///{tmp_path}/history.sqlite")
    # Only the two read-side tables are needed; SQLite uses JSON in place of JSONB.
    with engine.begin() as conn:
        conn.exec_driver_sql("""CREATE TABLE conversations (id CHAR(32) PRIMARY KEY, subject_type TEXT,
            subject_id TEXT, title TEXT, created_at DATETIME, updated_at DATETIME)""")
        conn.exec_driver_sql("""CREATE TABLE conversation_messages (id CHAR(32) PRIMARY KEY, conversation_id CHAR(32),
            role TEXT, content JSON, created_at DATETIME)""")
    with Session(engine) as db:
        seed(db)

    def session():
        with Session(engine) as db:
            yield db

    monkeypatch.setitem(app.dependency_overrides, get_session, session)
    with TestClient(app) as client:
        yield client
    engine.dispose()


BASE = "/v1/me/conversations"


def messages(key):
    return f"{BASE}/{UUID(int=key)}/messages"


def test_account_list_and_message_pages(history_client, monkeypatch):
    monkeypatch.setitem(app.dependency_overrides, require_subject, lambda: "A")
    first = history_client.get(BASE, params={"limit": 1}).json()
    assert [row["id"] for row in first["items"]] == [str(UUID(int=1))]
    assert first["page"]["total"] == 2 and first["items"][0]["title"] == ""
    second = history_client.get(BASE, params={"cursor": first["page"]["nextCursor"], "limit": 1}).json()
    assert [row["id"] for row in second["items"]] == [str(UUID(int=3))]
    assert second["page"]["nextCursor"] is None

    first = history_client.get(messages(1), params={"limit": 1}).json()
    assert first["page"]["total"] == 2 and first["items"][0]["content"] == "旧文本"
    second = history_client.get(messages(1), params={"cursor": first["page"]["nextCursor"]}).json()
    assert [(m["role"], m["content"]) for m in second["items"]] == [("assistant", "我的回复")]
    assert "internal" not in second["items"][0] and second["page"]["nextCursor"] is None
    assert history_client.get(messages(3)).json()["page"]["total"] == 0


def test_account_history_requires_owner_and_scoped_cursor(history_client, monkeypatch):
    for path in (BASE, messages(1)):
        for headers in ({}, {"Authorization": "Bearer unverified"}):
            assert history_client.get(path, headers=headers).status_code == 401
    monkeypatch.setitem(app.dependency_overrides, require_subject, lambda: "A")
    page = history_client.get(BASE, params={"limit": 1}).json()["page"]
    message_page = history_client.get(messages(1), params={"limit": 1}).json()["page"]
    for path in (messages(2), messages(4), messages(99), BASE + "/client-id/messages"):
        response = history_client.get(path)
        assert response.status_code == 404 and response.json()["error"]["code"] == "NOT_FOUND"
    assert history_client.get(messages(1), params={"cursor": page["nextCursor"]}).status_code == 409
    assert history_client.get(messages(3), params={"cursor": message_page["nextCursor"]}).status_code == 409
    monkeypatch.setitem(app.dependency_overrides, require_subject, lambda: "B")
    assert history_client.get(BASE, params={"cursor": page["nextCursor"]}).status_code == 409
    assert history_client.get(messages(1), params={"cursor": message_page["nextCursor"]}).status_code == 404
    assert history_client.get(messages(2)).json()["items"][0]["content"] == "B 的提问"
