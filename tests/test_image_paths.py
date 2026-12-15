from __future__ import annotations

from pathlib import Path

from app.services.image_paths import (
    build_absolute_path,
    build_relative_path,
    extension_from_url,
    is_image_media,
    shard_key,
)


def test_relative_path_is_deterministic_and_sharded() -> None:
    first = build_relative_path(
        source="proptx-on",
        region="ON",
        bucket_key="house-123",
        sort_order=3,
        media_key="Photo 1/abc.jpg",
        extension="jpg",
    )
    second = build_relative_path(
        source="proptx-on",
        region="ON",
        bucket_key="house-123",
        sort_order=3,
        media_key="Photo 1/abc.jpg",
        extension="jpg",
    )

    assert first == second
    assert first.parts[0] == "proptx-on"
    assert first.parts[1] == "on"
    assert len(first.parts[2]) == 2
    assert len(first.parts[3]) == 2
    assert len(first.parts[4]) == 16
    assert first.name.startswith("0003_")
    assert first.suffix == ".jpg"
    assert "/" not in first.name


def test_media_keys_sharing_a_prefix_do_not_collide() -> None:
    common = dict(
        source="proptx-on",
        region="ON",
        bucket_key="N14165962",
        sort_order=2,
        extension="jpg",
    )
    first = build_relative_path(
        media_key="e2e7d8cd-0aa0-46ac-885b-33409ac4cb76-nw",
        **common,
    )
    second = build_relative_path(
        media_key="e2e7d8cd-0aa0-46ac-885b-33409ac4cb76-ne",
        **common,
    )

    assert first != second
    assert first.parent == second.parent
    assert first.name.startswith("0002_")
    assert second.name.startswith("0002_")


def test_different_listing_keys_do_not_share_a_listing_bucket() -> None:
    first = build_relative_path(
        source="proptx-on",
        region="ON",
        bucket_key="listing-a",
        sort_order=0,
        media_key="m1",
        extension="jpg",
    )
    second = build_relative_path(
        source="proptx-on",
        region="ON",
        bucket_key="listing-b",
        sort_order=0,
        media_key="m1",
        extension="jpg",
    )

    assert first.parent != second.parent
    assert shard_key("listing-a") != shard_key("listing-b")


def test_only_photo_media_is_downloadable() -> None:
    assert is_image_media("https://example.test/photo.jpg", None)
    assert is_image_media("https://example.test/photo", "jpeg")
    assert is_image_media(None, "image/png")
    assert not is_image_media("https://example.test/tour.mp4", "video/mp4")
    assert not is_image_media("https://example.test/flyer.pdf", "pdf")
    assert not is_image_media("https://example.test/doc", "docx")
    assert not is_image_media("https://example.test/tour.jpg", "video/mp4")


def test_extension_and_absolute_path_are_safe() -> None:
    assert extension_from_url("https://example.test/a/b.JPEG?x=1", None) == "jpeg"
    assert extension_from_url(None, "image/png") == "png"
    assert extension_from_url(None, "text/html") == "bin"
    assert extension_from_url("https://example.test/a/../../x", None) == "bin"

    relative = build_relative_path(
        source="../../legacy",
        region="ON",
        bucket_key="../../x",
        sort_order=-3,
        media_key="../../x",
        extension="../png",
    )
    assert ".." not in relative.parts
    absolute = build_absolute_path(Path("/tmp/test-images"), relative)
    assert absolute.is_relative_to(Path("/tmp/test-images").resolve())
