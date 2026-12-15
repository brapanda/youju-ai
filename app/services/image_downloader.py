"""Controlled image downloader for already-indexed AMP media assets.

Downloads are opt-in: a metadata sync only creates ``image_assets`` rows. This
module is called by an explicit sample/backfill job, never automatically by the
read API. Files land in the sharded new store; the legacy ``house/{MLS}/`` tree
is never read, moved, or written.

The downloader never logs source URLs, tokens, or listing payloads.
"""
from __future__ import annotations

import hashlib
import os
import re
import shutil
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Callable

import httpx
from sqlalchemy import func, select, update
from sqlalchemy.orm import Session

from app.core.db import SessionLocal
from app.models.domain import ImageAsset, Listing
from app.services.image_paths import IMAGE_EXTENSIONS

USER_AGENT = "youju-ai-image-archive/1.0"
CHUNK_SIZE = 64 * 1024
_URL_RE = re.compile(r"https?://\S+")


@dataclass
class DownloadResult:
    asset_id: Any
    status: str
    bytes_written: int = 0
    error: str | None = None


def _error_text(exc: BaseException) -> str:
    # Provider image URLs can carry signed path components; never persist or
    # print them in an error message.
    message = _URL_RE.sub("<redacted-url>", str(exc))
    return f"{type(exc).__name__}: {message[:300]}"


def _safe_parent(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)


def _free_bytes(path: Path) -> int:
    probe = path
    while not probe.exists() and probe != probe.parent:
        probe = probe.parent
    try:
        return shutil.disk_usage(probe).free
    except OSError:
        return 0


def _stream_to_file(
    url: str,
    target: Path,
    *,
    timeout: float,
    max_bytes: int,
) -> DownloadResult:
    """Stream a provider image to ``target`` atomically.

    Returns status ``missing`` for permanent 404/410 responses, ``failed`` for
    transient errors, and ``downloaded`` on success.
    """
    if not url.startswith("https://"):
        return DownloadResult(None, "failed", error="refusing non-https media URL")

    _safe_parent(target)
    temp = target.with_name(target.name + ".part")
    digest = hashlib.sha256()
    written = 0
    try:
        with httpx.Client(
            follow_redirects=True,
            timeout=httpx.Timeout(timeout),
            headers={"User-Agent": USER_AGENT, "Accept": "image/*"},
        ) as client:
            with client.stream("GET", url) as response:
                if not str(response.url).startswith("https://"):
                    return DownloadResult(
                        None, "failed", error="provider redirected to a non-https URL"
                    )
                if response.status_code in (404, 410):
                    return DownloadResult(None, "missing", error=f"HTTP {response.status_code}")
                response.raise_for_status()
                content_type = (response.headers.get("content-type") or "").lower()
                if content_type.startswith("text/html"):
                    return DownloadResult(None, "failed", error="provider returned HTML")
                length = response.headers.get("content-length")
                if length and length.isdigit() and int(length) > max_bytes:
                    return DownloadResult(None, "failed", error="image exceeds size cap")
                with temp.open("wb") as handle:
                    for chunk in response.iter_bytes(CHUNK_SIZE):
                        if not chunk:
                            continue
                        written += len(chunk)
                        if written > max_bytes:
                            raise ValueError("image exceeds size cap")
                        digest.update(chunk)
                        handle.write(chunk)
        if written == 0:
            return DownloadResult(None, "failed", error="empty provider response")
        os.replace(temp, target)
        return DownloadResult(None, "downloaded", bytes_written=written)
    except Exception as exc:  # noqa: BLE001 - the caller records the failure
        return DownloadResult(None, "failed", error=_error_text(exc))
    finally:
        try:
            if temp.exists():
                temp.unlink()
        except OSError:
            pass


def _download_asset_id(
    asset_id: Any,
    *,
    timeout: float,
    max_bytes: int,
) -> DownloadResult:
    with SessionLocal() as session:
        asset = session.get(ImageAsset, asset_id)
        if asset is None:
            return DownloadResult(asset_id, "failed", error="asset disappeared")
        if asset.status == "downloaded" and asset.file_path and Path(asset.file_path).is_file():
            return DownloadResult(asset_id, "skipped")
        url = asset.source_url
        target = Path(asset.file_path)
        path_root = Path(asset.storage_root or "").resolve()
    if not url:
        result = DownloadResult(asset_id, "failed", error="missing source URL")
    elif not target.resolve().is_relative_to(path_root):
        result = DownloadResult(asset_id, "failed", error="path escaped storage root")
    else:
        result = _stream_to_file(
            url, target, timeout=timeout, max_bytes=max_bytes
        )
        result.asset_id = asset_id

    with SessionLocal() as session:
        asset = session.get(ImageAsset, asset_id)
        if asset is None:
            return result
        if result.status in ("downloaded", "skipped"):
            if result.status == "downloaded":
                asset.status = "downloaded"
                asset.file_size = result.bytes_written
                asset.checksum_sha256 = _sha256_file(target)
                asset.fetched_at = datetime.now(timezone.utc)
                asset.last_error = None
            else:
                asset.status = "downloaded"
        elif result.status == "missing":
            asset.status = "missing"
            asset.last_error = result.error
        else:
            asset.status = "failed"
            asset.last_error = result.error
        session.commit()
    return result


def _sha256_file(path: Path) -> str | None:
    digest = hashlib.sha256()
    try:
        with path.open("rb") as handle:
            for chunk in iter(lambda: handle.read(CHUNK_SIZE), b""):
                digest.update(chunk)
    except OSError:
        return None
    return digest.hexdigest()


