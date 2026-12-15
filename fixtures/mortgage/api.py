"""Isolated ASGI factory. Deliberately not mounted on app.main."""
import asyncio
import re
import time
from contextlib import asynccontextmanager, suppress
from decimal import Decimal, InvalidOperation
from typing import Annotated

from fastapi import FastAPI, Query, Request
from fastapi.exceptions import RequestValidationError
from starlette.responses import Response, StreamingResponse

from app.api.errors import ApiError, data_unavailable
from .protocol import REQUESTS, SCENARIO, SSE, TIMING, UI, dumps, invalid, loads
from .store import Store, uid

JSON = "application/json"
Limit = Annotated[int, Query(ge=1, le=100)]


def response(body, media=UI, status=200):
    return Response(dumps(body), status_code=status, media_type=media,
                    headers={"Cache-Control": "no-store", "Vary": "Accept, Authorization"})


def accepts(request):
    """Exact selections and wildcards with q=0 exclusions, most specific match first."""
    values = {}
    for entry in request.headers.get("accept", "*/*").lower().split(","):
        media, *params = [p.strip() for p in entry.split(";")]
        q = next((p[2:] for p in params if p.startswith("q=")), "1")
        values[media] = float(q) if re.fullmatch(r"(?:0(?:\.[0-9]{0,3})?|1(?:\.0{0,3})?)", q) else 0
    return values


def quality(choices, media):
    return choices.get(media, choices.get(media.split("/")[0] + "/*", choices.get("*/*", 0)))


def require_media(request, media, explicit=False):
    choices = accepts(request)
    if not (choices.get(media, 0) if explicit else quality(choices, media)):
        raise ApiError(406, "NOT_ACCEPTABLE", "不支持所请求的响应格式。")


def subject(request, optional=False):
    header = request.headers.get("authorization")
    if header is None and optional:
        return None
    scheme, _, token = (header or "").partition(" ")
    grants = request.app.state.subjects
    if scheme.lower() != "bearer" or not token or token not in grants:
        raise ApiError(401, "AUTHENTICATION_REQUIRED", "需要有效的隔离测试凭据。",
                       headers={"WWW-Authenticate": "Bearer"})
    if grants[token] is None and not optional:
        raise ApiError(403, "FORBIDDEN", "当前主体未获测试准入。")
    return grants[token]


async def input_body(request, name):
    try:
        body = loads(await request.body())
        if REQUESTS[name].is_valid(body):
            return body
    except (ValueError, InvalidOperation, RecursionError):
        pass
    raise invalid()


def cursor(request, rid):
    query = request.query_params.get("afterSeq")
    wire = request.headers.get("last-event-id")
    values = []
    if query is not None:
        values.append(query)
    if wire is not None:
        run, _, seq = wire.rpartition(":")
        values.append(seq if run == rid else "")
    if any(not re.fullmatch(r"[0-9]+", v) for v in values) or len({Decimal(v) for v in values}) > 1:
        raise ApiError(400, "INVALID_CURSOR", "游标必须属于当前运行且水位一致。")
    return Decimal(values[0]) if values else 0


