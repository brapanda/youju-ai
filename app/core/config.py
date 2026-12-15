from __future__ import annotations

import os
from functools import lru_cache
from pathlib import Path
from urllib.parse import urlsplit

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict

ENV_FILE = os.getenv("YOUJU_ENV_FILE", ".env")


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=ENV_FILE,
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    app_env: str = "local"
    api_host: str = "127.0.0.1"
    api_port: int = 5010
    test_fixtures_enabled: bool = False
    cors_allow_origins: str = ""

    database_url: str = Field(
        default="postgresql+psycopg://youju_ai:CHANGE_ME@127.0.0.1:5432/youju_ai"
    )

    openapi_path: Path = Path("contracts/openapi.yaml")
    openapi_commit: str = "04b9bb0752564e60cc0dbad7baf04abab0069505"
    openapi_sha256: str = (
        "e3995918dc7691ee694c70893d2b0dec0135cdeb144f97c5c5db64caf43216e6"
    )

    # Official endpoint from https://developer.ampre.ca/docs/endpoint.
    # Only the access token is secret; the endpoint is public documentation.
    proptx_base_url: str = "https://query.ampre.ca/odata/"
    proptx_api_key: str = ""
    ai_api_key: str = ""
    ai_base_url: str = ""
    ai_agent_model: str = ""

    # Empty means an ephemeral process-local signing key. Pagination cursors are
    # opaque and bound to the query/subject; a stable value can be configured
    # for multi-instance deployments.
    cursor_signing_secret: str = ""

    sync_interval_minutes: int = 15
    listing_map_threshold: int = 20
    school_map_threshold: int = 10
    image_download_concurrency: int = 4
    image_download_timeout_seconds: int = 60
    image_download_max_bytes: int = 30 * 1024 * 1024
    # New sharded store. Never point this at the legacy house/{MLS}/ tree.
    image_storage_root: Path = Path("storage/images")
    # Absolute URL prefix used for downloaded image files. Empty disables image
    # exposure entirely. Only set this on the isolated test service.
    image_public_base_url: str = ""
    # Test-only switch. Production must keep this false so pending/licence-
    # unknown provider photos never leave the service.
    image_expose_pending_license: bool = False
    # Allow reading already-synced DB rows even when no provider credential is
    # configured (isolated test service only).
    allow_db_listings: bool = False
    # Allow anonymous readers to see verbatim remarks in addition to verified subjects.
    amp_public_remarks_allowed: bool = False
    news_fetch_interval_minutes: int = 360
    news_translation_interval_minutes: int = 720

    guest_monthly_free_credit: int = 25
    user_monthly_free_credit: int = 160
    agent_search_sample_cost: int = 5
    ai_analysis_sample_cost: int = 20

    @property
    def is_production(self) -> bool:
        return self.app_env.lower() in {"prod", "production"}

    @property
    def database_name(self) -> str:
        path = urlsplit(self.database_url).path
        return path.rstrip("/").rsplit("/", 1)[-1]

    @property
    def is_test_database(self) -> bool:
        return (
            self.app_env.lower() == "test"
            and self.test_fixtures_enabled
            and self.database_name.endswith("_test")
            and not self.is_production
        )

    @property
    def test_fixtures_allowed(self) -> bool:
        """Read-only test fixtures never become a production fallback."""
        return self.is_test_database and not self.proptx_api_key


@lru_cache
def get_settings() -> Settings:
    return Settings()
