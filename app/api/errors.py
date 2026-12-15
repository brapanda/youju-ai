"""Uniform error envelope required by contracts/openapi.yaml."""
from __future__ import annotations

import uuid
from typing import Any

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

from app.schemas.generated import Error, ErrorEnvelope, Violation


class ApiError(Exception):
    def __init__(
        self,
        status_code: int,
        code: str,
        message: str,
        *,
        retryable: bool = False,
        violations: list[dict[str, Any]] | None = None,
        pending_decisions: list[str] | None = None,
        headers: dict[str, str] | None = None,
    ) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.code = code
        self.message = message
        self.retryable = retryable
        self.violations = violations
        self.pending_decisions = pending_decisions
        self.headers = headers


def request_id(request: Request | None) -> str:
    if request is not None:
        value = getattr(request.state, "request_id", None)
        if value:
            return str(value)
    return f"request-{uuid.uuid4()}"


def envelope(
    request: Request | None,
    code: str,
    message: str,
    *,
    retryable: bool = False,
    violations: list[dict[str, Any]] | None = None,
    pending_decisions: list[str] | None = None,
) -> dict[str, Any]:
    model = ErrorEnvelope(
        error=Error(
            code=code,
            message=message,
            requestId=request_id(request),
            retryable=retryable,
            violations=[Violation.model_validate(v) for v in violations] if violations else None,
            pendingDecisions=pending_decisions,
        )
    )
    # These optional contract fields are arrays when present, never null.
    return model.model_dump(mode="json", exclude_none=True, warnings=False)


def data_unavailable(
    message: str = "数据源暂不可用，没有返回开发样例。"
) -> ApiError:
    return ApiError(503, "DATA_UNAVAILABLE", message, retryable=True)


def not_confirmed(pending_decision: str, message: str = "此能力尚待产品与后端确认。") -> ApiError:
    return ApiError(
        501,
        "NOT_CONFIRMED",
        message,
        retryable=False,
        pending_decisions=[pending_decision],
    )


def authentication_required() -> ApiError:
    return ApiError(401, "AUTHENTICATION_REQUIRED", "请登录后继续。")


def cursor_expired() -> ApiError:
    return ApiError(
        409,
        "CURSOR_EXPIRED",
        "请保持查询条件并重新读取第一页。",
    )


def install_error_handlers(app: FastAPI) -> None:
    @app.middleware("http")
    async def assign_request_id(request: Request, call_next):  # type: ignore[no-untyped-def]
        supplied = request.headers.get("x-request-id")
        request.state.request_id = supplied or f"request-{uuid.uuid4()}"
        return await call_next(request)

    @app.exception_handler(ApiError)
    async def api_error_handler(request: Request, exc: ApiError) -> JSONResponse:
        return JSONResponse(
            status_code=exc.status_code,
            content=envelope(
                request,
                exc.code,
                exc.message,
                retryable=exc.retryable,
                violations=exc.violations,
                pending_decisions=exc.pending_decisions,
            ),
            headers=exc.headers,
        )

    @app.exception_handler(RequestValidationError)
    async def validation_handler(request: Request, exc: RequestValidationError) -> JSONResponse:
        violations = [
            {
                "path": ".".join(str(part) for part in error.get("loc", ())),
                "message": error.get("msg", "请求参数不合法。"),
            }
            for error in exc.errors()
        ]
        return JSONResponse(
            status_code=422,
            content=envelope(
                request,
                "INVALID_FILTER",
                "请检查筛选条件。",
                violations=violations,
            ),
        )

    @app.exception_handler(StarletteHTTPException)
    async def http_handler(request: Request, exc: StarletteHTTPException) -> JSONResponse:
        codes = {
            400: "BAD_REQUEST",
            401: "AUTHENTICATION_REQUIRED",
            403: "FORBIDDEN",
            404: "NOT_FOUND",
            409: "CONFLICT",
            422: "INVALID_FILTER",
            429: "RATE_LIMITED",
            500: "INTERNAL_ERROR",
            503: "DATA_UNAVAILABLE",
        }
        messages = {
            400: "请求参数不合法。",
            401: "请登录后继续。",
            403: "当前账号无权执行此操作。",
            404: "资源不可用。",
            409: "请求与当前状态冲突。",
            422: "请检查筛选条件。",
            429: "请求频繁，请稍后重试。",
            500: "服务暂时出现问题。",
            503: "数据源暂不可用，没有返回开发样例。",
        }
        status = exc.status_code
        return JSONResponse(
            status_code=status,
            content=envelope(
                request,
                codes.get(status, "UNEXPECTED_ERROR"),
                str(exc.detail) if status not in messages else messages[status],
                retryable=status in {429, 500, 503},
            ),
            headers=exc.headers,
        )

    @app.exception_handler(Exception)
    async def unexpected_handler(request: Request, exc: Exception) -> JSONResponse:
        return JSONResponse(
            status_code=500,
            content=envelope(request, "INTERNAL_ERROR", "服务暂时出现问题。", retryable=True),
        )
