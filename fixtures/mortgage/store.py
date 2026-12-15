"""SQLite is private to a single fixture process. Each state transition is one transaction."""
import hashlib
import hmac
import secrets
import sqlite3
from datetime import datetime, timezone
from uuid import uuid4

from app.api.errors import ApiError, cursor_expired
from .protocol import DEFAULT_LOAN, SCENARIO, TIMING, dumps, invalid, loads, payment


def uid():
    return uuid4().hex


def stamp(now):
    return datetime.fromtimestamp(now, timezone.utc).isoformat().replace("+00:00", "Z")


def missing():
    return ApiError(404, "NOT_FOUND", "资源不可用。")


def conflict():
    return ApiError(409, "MESSAGE_VERSION_CONFLICT", "请读取当前授权快照。")


class Store:
    def __init__(self, path, clock, step):
        self.clock = clock
        self.step = step
        self.cursor_secret = secrets.token_bytes(32)
        self.db = sqlite3.connect(path)
        self.db.row_factory = sqlite3.Row
        self.db.executescript("""
            PRAGMA foreign_keys=ON;
            CREATE TABLE IF NOT EXISTS conversations (
                id TEXT PRIMARY KEY, owner TEXT NOT NULL, client TEXT NOT NULL, title TEXT NOT NULL,
                updated REAL NOT NULL, UNIQUE(owner, client));
            CREATE TABLE IF NOT EXISTS turns (
                id TEXT PRIMARY KEY, cid TEXT REFERENCES conversations, client TEXT NOT NULL,
                request TEXT NOT NULL, user_message TEXT NOT NULL, latest TEXT NOT NULL, UNIQUE(cid,client));
            CREATE TABLE IF NOT EXISTS runs (
                id TEXT PRIMARY KEY, mid TEXT REFERENCES turns, interaction TEXT, request TEXT NOT NULL,
                params TEXT NOT NULL, started REAL NOT NULL, due REAL NOT NULL, ended REAL,
                snapshot TEXT, events TEXT, UNIQUE(mid,interaction));
            CREATE INDEX IF NOT EXISTS schedule ON runs(ended,due);
        """)

    def one(self, sql, args):
        return self.db.execute(sql, args).fetchone()

    def run(self, owner, rid):
        r = self.one("""SELECT r.* FROM runs r JOIN turns t ON r.mid=t.id
                        JOIN conversations c ON c.id=t.cid WHERE c.owner=? AND r.id=?""", (owner, rid))
        if r is None or r["snapshot"] is None:
            raise missing()
        return r

    def new_run(self, snap, params, interaction, body, now):
        rid, mid = snap["runId"], snap["message"]["id"]
        first = {"seq": 1, "messageId": mid, "op": "snapshot", "message": snap["uiMessage"]}
        self.db.execute("""INSERT INTO runs(id,mid,interaction,request,params,started,due,snapshot,events)
                           VALUES (?,?,?,?,?,?,?,?,?)""",
                        (rid, mid, interaction, dumps(body), dumps(params), now, now + self.step,
                         dumps(snap), dumps([first])))
        self.db.execute("UPDATE turns SET latest=? WHERE id=?", (rid, mid))
        return snap

    def submit(self, owner, body):
        now = self.clock()
        client = body["clientConversationId"]
        c = self.one("SELECT id FROM conversations WHERE owner=? AND client=?", (owner, client))
        if c:
            old = self.one("""SELECT r.* FROM turns t JOIN runs r ON r.mid=t.id
                              WHERE t.cid=? AND t.client=? AND r.interaction IS NULL""",
                           (c["id"], body["clientMessageId"]))
            if old:
                return self.retry(old, body)
        if body["fixtureScenarioId"] != SCENARIO["id"]:
            raise invalid()
        cid = c["id"] if c else uid()
        if not c:
            self.db.execute("INSERT INTO conversations VALUES (?,?,?,?,?)",
                            (cid, owner, client, body["message"], now))
        rid, turn = uid(), uid()
        mid = turn + "-1"
        user = {"id": turn + "-0", "role": "user", "content": body["message"], "createdAt": stamp(now)}
        # Keep the user/assistant ordering stable even for identical clock readings.
        self.db.execute("INSERT INTO turns VALUES (?,?,?,?,?,?)",
                        (mid, cid, body["clientMessageId"], dumps(body), dumps(user), rid))
        snap = {"clientConversationId": client, "conversationId": cid, "runId": rid,
                "message": {"id": mid, "role": "assistant", "content": "测试：零利率月供估算。",
                            "createdAt": stamp(now)},
                "selection": None, "preview": None, "uiMessage": {"version": "1.0", "id": mid,
                "role": "assistant", "components": []}, "lastSeq": 1, "messageVersion": 1,
                "status": "running", "source": SCENARIO["source"], "error": None}
        self.db.execute("UPDATE conversations SET updated=? WHERE id=?", (now, cid))
        return self.new_run(snap, DEFAULT_LOAN, None, body, now)

    @staticmethod
    def retry(row, body):
        if loads(row["request"]) != body:
            raise conflict()
        if row["snapshot"] is None:
            raise missing()
        return loads(row["snapshot"])

    def turn(self, owner, mid):
        t = self.one("""SELECT t.* FROM turns t JOIN conversations c ON c.id=t.cid
                        WHERE t.id=? AND c.owner=?""", (mid, owner))
        if t is None:
            raise missing()
        return t

    def interact(self, owner, mid, body):
        t = self.turn(owner, mid)
        key = body["clientInteractionId"]
        old = self.one("SELECT * FROM runs WHERE mid=? AND interaction=?", (mid, key))
        if old:
            return self.retry(old, body)
        snap = loads(self.run(owner, t["latest"])["snapshot"])
        if snap["status"] == "running" or body["expectedMessageVersion"] != snap["messageVersion"]:
            raise conflict()
        if body["operation"] != "recalculateMortgage" or not any(
            c["id"] == body["componentId"] and c["type"] == "mortgage_calculator"
            for c in snap["uiMessage"]["components"]
        ):
            raise invalid()
        snap.update(runId=uid(), status="running", lastSeq=1, error=None)
        return self.new_run(snap, body["parameters"], key, body, self.clock())

    def advance(self, row, now, terminal=None):
        snap, events = loads(row["snapshot"]), loads(row["events"])
        seq = snap["lastSeq"] + 1
        params = loads(row["params"])
        if now >= row["started"] + TIMING["runDeadlineSeconds"]:
            terminal = "failed"
        elif terminal is None and seq == 4:
            terminal = "completed"
        event = {"seq": seq, "messageId": row["mid"]}
        if terminal:
            event["op"] = "complete"
            snap.update(status=terminal, messageVersion=snap["messageVersion"] + 1)
            if terminal == "failed":
                snap["error"] = {"code": "DATA_UNAVAILABLE", "message": "测试运行超时。",
                                 "requestId": uid(), "retryable": True}
            if terminal != "completed":
                snap["message"]["content"] = "测试：运行已取消。" if terminal == "cancelled" else "测试：运行超时。"
            self.db.execute("UPDATE conversations SET updated=? WHERE id=?", (now, snap["conversationId"]))
        else:
            if seq == 2:
                c = {"id": "loan", "type": "mortgage_calculator", "state": "ready", "props": params}
            else:
                monthly = payment(params)
                c = {"id": "monthly", "type": "metric_card", "state": "ready",
                     "props": {"label": "测试月供（CAD）", "value": monthly, "format": "money"}}
                snap["message"]["content"] = f"测试：简化月供为 {monthly:.2f} CAD。"
            event.update(op="upsert", component=c)
            components = snap["uiMessage"]["components"]
            index = next((i for i, existing in enumerate(components) if existing["id"] == c["id"]), len(components))
            components[index:index + 1] = [c]
        snap["lastSeq"] = seq
        events.append(event)
        self.db.execute("UPDATE runs SET due=?, ended=?, snapshot=?, events=? WHERE id=?",
                        (now + self.step, now if terminal else None, dumps(snap), dumps(events), row["id"]))
        return snap

    def tick(self):
        now = self.clock()
        with self.db:
            due = self.db.execute("""SELECT * FROM runs WHERE ended IS NULL
                AND (due<=? OR started<=?)""", (now, now - TIMING["runDeadlineSeconds"])).fetchall()
            for row in due:
                self.advance(row, now)
            self.db.execute("UPDATE runs SET events=NULL WHERE events IS NOT NULL AND ended<=?",
                            (now - TIMING["eventRetentionSeconds"],))
            self.db.execute("UPDATE runs SET snapshot=NULL WHERE snapshot IS NOT NULL AND ended<=?",
                            (now - TIMING["snapshotRetentionSeconds"],))
        return bool(due)

    def cancel(self, owner, rid):
        row = self.run(owner, rid)
        return (loads(row["snapshot"]) if row["ended"] is not None
                else self.advance(row, self.clock(), "cancelled"))

    def events(self, owner, rid, after):
        row = self.run(owner, rid)
        if row["events"] is None:
            raise ApiError(410, "EVENT_HISTORY_EXPIRED", "请读取当前授权快照。")
        events = loads(row["events"])
        if after > len(events):
            raise conflict()
        return events[int(after):], row["ended"] is not None

    def history(self, owner, cid, ui):
        if not self.one("SELECT id FROM conversations WHERE id=? AND owner=?", (cid, owner)):
            raise missing()
        items = []
        for row in self.db.execute("""SELECT t.user_message,r.snapshot FROM turns t
                  JOIN runs r ON r.id=t.latest WHERE t.cid=? ORDER BY t.rowid""", (cid,)):
            items.append(loads(row["user_message"]))
            if row["snapshot"]:
                snap = loads(row["snapshot"])
                items.append(snap if ui else snap["message"])
        def order(item):
            message = item.get("message", item)
            return message["createdAt"], message["id"]
        return sorted(items, key=order)

    def conversations(self, owner):
        rows = self.db.execute("SELECT * FROM conversations WHERE owner=? ORDER BY updated DESC,id", (owner,))
        return [{"id": r["id"], "title": r["title"], "updatedAt": stamp(r["updated"])} for r in rows]

    def page(self, items, scope, limit, cursor):
        # An opaque continuation bound to the subject, query and visible data revision.
        fingerprint = hashlib.sha256(dumps(items).encode()).hexdigest()
        def token(offset):
            return hmac.digest(self.cursor_secret, dumps([scope, limit, fingerprint, offset]).encode(),
                               "sha256").hex()
        start = 0
        if cursor is not None:
            start = next((i for i in range(limit, len(items), limit) if token(i) == cursor), None)
            if start is None:
                raise cursor_expired()
        end = start + limit
        more = end < len(items)
        return {"items": items[start:end], "page": {"limit": limit, "total": len(items),
                "hasMore": more, "nextCursor": token(end) if more else None}}