def create_app(subjects, *, database=":memory:", clock=time.time, step_seconds=0.1):
    """subjects maps opaque synthetic bearer tokens to owners (None = valid but not admitted)."""
    if not subjects or any(not token or owner == "" for token, owner in subjects.items()):
        raise ValueError("Configure explicit fixture subjects")
    if step_seconds <= 0:
        raise ValueError("step_seconds must be positive")

    @asynccontextmanager
    async def lifespan(app):
        store = app.state.store = Store(database, clock, step_seconds)
        app.state.changed = asyncio.Event()

        async def worker():
            while True:
                refresh()
                await asyncio.sleep(min(step_seconds, 0.25))

        task = asyncio.create_task(worker())
        try:
            yield
        finally:
            task.cancel()
            with suppress(asyncio.CancelledError):
                await task
            store.db.close()

    app = FastAPI(title="Local mortgage fixture", lifespan=lifespan, docs_url=None,
                  openapi_url=None, redoc_url=None)
    app.state.subjects = dict(subjects)

    def notify():
        app.state.changed.set()
        app.state.changed = asyncio.Event()

    def refresh():
        store = app.state.store
        if store.tick():
            notify()
        return store

    @app.exception_handler(ApiError)
    async def problem(request, exc):
        res = response({"error": {"code": exc.code, "message": exc.message, "requestId": uid(),
                                  "retryable": exc.retryable}}, JSON, exc.status_code)
        if exc.headers:
            res.headers.update(exc.headers)
        return res

    @app.exception_handler(RequestValidationError)
    async def validation(request, exc):
        return await problem(request, invalid())

    @app.get("/v1/agent/fixture-scenarios")
    async def scenarios(request: Request):
        subject(request)
        require_media(request, UI)
        return response({"items": [SCENARIO]})

    @app.post("/v1/agent/messages")
    async def submit(request: Request):
        media = request.headers.get("content-type", "").partition(";")[0].strip().lower()
        if media == JSON:
            subject(request, optional=True)
            require_media(request, JSON)
            await input_body(request, "AgentMessageRequest")
            raise data_unavailable("本地 fixture 不处理旧版模型请求。")
        if media != UI:
            raise ApiError(415, "UNSUPPORTED_MEDIA_TYPE", "需要组件请求媒体类型。")
        require_media(request, UI, explicit=True)
        subject(request)
        body = await input_body(request, "UiAgentRequest")
        owner = subject(request)
        store = refresh()
        with store.db:
            snap = store.submit(owner, body)
        return response(snap)

    @app.get("/v1/agent/runs/{rid}")
    async def snapshot(rid: str, request: Request):
        owner = subject(request)
        require_media(request, UI)
        return response(loads(refresh().run(owner, rid)["snapshot"]))

    @app.post("/v1/agent/runs/{rid}/cancel")
    async def cancel(rid: str, request: Request):
        owner = subject(request)
        require_media(request, UI)
        store = refresh()
        with store.db:
            snap = store.cancel(owner, rid)
        notify()
        return response(snap)

    @app.get("/v1/agent/runs/{rid}/events")
    async def events(rid: str, request: Request):
        owner = subject(request)
        require_media(request, SSE)
        store = refresh()
        store.run(owner, rid)  # Check visibility before parsing a possibly foreign cursor.
        start = cursor(request, rid)
        store.events(owner, rid, start)  # All HTTP errors must precede SSE headers.

        async def stream():
            after = start
            loop = asyncio.get_running_loop()
            heartbeat = loop.time() + TIMING["heartbeatIntervalSeconds"]
            while True:
                changed = app.state.changed
                try:
                    if subject(request) != owner:
                        return
                    frames, done = refresh().events(owner, rid, after)
                    for frame in frames:
                        if subject(request) != owner:
                            return
                        after = frame["seq"]
                        yield f"id: {rid}:{after}\ndata: {dumps(frame)}\n\n"
                except ApiError:
                    return  # After headers: close; client must reauthorize and read snapshot.
                if done:
                    return
                if loop.time() >= heartbeat:
                    yield ": heartbeat\n\n"
                    heartbeat = loop.time() + TIMING["heartbeatIntervalSeconds"]
                try:
                    await asyncio.wait_for(changed.wait(), max(0, heartbeat - loop.time()))
                except asyncio.TimeoutError:
                    pass
        return StreamingResponse(stream(), media_type=SSE, headers={"Cache-Control": "no-store",
                                 "X-Accel-Buffering": "no", "Vary": "Accept, Authorization"})

    @app.post("/v1/agent/messages/{mid}/interactions")
    async def interact(mid: str, request: Request):
        owner = subject(request)
        require_media(request, UI)
        if request.headers.get("content-type", "").partition(";")[0].strip().lower() != UI:
            raise ApiError(415, "UNSUPPORTED_MEDIA_TYPE", "需要组件请求媒体类型。")
        refresh().turn(owner, mid)
        body = await input_body(request, "UiInteraction")
        owner = subject(request)
        store = refresh()
        with store.db:
            snap = store.interact(owner, mid, body)
        return response(snap)

    @app.get("/v1/me/conversations")
    async def conversations(request: Request, limit: Limit = 20, cursor: str | None = None):
        owner = subject(request)
        require_media(request, JSON)
        store = refresh()
        return response(store.page(store.conversations(owner), [owner, "list"], limit, cursor), JSON)

    @app.get("/v1/me/conversations/{cid}/messages")
    async def history(cid: str, request: Request, limit: Limit = 20, cursor: str | None = None):
        owner = subject(request)
        choices = accepts(request)
        ui = UI in choices and choices[UI] > 0 and choices[UI] >= quality(choices, JSON)
        media = UI if ui else JSON
        require_media(request, media)
        store = refresh()
        return response(store.page(store.history(owner, cid, ui), [owner, cid, media], limit, cursor), media)

    return app