def reset_stale_downloads(session: Session, *, source: str, older_than_minutes: int = 60) -> int:
    cutoff = datetime.now(timezone.utc) - timedelta(minutes=older_than_minutes)
    result = session.execute(
        update(ImageAsset)
        .where(
            ImageAsset.source == source,
            ImageAsset.status == "downloading",
            ImageAsset.updated_at < cutoff,
        )
        .values(status="failed", last_error="stale download reset")
    )
    session.commit()
    return int(result.rowcount or 0)


def _candidate_ids(
    session: Session,
    *,
    source: str,
    cities: list[str],
    max_images_per_listing: int,
    limit: int,
) -> list[Any]:
    city_values = [city.strip().lower() for city in cities if city.strip()]
    stmt = (
        select(ImageAsset.id)
        .join(Listing, ImageAsset.listing_id == Listing.id)
        .where(
            ImageAsset.source == source,
            ImageAsset.origin == "amp",
            ImageAsset.status.in_(("pending-license", "failed")),
            ImageAsset.source_url.is_not(None),
            ImageAsset.relative_path.is_not(None),
            ImageAsset.extension.in_(IMAGE_EXTENSIONS),
            ImageAsset.sort_order < max_images_per_listing,
        )
        .order_by(ImageAsset.sort_order.asc(), ImageAsset.created_at.asc())
        .limit(limit)
    )
    if city_values:
        stmt = stmt.where(func.lower(Listing.city).in_(city_values))
    return list(session.scalars(stmt).all())


def _claim(session: Session, ids: list[Any]) -> None:
    if not ids:
        return
    session.execute(
        update(ImageAsset)
        .where(ImageAsset.id.in_(ids))
        .values(status="downloading", updated_at=func.now())
    )
    session.commit()


def download_pending_images(
    session: Session,
    *,
    source: str,
    cities: list[str],
    max_images_per_listing: int = 10,
    max_images: int = 20000,
    max_total_bytes: int = 30 * 1024**3,
    per_image_max_bytes: int = 30 * 1024**2,
    concurrency: int = 4,
    timeout: float = 60.0,
    reserve_free_bytes: int = 5 * 1024**3,
    progress: Callable[[dict[str, Any]], None] | None = None,
) -> dict[str, Any]:
    """Download selected assets until the image/byte/disk budget is reached.

    The caller owns ``session`` for reads; each worker uses its own session so a
    slow network request never holds the main transaction open.
    """
    reset = reset_stale_downloads(session, source=source)
    # The storage root is always the same for a sample run; read it from an
    # asset row to avoid guessing from the current process cwd.
    root_row = session.scalar(
        select(ImageAsset.storage_root)
        .where(ImageAsset.source == source, ImageAsset.storage_root.is_not(None))
        .limit(1)
    )
    root = Path(root_row).resolve() if root_row else None

    already = int(
        session.scalar(
            select(func.coalesce(func.sum(ImageAsset.file_size), 0)).where(
                ImageAsset.source == source,
                ImageAsset.status == "downloaded",
            )
        )
        or 0
    )
    stats: dict[str, Any] = {
        "reset_stale": reset,
        "candidates": 0,
        "downloaded": 0,
        "skipped": 0,
        "missing": 0,
        "failed": 0,
        "bytes_written": 0,
        "bytes_before": already,
        "stopped_reason": None,
    }
    if max_images <= 0:
        stats["stopped_reason"] = "image limit is zero"
        return stats
    if root is not None:
        if _free_bytes(root) - reserve_free_bytes <= 0:
            stats["stopped_reason"] = "insufficient free disk space"
            return stats

    remaining = max_images
    while remaining > 0:
        if already + stats["bytes_written"] >= max_total_bytes:
            stats["stopped_reason"] = "byte budget reached"
            break
        if root is not None:
            if _free_bytes(root) - reserve_free_bytes <= 0:
                stats["stopped_reason"] = "insufficient free disk space"
                break
        ids = _candidate_ids(
            session,
            source=source,
            cities=cities,
            max_images_per_listing=max_images_per_listing,
            limit=min(remaining, 200),
        )
        if not ids:
            stats["stopped_reason"] = "no more candidates"
            break
        stats["candidates"] += len(ids)
        _claim(session, ids)
        if progress is not None:
            progress({"phase": "download_batch", "batch": len(ids), "stats": stats})

        with ThreadPoolExecutor(max_workers=max(1, concurrency)) as pool:
            results = list(
                pool.map(
                    lambda asset_id: _download_asset_id(
                        asset_id,
                        timeout=timeout,
                        max_bytes=per_image_max_bytes,
                    ),
                    ids,
                )
            )

        for result in results:
            stats[result.status] += 1
            stats["bytes_written"] += result.bytes_written
        remaining -= len(ids)
        if progress is not None:
            progress({"phase": "download_batch_done", "stats": stats})

    if stats["stopped_reason"] is None:
        stats["stopped_reason"] = "image limit reached"
    return stats


def download_asset(asset_id: Any, *, timeout: float = 60.0, max_bytes: int = 30 * 1024**2) -> bool:
    """Download one asset for the worker queue. Returns True when usable."""
    result = _download_asset_id(asset_id, timeout=timeout, max_bytes=max_bytes)
    if result.status in ("downloaded", "skipped"):
        return True
    raise RuntimeError(result.error or f"image download {result.status}")
