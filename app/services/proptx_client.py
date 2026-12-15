"""Minimal read-only AMP/PropTx OData client.

The Bearer token is taken from controlled settings and is never logged. The
client does not write, update, or delete anything on the provider.
"""
from __future__ import annotations

from typing import Any
from urllib.parse import quote, urlencode

import httpx

from app.core.config import get_settings


class ProptxError(RuntimeError):
    pass


class ProptxRateLimited(ProptxError):
    def __init__(self, retry_after: int) -> None:
        super().__init__(f"provider rate limited; retry after {retry_after}s")
        self.retry_after = retry_after


class ProptxForbidden(ProptxError):
    def __init__(self, code: str, message: str) -> None:
        super().__init__(f"provider HTTP 403: {code} {message}".strip())
        self.code = code
        self.message = message


class ProptxClient:
    def __init__(self, *, base_url: str | None = None, api_key: str | None = None) -> None:
        settings = get_settings()
        self.base_url = (base_url or settings.proptx_base_url).rstrip("/")
        self.api_key = api_key if api_key is not None else settings.proptx_api_key
        if not self.base_url.startswith("https://"):
            raise ProptxError("provider base URL must use https")
        if not self.api_key:
            raise ProptxError("provider token is not configured")

    def _headers(self) -> dict[str, str]:
        return {
            "Authorization": f"Bearer {self.api_key}",
            "Accept": "application/json",
        }

    def get_json(self, url: str, *, params: dict[str, str] | None = None) -> dict[str, Any]:
        # nextLink values must be followed verbatim, but only within the
        # controlled provider endpoint. Never let provider data redirect us to
        # an arbitrary external URL.
        if not url.startswith(f"{self.base_url}/"):
            raise ProptxError("refusing to request a URL outside the configured provider")
        try:
            response = httpx.get(
                url,
                params=params,
                headers=self._headers(),
                timeout=30.0,
                follow_redirects=False,
            )
        except httpx.HTTPError as exc:
            raise ProptxError(f"network error: {type(exc).__name__}") from None

        if response.status_code == 429:
            raw = response.headers.get("X-Rate-Limit-Retry-After-Seconds", "60")
            try:
                retry_after = max(1, int(raw))
            except ValueError:
                retry_after = 60
            raise ProptxRateLimited(retry_after)

        if response.status_code != 200:
            code = ""
            message = ""
            try:
                body = response.json()
                if isinstance(body, dict):
                    error = body.get("error", {})
                    code = str(error.get("code", ""))[:120]
                    message = str(error.get("message", ""))[:300]
            except ValueError:
                pass
            if response.status_code == 403:
                raise ProptxForbidden(code, message)
            raise ProptxError(f"provider HTTP {response.status_code}: {code} {message}".strip())

        try:
            payload = response.json()
        except ValueError:
            raise ProptxError("provider response was not JSON") from None
        if not isinstance(payload, dict):
            raise ProptxError("provider response was not a JSON object")
        return payload

    def collection(self, resource: str, params: dict[str, str]) -> dict[str, Any]:
        # quote_via=quote encodes spaces as %20 instead of '+'. AMP rejects '+'
        # inside $orderby (e.g. "ModificationTimestamp+desc").
        query = urlencode(params, quote_via=quote)
        return self.get_json(f"{self.base_url}/{resource}?{query}")

    def metadata(self) -> dict[str, Any]:
        return self.get_json(f"{self.base_url}/$metadata")
