"""Read-only index of existing house/{MLS}/ image directories.

This module never moves, renames, rewrites, or deletes files. It records the
current absolute file path so DB IDs can later be reconciled with image links.
"""
from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.domain import ImageAsset


@dataclass
class IndexResult:
    directories: int = 0
    files_seen: int = 0
    assets_created: int = 0
    assets_updated: int = 0
    errors: int = 0


def _candidate_files(house_dir: Path):
    for path in sorted(house_dir.iterdir(), key=lambda p: p.name):
        if path.is_file() and not path.is_symlink():
            yield path


def index_existing_images(
    session: Session,
    *,
    roots: list[Path],
    source: str,
    region: str,
    dry_run: bool = True,
    max_files: int | None = None,
    batch_size: int = 1000,
) -> IndexResult:
    """Index existing files under roots that point directly at a `house` dir.

    Set dry_run=False only after the mapping audit is approved. max_files is a
    safety brake for the multi-million-file directory.
    """
    result = IndexResult()
    pending = 0

    for root in roots:
        if not root.is_dir():
            continue
        for house_dir in sorted(root.iterdir(), key=lambda p: p.name):
            if not house_dir.is_dir() or house_dir.is_symlink():
                continue
            result.directories += 1
            listing_key = house_dir.name
            for order, file_path in enumerate(_candidate_files(house_dir)):
                if max_files is not None and result.files_seen >= max_files:
                    return result
                result.files_seen += 1
                path_str = str(file_path.resolve())
                if dry_run:
                    continue

                existing = session.scalar(
                    select(ImageAsset).where(
                        ImageAsset.source == source,
                        ImageAsset.region == region,
                        ImageAsset.listing_key == listing_key,
                        ImageAsset.file_path == path_str,
                    )
                )
                if existing is None:
                    session.add(
                        ImageAsset(
                            source=source,
                            region=region,
                            listing_key=listing_key,
                            external_listing_id=listing_key,
                            house_id=None,
                            file_path=path_str,
                            sort_order=order,
                            status="indexed",
                            origin="legacy",
                            storage_root=str(root.resolve()),
                            relative_path=f"{listing_key}/{file_path.name}",
                            extension=file_path.suffix.lstrip(".").lower() or None,
                            source_url=None,
                            license_status="pending-review",
                        )
                    )
                    result.assets_created += 1
                else:
                    existing.sort_order = order
                    existing.status = "indexed"
                    existing.origin = "legacy"
                    existing.storage_root = str(root.resolve())
                    existing.relative_path = f"{listing_key}/{file_path.name}"
                    existing.extension = file_path.suffix.lstrip(".").lower() or None
                    existing.license_status = "pending-review"
                    result.assets_updated += 1

                pending += 1
                if pending >= batch_size:
                    session.commit()
                    pending = 0

    if pending and not dry_run:
        session.commit()
    return result
