"""Deterministic, sharded paths for the new image store.

The layout is deliberately independent of the legacy ``house/{MLS}/`` tree:

    <root>/<source>/<region>/<h1>/<h2>/<listing-bucket>/<order>_<hash>_<media>.<ext>

``h1`` and ``h2`` are 2-hex shards (65,536 buckets).  The listing bucket is a
stable 16-hex hash of the house/listing key, so a single bucket never contains
millions of files.  Human-readable MLS/listing keys and house IDs remain in
PostgreSQL; they are not used as unsafe directory names.
"""
from __future__ import annotations

import hashlib
import re
from pathlib import Path
from urllib.parse import urlsplit

_SEGMENT_RE = re.compile(r"[^a-z0-9._-]+")
_EXT_RE = re.compile(r"^[a-z0-9]{1,8}$")
IMAGE_EXTENSIONS = frozenset({
    "jpg",
    "jpeg",
    "png",
    "webp",
    "gif",
    "avif",
    "bmp",
    "tif",
    "tiff",
    "heic",
    "heif",
})
_MIME_EXTENSIONS = {
    "image/jpeg": "jpg",
    "image/jpg": "jpg",
    "image/png": "png",
    "image/webp": "webp",
    "image/gif": "gif",
    "image/avif": "avif",
    "image/bmp": "bmp",
    "image/tiff": "tiff",
    "image/heic": "heic",
    "image/heif": "heif",
    # AMP's MediaType lookup uses bare names such as ``jpeg``.
    "jpeg": "jpg",
    "jpg": "jpg",
    "png": "png",
    "webp": "webp",
    "gif": "gif",
    "avif": "avif",
    "bmp": "bmp",
    "tif": "tiff",
    "tiff": "tiff",
    "heic": "heic",
    "heif": "heif",
}


def _safe_segment(value: object, *, limit: int = 64) -> str:
    text = str(value or "").strip().lower()
    text = _SEGMENT_RE.sub("-", text).strip("-._")
    return (text[:limit] or "unknown").strip("-._") or "unknown"


def _safe_extension(value: str | None) -> str:
    candidate = str(value or "").strip().lower().lstrip(".")
    return candidate if _EXT_RE.fullmatch(candidate) else "bin"


def extension_from_url(url: str | None, media_type: str | None) -> str:
    """Use the URL suffix when safe, otherwise map the MIME type."""
    if url:
        suffix = Path(urlsplit(url).path).suffix.lstrip(".")
        if _EXT_RE.fullmatch(suffix.lower()):
            return suffix.lower()
    return _MIME_EXTENSIONS.get(str(media_type or "").lower(), "bin")


def is_image_media(url: str | None, media_type: str | None) -> bool:
    """Return True only for photo-like media.

    AMP Media can include documents and videos. Those must stay metadata-only
    and must not consume the image download budget.
    """
    kind = str(media_type or "").strip().lower()
    if kind in {"image", "photo"} or kind.startswith("image/"):
        return True
    if kind in IMAGE_EXTENSIONS:
        return True
    if kind and kind not in {"application/octet-stream", "binary/octet-stream", "unknown"}:
        # Explicit non-image provider type (pdf, docx, video/mp4, ...).
        return False
    return extension_from_url(url, None) in IMAGE_EXTENSIONS


def shard_key(*parts: object) -> str:
    canonical = "\x1f".join(str(part or "") for part in parts)
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()


def build_relative_path(
    *,
    source: str,
    region: str,
    bucket_key: object,
    sort_order: int,
    media_key: str,
    extension: str | None = None,
) -> Path:
    """Return a stable relative path below the configured storage root."""
    digest = shard_key(source, region, bucket_key)
    # The human-readable media segment is truncated, so two provider media
    # keys that share a prefix (for example ``...-nw`` and ``...-ne``) would
    # otherwise collide on the same file path and violate uq_image_asset.
    # Include a digest of the full media identity in the filename.
    media_digest = shard_key(source, region, bucket_key, sort_order, media_key)
    source_dir = _safe_segment(source)
    region_dir = _safe_segment(region)
    listing_bucket = digest[4:20]
    filename = (
        f"{max(0, int(sort_order)):04d}_"
        f"{digest[20:32]}_"
        f"{media_digest[:16]}_"
        f"{_safe_segment(media_key, limit=16)}."
        f"{_safe_extension(extension)}"
    )
    return (
        Path(source_dir, region_dir, digest[:2], digest[2:4], listing_bucket)
        / filename
    )


def build_absolute_path(root: Path | str, relative_path: Path) -> Path:
    return Path(root).expanduser().resolve() / relative_path
