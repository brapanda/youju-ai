"""Independent worker for PropTx sync and image download queues.

Jobs are claimed with PostgreSQL row locks so repeated worker starts are safe.
The PropTx handler is idempotent: it uses timestamp+key cursors and the
provider allowlist/ModuleConfig gate. Image downloads stay a separate queue and
are not enabled without an approved storage policy.
"""
from __future__ import annotations

import logging
import time
from datetime import datetime, timedelta, timezone

from sqlalchemy import select, text

from app.core.config import get_settings
from app.core.db import SessionLocal
from app.models.domain import ImageJob, SyncRun
from app.repositories import proptx_repository as repo
from app.services.image_downloader import download_asset
from app.services.proptx_adapter import active_resources, sync_resource
from app.services.proptx_client import ProptxClient

log = logging.getLogger("youju.worker")
settings = get_settings()

POLL_SECONDS = 5
SYNC_SOURCE = "proptx-on"
SYNC_REGION = "ON"
BATCH_SIZE = 100
MAX_BATCHES = 10


def ensure_sync_run(session) -> SyncRun | None:
    """Queue at most one deterministic sync run per configured interval."""
    interval_minutes = max(1, int(settings.sync_interval_minutes))
    bucket = int(time.time() // (interval_minutes * 60))
    idempotency_key = f"proptx:{SYNC_SOURCE}:{SYNC_REGION}:{bucket}"
    pending = session.scalar(
        select(SyncRun)
        .where(SyncRun.state.in_(("queued", "running")))
        .order_by(SyncRun.created_at)
        .limit(1)
    )
    if pending is not None:
        return None
    existing = session.scalar(
        select(SyncRun).where(SyncRun.idempotency_key == idempotency_key)
    )
    if existing is not None:
        return None
    row = SyncRun(
        source=SYNC_SOURCE,
        region=SYNC_REGION,
        idempotency_key=idempotency_key,
        state="queued",
        stats={},
    )
    session.add(row)
    session.commit()
    return row


def claim_sync_run(session) -> SyncRun | None:
    now = datetime.now(timezone.utc)
    row = (
        session.execute(
            select(SyncRun)
            .where(SyncRun.state == "queued")
            .where(
                (SyncRun.finished_at.is_(None))
                | (SyncRun.finished_at <= now - timedelta(minutes=settings.sync_interval_minutes))
            )
            .order_by(SyncRun.created_at)
            .with_for_update(skip_locked=True)
            .limit(1)
        )
    ).scalar_one_or_none()
    if row is not None:
        row.state = "running"
        row.started_at = now
        session.commit()
    return row


def claim_image_job(session) -> ImageJob | None:
    now = datetime.now(timezone.utc)
    row = (
        session.execute(
            select(ImageJob)
            .where(ImageJob.state == "queued")
            .where(ImageJob.next_attempt_at <= now)
            .order_by(ImageJob.priority, ImageJob.next_attempt_at)
            .with_for_update(skip_locked=True)
            .limit(1)
        )
    ).scalar_one_or_none()
    if row is not None:
        row.state = "running"
        row.locked_at = now
        session.commit()
    return row


def run_sync_job(session, row: SyncRun) -> None:
    active = repo.source_active(
        session, f"proptx.source_active.{row.source}", False
    ) and repo.provider_allowed(session, "proptx", settings.proptx_base_url)
    if not active:
        row.stats = {"skipped": "controlled config disabled"}
        return

    client = ProptxClient()
    results = []
    for resource in active_resources(session):
        results.append(
            sync_resource(
                session,
                client,
                resource,
                batch_size=BATCH_SIZE,
                max_batches=MAX_BATCHES,
                source_code=row.source,
                region_code=row.region,
            )
        )
    row.stats = {"resources": results}
    watermarks = [result["last_timestamp"] for result in results if result.get("last_timestamp")]
    row.watermark = max(watermarks) if watermarks else None


def run_image_job(row: ImageJob) -> None:
    if row.image_asset_id is None:
        raise RuntimeError("image job has no asset")
    download_asset(
        row.image_asset_id,
        timeout=float(settings.image_download_timeout_seconds),
        max_bytes=int(settings.image_download_max_bytes),
    )


def _fail(session, row, exc: Exception) -> None:
    message = str(exc)[:2000]
    if isinstance(row, ImageJob):
        row.last_error = message
        row.attempts += 1
        row.next_attempt_at = datetime.now(timezone.utc) + timedelta(minutes=5)
        # Keep retrying transient download failures, but stop after a few
        # attempts so a permanently missing provider file cannot spin forever.
        row.state = "queued" if row.attempts < 5 else "error"
    elif isinstance(row, SyncRun):
        row.error = message
        row.state = "error"
    if isinstance(row, ImageJob):
        row.updated_at = datetime.now(timezone.utc)
    session.commit()


def _finish(session, row) -> None:
    row.state = "done"
    row.finished_at = datetime.now(timezone.utc)
    if isinstance(row, ImageJob):
        row.updated_at = datetime.now(timezone.utc)
    session.commit()


def tick() -> None:
    with SessionLocal() as session:
        ensure_sync_run(session)
        sync_row = claim_sync_run(session)
        if sync_row is not None:
            try:
                run_sync_job(session, sync_row)
                _finish(session, sync_row)
            except Exception as exc:  # noqa: BLE001 - worker must not die on one job
                log.exception("sync job failed: %s", sync_row.id)
                _fail(session, sync_row, exc)

        image_row = claim_image_job(session)
        if image_row is not None:
            try:
                run_image_job(image_row)
                _finish(session, image_row)
            except Exception as exc:  # noqa: BLE001
                log.exception("image job failed: %s", image_row.id)
                _fail(session, image_row, exc)


def main() -> None:
    logging.basicConfig(level=logging.INFO)
    log.info("youju worker started; poll=%ss", POLL_SECONDS)
    with SessionLocal() as session:
        session.execute(text("SELECT 1"))
    while True:
        try:
            tick()
        except Exception:  # noqa: BLE001
            log.exception("worker tick failed")
        time.sleep(POLL_SECONDS)


if __name__ == "__main__":
    main()
