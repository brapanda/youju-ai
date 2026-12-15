"""Bounded Markham/Toronto sample export into the isolated test database.

This is an explicit, opt-in data-build job, not an API operation and not a
production sync. It combines:

* the root-owned production token (read-only provider calls), and
* the root-owned isolated test database env (all writes and image files).

The token is never written to the test env, the database, the status file, or
stdout. Only counters and provider error codes are printed.

Run through the one-click wrapper:
    ./download_sample_batch.sh
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
DEFAULT_TARGET_ENV = "/etc/youju-ai/youju-test.env"
DEFAULT_TOKEN_ENV = "/etc/youju-ai/youju.env"
DEFAULT_STATUS_PATH = Path("/tmp/opencode/youju-sample-status.json")
HANDOFF_STATUS_PATH = Path("/tmp/opencode/codex-handoff/sample-batch-status.json")
SOURCE_CODE = "proptx-on"
REGION_CODE = "ON"
SCOPE_PREFIX = "sample:gta:v1"


def _parse_env(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("export "):
            line = line[7:].strip()
        if "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"').strip("'")
    return values


def _database_name(url: str) -> str:
    return urlsplit(url).path.rstrip("/").rsplit("/", 1)[-1]


def _configure_environment(target_env: Path, token_env: Path, public_base_url: str) -> None:
    if os.geteuid() != 0:
        raise SystemExit(
            "run this through ./deploy/run_sample_sync.sh so the root-owned env "
            "files can be read"
        )
    target = _parse_env(target_env)
    token = _parse_env(token_env)
    target_db = target.get("DATABASE_URL", "")
    token_db = token.get("DATABASE_URL", "")
    if not target_db:
        raise SystemExit(f"DATABASE_URL is missing from {target_env}")
    if not target_db.endswith("_test") or _database_name(target_db) == _database_name(token_db):
        raise SystemExit("refusing to write sample data outside an isolated *_test database")
    if not token.get("PROPTX_API_KEY"):
        raise SystemExit(f"PROPTX_API_KEY is missing from {token_env}")

    for key, value in target.items():
        os.environ[key] = value
    os.environ.pop("PROPTX_API_KEY", None)
    os.environ.update(
        {
            "DATABASE_URL": target_db,
            "APP_ENV": "test",
            "TEST_FIXTURES_ENABLED": "false",
            "ALLOW_DB_LISTINGS": "true",
            "PROPTX_API_KEY": token["PROPTX_API_KEY"],
            "PROPTX_BASE_URL": token.get(
                "PROPTX_BASE_URL", "https://query.ampre.ca/odata/"
            ),
            "IMAGE_EXPOSE_PENDING_LICENSE": "true",
            "IMAGE_PUBLIC_BASE_URL": public_base_url,
            "YOUJU_ENV_FILE": "/dev/null",
        }
    )


def _odata_text(value: str) -> str:
    return str(value).replace("'", "''")


def _probe_filter(client: Any, cities: list[str]) -> tuple[list[str], list[str]]:
    """Return the city filters the provider accepts, if any.

    A combined ``or`` filter is preferred. If the provider only accepts one
    equality per request, every working city is returned so each city gets its
    own cursor instead of silently dropping one.
    """
    from app.services.proptx_client import ProptxError

    select = "ListingKey,City,StandardStatus,ModificationTimestamp"
    orderby = "ModificationTimestamp desc,ListingKey desc"
    combined = " or ".join(f"City eq '{_odata_text(city)}'" for city in cities)

    def _works(expression: str) -> bool:
        try:
            client.collection(
                "Property",
                {
                    "$select": select,
                    "$orderby": orderby,
                    "$top": "1",
                    "$filter": expression,
                },
            )
        except ProptxError as exc:
            errors.append(f"{expression}: {type(exc).__name__}: {str(exc)[:120]}")
            return False
        return True

    errors: list[str] = []
    for expression in (f"({combined})", combined):
        if _works(expression):
            return [expression], errors
    working = [
        f"City eq '{_odata_text(city)}'"
        for city in cities
        if _works(f"City eq '{_odata_text(city)}'")
    ]
    return working, errors


def _control_rows(session: Any) -> None:
    """Enable the controlled provider gate inside the isolated test DB only."""
    from app.core.config import get_settings
    from app.models.domain import ModuleConfig, ProviderAllowlist
    from app.repositories import proptx_repository as repo

    settings = get_settings()
    allow = session.get(ProviderAllowlist, "proptx")
    if allow is None:
        allow = ProviderAllowlist(
            provider_code="proptx",
            base_url=settings.proptx_base_url.rstrip("/"),
            capabilities={"read_only": True},
            active=True,
        )
        session.add(allow)
    else:
        allow.base_url = settings.proptx_base_url.rstrip("/")
        allow.active = True
    key = f"proptx.source_active.{SOURCE_CODE}"
    config = session.get(ModuleConfig, key)
    if config is None:
        config = ModuleConfig(key=key, enabled=True, config={"value": True})
        session.add(config)
    else:
        config.enabled = True
        config.config = {**(config.config or {}), "value": True}
    session.commit()


def _sync_properties(
    session: Any,
    client: Any,
    *,
    cities: list[str],
    limit: int,
    max_batches: int,
    batch_size: int,
    filters: list[str],
) -> dict[str, Any]:
    from app.services.proptx_adapter import sync_resource

    total_matched = 0
    total_written = 0
    total_scanned = 0
    runs = 0
    last: dict[str, Any] = {}
    # If the provider accepted no city filter, scan newest first and keep only
    # the requested cities client-side. Otherwise run one cursor per accepted
    # filter and split the target roughly evenly, with a second pass to use any
    # leftover budget when one city is much smaller.
    scopes: list[tuple[str | None, str]] = (
        [(expression, f"{SCOPE_PREFIX}:property:{index}") for index, expression in enumerate(filters)]
        if filters
        else [(None, f"{SCOPE_PREFIX}:property:all")]
    )
    exhausted: set[str] = set()
    for pass_number in range(2):
        if total_written >= limit:
            break
        per_scope = max(1, limit // len(scopes))
        for expression, scope_key in scopes:
            if scope_key in exhausted:
                continue
            remaining = limit - total_written
            if remaining <= 0:
                break
            target = min(remaining, per_scope) if len(scopes) > 1 else remaining
            last = sync_resource(
                session,
                client,
                "Property",
                batch_size=batch_size,
                max_batches=max_batches,
                source_code=SOURCE_CODE,
                region_code=REGION_CODE,
                backfill=True,
                filter_expression=expression,
                scope_key=scope_key,
                city_allowlist=None if expression else cities,
                limit=target,
            )
            runs += 1
            total_matched += int(last.get("matched", 0))
            total_written += int(last.get("written", 0))
            total_scanned += int(last.get("scanned", 0))
            print(
                f"property_run={runs} pass={pass_number + 1} "
                f"scope={scope_key} batches={last.get('batches')} "
                f"scanned={last.get('scanned')} matched={last.get('matched')} "
                f"written={last.get('written')} "
                f"skipped_unmapped={last.get('skipped_unmapped')} "
                f"total_written={total_written}",
                flush=True,
            )
            if last.get("skipped"):
                return {
                    "runs": runs,
                    "matched": total_matched,
                    "written": total_written,
                    "scanned": total_scanned,
                    "last": last,
                }
            if int(last.get("batches", 0)) < max_batches:
                exhausted.add(scope_key)
    return {
        "runs": runs,
        "matched": total_matched,
        "written": total_written,
        "scanned": total_scanned,
        "last": last,
    }


def _count_sample_listings(session: Any, cities: list[str]) -> int:
    from sqlalchemy import func, select

    from app.models.domain import Listing, Source

    return int(
        session.scalar(
            select(func.count())
            .select_from(Listing)
            .join(Source, Listing.source_id == Source.id)
            .where(
                Source.code == SOURCE_CODE,
                Listing.access_locked.is_(False),
                func.lower(Listing.city).in_([city.lower() for city in cities]),
            )
        )
        or 0
    )


def _sample_listing_keys(session: Any, cities: list[str], limit: int) -> list[str]:
    from sqlalchemy import func, select

    from app.models.domain import Listing, Source

    rows = session.scalars(
        select(Listing.external_listing_id)
        .join(Source, Listing.source_id == Source.id)
        .where(
            Source.code == SOURCE_CODE,
            Listing.access_locked.is_(False),
            func.lower(Listing.city).in_([city.lower() for city in cities]),
        )
        .order_by(Listing.updated_at.desc())
        .limit(limit)
    ).all()
    return [str(row) for row in rows if row]


def _chunks(values: list[str], size: int) -> list[list[str]]:
    return [values[index : index + size] for index in range(0, len(values), size)]


def _sync_media(
    session: Any,
    client: Any,
    *,
    keys: list[str],
    chunk_size: int,
    max_batches: int,
    batch_size: int,
) -> dict[str, Any]:
    from app.services.proptx_adapter import sync_resource
    from app.services.proptx_client import ProptxError

    stats = {"chunks": 0, "written": 0, "failed_chunks": 0, "denied": False}
    for index, chunk in enumerate(_chunks(keys, chunk_size), start=1):
        expression = " or ".join(
            f"ResourceRecordKey eq '{_odata_text(key)}'" for key in chunk
        )
        scope = (
            f"{SCOPE_PREFIX}:media:"
            + hashlib.sha256(expression.encode("utf-8")).hexdigest()[:16]
        )
        try:
            result = sync_resource(
                session,
                client,
                "Media",
                batch_size=batch_size,
                max_batches=max_batches,
                source_code=SOURCE_CODE,
                region_code=REGION_CODE,
                backfill=True,
                filter_expression=expression,
                scope_key=scope,
            )
        except ProptxError as exc:
            stats["failed_chunks"] += 1
            print(
                f"media_chunk={index}/{len(_chunks(keys, chunk_size))} "
                f"error={type(exc).__name__}: {str(exc)[:120]}",
                flush=True,
            )
            continue
        stats["chunks"] += 1
        stats["written"] += int(result.get("written", 0))
        if result.get("skipped"):
            stats["denied"] = True
            print(f"media_denied code={result.get('error_code')}", flush=True)
            break
        if index == 1 or index % 10 == 0:
            print(
                f"media_chunk={index}/{len(_chunks(keys, chunk_size))} "
                f"written={result.get('written')} total_written={stats['written']}",
                flush=True,
            )
    return stats


def _enqueue_images(
    session: Any,
    *,
    cities: list[str],
    max_images: int,
    max_images_per_listing: int,
) -> int:
    from sqlalchemy import func, select

    from app.models.domain import ImageAsset, Listing
    from app.repositories import proptx_repository as repo
    from app.services.image_paths import IMAGE_EXTENSIONS

    rows = session.scalars(
        select(ImageAsset)
        .join(Listing, ImageAsset.listing_id == Listing.id)
        .where(
            ImageAsset.source == SOURCE_CODE,
            ImageAsset.origin == "amp",
            ImageAsset.status == "pending-license",
            ImageAsset.source_url.is_not(None),
            ImageAsset.extension.in_(IMAGE_EXTENSIONS),
            ImageAsset.sort_order < max_images_per_listing,
            func.lower(Listing.city).in_([city.lower() for city in cities]),
        )
        .order_by(ImageAsset.sort_order.asc(), ImageAsset.created_at.asc())
        .limit(max_images)
    ).all()
    for asset in rows:
        repo.ensure_image_job(session, asset, priority=asset.sort_order or 100)
    session.commit()
    return len(rows)


def _write_status(payload: dict[str, Any]) -> None:
    text = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True, default=str)
    DEFAULT_STATUS_PATH.parent.mkdir(parents=True, exist_ok=True)
    DEFAULT_STATUS_PATH.write_text(text + "\n", encoding="utf-8")
    os.chmod(DEFAULT_STATUS_PATH, 0o644)
    try:
        HANDOFF_STATUS_PATH.parent.mkdir(parents=True, exist_ok=True)
        HANDOFF_STATUS_PATH.write_text(text + "\n", encoding="utf-8")
        os.chmod(HANDOFF_STATUS_PATH, 0o644)
    except OSError:
        pass


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--cities", default="Markham,Toronto")
    parser.add_argument("--listing-limit", type=int, default=2000)
    parser.add_argument("--images-per-listing", type=int, default=10)
    parser.add_argument("--max-images", type=int, default=20000)
    parser.add_argument("--max-total-gb", type=float, default=30.0)
    parser.add_argument("--per-image-mb", type=float, default=30.0)
    parser.add_argument("--batch-size", type=int, default=100)
    parser.add_argument("--max-batches", type=int, default=120)
    parser.add_argument("--media-chunk-size", type=int, default=20)
    parser.add_argument("--media-max-batches", type=int, default=20)
    parser.add_argument("--concurrency", type=int, default=6)
    parser.add_argument("--timeout", type=float, default=60.0)
    parser.add_argument("--public-base-url", default="http://10.0.0.82:5011")
    parser.add_argument("--target-env", default=DEFAULT_TARGET_ENV)
    parser.add_argument("--token-env", default=DEFAULT_TOKEN_ENV)
    parser.add_argument("--filter", default=None, help="explicit OData city filter")
    parser.add_argument("--probe-only", action="store_true")
    parser.add_argument("--no-download", action="store_true")
    parser.add_argument("--skip-media", action="store_true")
    parser.add_argument("--skip-images", action="store_true")
    args = parser.parse_args()

    _configure_environment(
        Path(args.target_env), Path(args.token_env), args.public_base_url
    )

    from app.core.config import get_settings

    get_settings.cache_clear()
    settings = get_settings()
    if settings.is_production or not settings.database_name.endswith("_test"):
        raise SystemExit("refusing to run against a non-test database")
    if not settings.proptx_api_key:
        raise SystemExit("provider token was not loaded")

    from app.core.db import SessionLocal
    from app.models.domain import ImageAsset, Listing, Source
    from app.services.image_downloader import download_pending_images
    from app.services.proptx_client import ProptxClient, ProptxError

    cities = [city.strip() for city in args.cities.split(",") if city.strip()]
    if not cities:
        raise SystemExit("at least one city is required")
    max_total_bytes = int(args.max_total_gb * 1024**3)
    per_image_bytes = int(args.per_image_mb * 1024**2)

    status: dict[str, Any] = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "target_database": settings.database_name,
        "app_env": settings.app_env,
        "cities": cities,
        "listing_limit": args.listing_limit,
        "images_per_listing": args.images_per_listing,
        "max_images": args.max_images,
        "max_total_gb": args.max_total_gb,
        "source": SOURCE_CODE,
        "filter": args.filter,
        "phases": {},
    }
    # Write an initial marker so Codex/frontends can see a run is in progress.
    _write_status({**status, "state": "starting"})

    try:
        client = ProptxClient()
    except ProptxError as exc:
        _write_status({**status, "state": "failed", "error": str(exc)[:300]})
        print(str(exc), file=sys.stderr)
        return 2

    filters: list[str] = [args.filter] if args.filter else []
    if not filters:
        filters, errors = _probe_filter(client, cities)
        status["probe_errors"] = errors
        if not filters and errors:
            for error in errors[:3]:
                print(f"probe_error={error}", flush=True)
    status["filters"] = filters
    status["filter_mode"] = "provider" if filters else "client-side"
    print(
        f"city_filter_mode={status['filter_mode']} provider_filters={len(filters)}",
        flush=True,
    )
    if args.probe_only:
        _write_status({**status, "state": "probe-done"})
        return 0

    from sqlalchemy import func, select

    with SessionLocal() as session:
        _control_rows(session)
        source = session.scalar(select(Source).where(Source.code == SOURCE_CODE))
        if source is not None:
            source.active = True
            session.commit()

        existing_listings = _count_sample_listings(session, cities)
        remaining_listings = max(0, args.listing_limit - existing_listings)
        status["existing_sample_listings"] = existing_listings
        status["property_target_remaining"] = remaining_listings
        print(
            f"existing_sample_listings={existing_listings} "
            f"property_target_remaining={remaining_listings}",
            flush=True,
        )
        if remaining_listings:
            status["phases"]["property"] = _sync_properties(
                session,
                client,
                cities=cities,
                limit=remaining_listings,
                max_batches=args.max_batches,
                batch_size=args.batch_size,
                filters=filters,
            )
        else:
            status["phases"]["property"] = {
                "skipped": "target already reached",
                "written": 0,
            }
        _write_status({**status, "state": "properties-synced"})

        keys = _sample_listing_keys(session, cities, args.listing_limit)
        status["sample_listing_keys"] = len(keys)
        print(f"sample_listing_keys={len(keys)}", flush=True)
        if not keys:
            _write_status({**status, "state": "failed", "error": "no sample listings matched"})
            return 1

        if not args.skip_media:
            status["phases"]["media"] = _sync_media(
                session,
                client,
                keys=keys,
                chunk_size=args.media_chunk_size,
                max_batches=args.media_max_batches,
                batch_size=args.batch_size,
            )
            _write_status({**status, "state": "media-synced"})

        if not args.skip_images:
            queued = _enqueue_images(
                session,
                cities=cities,
                max_images=args.max_images,
                max_images_per_listing=args.images_per_listing,
            )
            status["phases"]["queued_images"] = queued
            print(f"queued_images={queued}", flush=True)
            _write_status({**status, "state": "images-queued"})

            if not args.no_download:
                def progress(event: dict[str, Any]) -> None:
                    print(json.dumps(event, ensure_ascii=False, default=str), flush=True)

                status["phases"]["download"] = download_pending_images(
                    session,
                    source=SOURCE_CODE,
                    cities=cities,
                    max_images_per_listing=args.images_per_listing,
                    max_images=args.max_images,
                    max_total_bytes=max_total_bytes,
                    per_image_max_bytes=per_image_bytes,
                    concurrency=args.concurrency,
                    timeout=args.timeout,
                    progress=progress,
                )

        listing_count = session.scalar(
            select(func.count())
            .select_from(Listing)
            .join(Source, Listing.source_id == Source.id)
            .where(
                Source.code == SOURCE_CODE,
                func.lower(Listing.city).in_([city.lower() for city in cities]),
            )
        )
        asset_count = session.scalar(
            select(func.count())
            .select_from(ImageAsset)
            .join(Listing, ImageAsset.listing_id == Listing.id)
            .where(
                ImageAsset.source == SOURCE_CODE,
                func.lower(Listing.city).in_([city.lower() for city in cities]),
            )
        )
        downloaded = session.scalar(
            select(func.count())
            .select_from(ImageAsset)
            .join(Listing, ImageAsset.listing_id == Listing.id)
            .where(
                ImageAsset.source == SOURCE_CODE,
                ImageAsset.status == "downloaded",
                func.lower(Listing.city).in_([city.lower() for city in cities]),
            )
        )
        downloaded_bytes = session.scalar(
            select(func.coalesce(func.sum(ImageAsset.file_size), 0))
            .select_from(ImageAsset)
            .join(Listing, ImageAsset.listing_id == Listing.id)
            .where(
                ImageAsset.source == SOURCE_CODE,
                ImageAsset.status == "downloaded",
                func.lower(Listing.city).in_([city.lower() for city in cities]),
            )
        )
        status.update(
            {
                "state": "done",
                "listings_in_db": int(listing_count or 0),
                "image_assets_in_db": int(asset_count or 0),
                "images_downloaded": int(downloaded or 0),
                "image_bytes_downloaded": int(downloaded_bytes or 0),
                "image_root": str(settings.image_storage_root),
            }
        )

    _write_status(status)
    print(
        f"sample_done listings={status.get('listings_in_db')} "
        f"assets={status.get('image_assets_in_db')} "
        f"downloaded={status.get('images_downloaded')} "
        f"bytes={status.get('image_bytes_downloaded')}",
        flush=True,
    )
    print(f"status_file={DEFAULT_STATUS_PATH}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
