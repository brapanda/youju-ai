from __future__ import annotations

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.errors import install_error_handlers
from app.api.router import api_router
from app.core.config import get_settings

settings = get_settings()

# The vendored GitHub contract, not FastAPI's auto schema, is authoritative.
# Public docs/OpenAPI stay disabled so clients cannot mistake generated schema
# details for a different contract version.
app = FastAPI(
    title="Youju AI Backend",
    version="0.1.0-contract-1.5.0-draft",
    openapi_url=None,
    docs_url=None,
    redoc_url=None,
)

install_error_handlers(app)

# Explicit frontend origins only. Empty by default; no wildcard with credentials.
_origins = [origin.strip() for origin in settings.cors_allow_origins.split(",") if origin.strip()]
if _origins:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=_origins,
        allow_credentials=True,
        allow_methods=["GET", "POST", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=["Authorization", "Content-Type", "Idempotency-Key"],
    )

app.include_router(api_router)
