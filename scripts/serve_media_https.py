"""Minimal HTTPS static server for test-only downloaded listing photos.

This is intentionally separate from the FastAPI app:

* the API keeps serving the contract on plain HTTP port 5011 for local tests;
* ``Photo.url`` can point at a real ``https://`` URL on port 5443, matching the
  contract's ``^https://`` pattern;
* only ``/media/<relative path>`` below the configured image root is served.

It is not a production web server and must never be exposed publicly.
"""
from __future__ import annotations

import argparse
import http.client
import json
import mimetypes
import os
import shutil
import ssl
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import unquote, urlsplit
from uuid import UUID

MEDIA_PREFIX = "/media/"
DEV_ORIGINS = {"http://127.0.0.1:3000", "http://localhost:3000"}


class MediaHandler(BaseHTTPRequestHandler):
    server_version = "YoujuTestMedia/1.0"
    protocol_version = "HTTP/1.1"
    root: Path
    api_port: int

    def _listed_photo(self, listing_id: UUID, path: str) -> bool:
        """Use the test API's current anonymous view; never forward credentials."""
        api = http.client.HTTPConnection("127.0.0.1", self.api_port, timeout=5)
        try:
            api.request("GET", f"/v1/listings/{listing_id}")
            response = api.getresponse()
            if response.status == 404:
                return False
            if response.status != 200:
                raise OSError("test API unavailable")
            listing = json.load(response)
            return listing.get("access") == "public" and any(
                urlsplit(photo["url"]).path == path for photo in listing["photos"]
            )
        finally:
            api.close()

    def do_GET(self) -> None:  # noqa: N802 - BaseHTTPRequestHandler API
        self._serve(head_only=False)

    def do_HEAD(self) -> None:  # noqa: N802 - BaseHTTPRequestHandler API
        self._serve(head_only=True)

    def do_POST(self) -> None:  # noqa: N802 - BaseHTTPRequestHandler API
        self._plain(405, "method not allowed\n")

    def end_headers(self) -> None:
        self.send_header("Vary", "Origin")
        origin = self.headers.get("Origin")
        if origin in DEV_ORIGINS:
            self.send_header("Access-Control-Allow-Origin", origin)
        super().end_headers()

    def do_OPTIONS(self) -> None:  # noqa: N802
        if not self.path.startswith(MEDIA_PREFIX):
            self._plain(404, "not found\n")
            return
        if (self.headers.get("Origin") not in DEV_ORIGINS
                or self.headers.get("Access-Control-Request-Method") not in {"GET", "HEAD"}):
            self._plain(403, "preflight not allowed\n")
            return
        self.send_response(204)
        self.send_header("Access-Control-Allow-Methods", "GET, HEAD")
        self.send_header("Vary", "Access-Control-Request-Method")
        self.end_headers()

    def _serve(self, *, head_only: bool) -> None:
        parsed = urlsplit(self.path)
        if parsed.path == "/healthz":
            self._plain(200, "ok\n")
            return
        if not parsed.path.startswith(MEDIA_PREFIX):
            self._plain(404, "not found\n")
            return
        key, _, suffix = parsed.path[len(MEDIA_PREFIX) :].partition("/")
        try:
            listing_id = UUID(key)
        except ValueError:
            self._plain(404, "not found\n")
            return
        try:
            listed = self._listed_photo(listing_id, parsed.path)
        except (OSError, http.client.HTTPException, ValueError, KeyError):
            self._plain(503, "test API unavailable\n")
            return
        if not listed:
            self._plain(404, "not found\n")
            return
        relative = unquote(suffix)
        target = (self.root / relative).resolve()
        if not target.is_relative_to(self.root) or not target.is_file():
            self._plain(404, "not found\n")
            return
        try:
            handle = target.open("rb")
        except OSError:
            self._plain(404, "not found\n")
            return
        with handle:
            content_type = mimetypes.guess_type(str(target))[0] or "application/octet-stream"
            self.send_response(200)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(os.fstat(handle.fileno()).st_size))
            self.send_header("Cache-Control", "private, no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            if not head_only:
                try:
                    shutil.copyfileobj(handle, self.wfile)
                except (BrokenPipeError, ConnectionResetError):
                    pass

    def _plain(self, status: int, text: str) -> None:
        body = text.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def log_message(self, fmt: str, *args: object) -> None:
        # Paths are sharded and contain no provider tokens.
        sys.stderr.write(
            "%s - %s\n" % (self.address_string(), fmt % args)
        )


class MediaServer(ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", required=True)
    parser.add_argument("--host", default="0.0.0.0")
    parser.add_argument("--port", type=int, default=5443)
    parser.add_argument("--api-port", type=int, default=5011)
    parser.add_argument("--cert", required=True)
    parser.add_argument("--key", required=True)
    args = parser.parse_args()

    root = Path(args.root).expanduser().resolve()
    if not root.is_dir():
        print(f"image root is not a directory: {root}", file=sys.stderr)
        return 2
    cert = Path(args.cert).expanduser().resolve()
    key = Path(args.key).expanduser().resolve()
    if not cert.is_file() or not key.is_file():
        print("TLS certificate or key is missing", file=sys.stderr)
        return 2

    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(certfile=str(cert), keyfile=str(key))

    handler = type("BoundMediaHandler", (MediaHandler,), {"root": root, "api_port": args.api_port})
    httpd = MediaServer((args.host, args.port), handler)
    httpd.socket = context.wrap_socket(httpd.socket, server_side=True)
    print(
        f"test_media_https=https://{args.host}:{args.port}/media/ root={root} cert={cert}",
        flush=True,
    )
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
