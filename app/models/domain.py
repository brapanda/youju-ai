from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal
from typing import Any
from uuid import UUID

from geoalchemy2 import Geometry
from sqlalchemy import (
    Boolean,
    Date,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Integer,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    func,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column
from sqlalchemy.types import Uuid

from app.models.base import Base

TIMESTAMP = DateTime(timezone=True)


class Source(Base):
    __tablename__ = "sources"

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    code: Mapped[str] = mapped_column(String(80), unique=True, nullable=False)
    provider: Mapped[str] = mapped_column(String(80), nullable=False)
    region_code: Mapped[str] = mapped_column(String(40), nullable=False)
    country: Mapped[str] = mapped_column(String(2), nullable=False, default="CA")
    province_state: Mapped[str] = mapped_column(String(80), nullable=False)
    license_info: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class Listing(Base):
    __tablename__ = "listings"
    __table_args__ = (
        UniqueConstraint(
            "source_id", "region_code", "external_listing_id", name="uq_listing_natural_key"
        ),
        UniqueConstraint("house_id", name="uq_listing_house_id"),
        UniqueConstraint("source_id", "id", name="uq_listing_source_id"),
        Index("ix_listings_status_updated", "status", "updated_at"),
        Index("ix_listings_place", "country", "province_state", "city"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    house_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), nullable=False, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="RESTRICT"), nullable=False
    )
    region_code: Mapped[str] = mapped_column(String(40), nullable=False)
    country: Mapped[str] = mapped_column(String(2), nullable=False)
    province_state: Mapped[str] = mapped_column(String(80), nullable=False)
    external_listing_id: Mapped[str] = mapped_column(Text, nullable=False)

    listing_type: Mapped[str | None] = mapped_column(String(40))
    property_type: Mapped[str | None] = mapped_column(String(80))
    status: Mapped[str] = mapped_column(String(40), nullable=False, default="active")
    address_line: Mapped[str | None] = mapped_column(Text)
    city: Mapped[str | None] = mapped_column(String(160))
    postal_code: Mapped[str | None] = mapped_column(String(20))

    price: Mapped[Decimal | None] = mapped_column(Numeric(18, 2))
    close_price: Mapped[Decimal | None] = mapped_column(Numeric(18, 2))
    close_date: Mapped[date | None] = mapped_column(Date)
    living_area_range: Mapped[str | None] = mapped_column(Text)
    living_area_units: Mapped[str | None] = mapped_column(Text)
    building_area_total: Mapped[Decimal | None] = mapped_column(Numeric)
    building_area_units: Mapped[str | None] = mapped_column(Text)
    city_region: Mapped[str | None] = mapped_column(Text)
    approximate_age: Mapped[str | None] = mapped_column(Text)
    currency: Mapped[str] = mapped_column(String(3), nullable=False, default="CAD")
    bedrooms: Mapped[int | None] = mapped_column(Integer)
    bathrooms: Mapped[Decimal | None] = mapped_column(Numeric(5, 2))
    square_feet: Mapped[int | None] = mapped_column(Integer)
    lot_size: Mapped[str | None] = mapped_column(String(120))
    year_built: Mapped[int | None] = mapped_column(Integer)
    description: Mapped[str | None] = mapped_column(Text)

    latitude: Mapped[Decimal | None] = mapped_column(Numeric(10, 7))
    longitude: Mapped[Decimal | None] = mapped_column(Numeric(10, 7))
    source_url: Mapped[str | None] = mapped_column(Text)
    access_locked: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)

    raw_payload: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    normalized_payload: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    first_seen_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    last_seen_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ListingRestricted(Base):
    """Sensitive fields are stored separately and never selected for public DTOs."""

    __tablename__ = "listing_restricted"

    listing_id: Mapped[UUID] = mapped_column(
        ForeignKey("listings.id", ondelete="CASCADE"), primary_key=True
    )
    sensitive_fields: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    secure_image_refs: Mapped[list[Any]] = mapped_column(JSONB, nullable=False, default=list)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ListingPoint(Base):
    __tablename__ = "listing_points"
    __table_args__ = (Index("ix_listing_points_geom", "geom", postgresql_using="gist"),)

    listing_id: Mapped[UUID] = mapped_column(
        ForeignKey("listings.id", ondelete="CASCADE"), primary_key=True
    )
    geom: Mapped[Any] = mapped_column(Geometry("Point", srid=4326), nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ListingEvent(Base):
    __tablename__ = "listing_events"
    __table_args__ = (
        UniqueConstraint("listing_id", "event_type", "source_event_id", name="uq_listing_event"),
        Index("ix_listing_events_event_at", "event_at"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    listing_id: Mapped[UUID] = mapped_column(
        ForeignKey("listings.id", ondelete="CASCADE"), nullable=False
    )
    event_type: Mapped[str] = mapped_column(String(40), nullable=False)
    source_event_id: Mapped[str] = mapped_column(Text, nullable=False)
    event_at: Mapped[datetime] = mapped_column(TIMESTAMP, nullable=False)
    payload: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())


class Boundary(Base):
    """Community, municipality, school catchment, and future zoning polygons."""

    __tablename__ = "boundaries"
    __table_args__ = (
        Index("ix_boundaries_geom", "geom", postgresql_using="gist"),
        Index("ix_boundaries_kind_region", "kind", "country", "province_state"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    kind: Mapped[str] = mapped_column(String(40), nullable=False)
    external_id: Mapped[str | None] = mapped_column(Text)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    country: Mapped[str] = mapped_column(String(2), nullable=False)
    province_state: Mapped[str] = mapped_column(String(80), nullable=False)
    source: Mapped[str] = mapped_column(String(80), nullable=False)
    geom: Mapped[Any] = mapped_column(Geometry("Geometry", srid=4326), nullable=False)
    properties: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ImageAsset(Base):
    __tablename__ = "image_assets"
    __table_args__ = (
        UniqueConstraint("source", "region", "listing_key", "file_path", name="uq_image_asset"),
        Index("ix_image_assets_house_id", "house_id", "sort_order"),
        Index("ix_image_assets_status", "status"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source: Mapped[str] = mapped_column(String(80), nullable=False)
    region: Mapped[str] = mapped_column(String(40), nullable=False)
    listing_key: Mapped[str] = mapped_column(Text, nullable=False)
    external_listing_id: Mapped[str | None] = mapped_column(Text)
    listing_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("listings.id", ondelete="SET NULL")
    )
    property_media_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("property_media.id", ondelete="SET NULL")
    )
    media_key: Mapped[str | None] = mapped_column(Text)
    origin: Mapped[str] = mapped_column(String(24), nullable=False, default="legacy")
    storage_root: Mapped[str | None] = mapped_column(Text)
    relative_path: Mapped[str | None] = mapped_column(Text)
    source_url: Mapped[str | None] = mapped_column(Text)
    extension: Mapped[str | None] = mapped_column(String(16))
    license_status: Mapped[str] = mapped_column(
        String(24), nullable=False, default="pending-review"
    )
    house_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("listings.house_id", ondelete="SET NULL")
    )
    file_path: Mapped[str] = mapped_column(Text, nullable=False)
    sort_order: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    status: Mapped[str] = mapped_column(String(24), nullable=False, default="pending")
    checksum_sha256: Mapped[str | None] = mapped_column(String(64))
    file_size: Mapped[int | None] = mapped_column(Integer)
    width: Mapped[int | None] = mapped_column(Integer)
    height: Mapped[int | None] = mapped_column(Integer)
    last_error: Mapped[str | None] = mapped_column(Text)
    fetched_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ImageJob(Base):
    __tablename__ = "image_jobs"
    __table_args__ = (Index("ix_image_jobs_state_next", "state", "next_attempt_at"),)

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    image_asset_id: Mapped[UUID] = mapped_column(
        ForeignKey("image_assets.id", ondelete="CASCADE"), nullable=False
    )
    state: Mapped[str] = mapped_column(String(24), nullable=False, default="queued")
    attempts: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    resume_offset: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    priority: Mapped[int] = mapped_column(Integer, nullable=False, default=100)
    next_attempt_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    locked_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    last_error: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class SyncRun(Base):
    __tablename__ = "sync_runs"
    __table_args__ = (UniqueConstraint("idempotency_key", name="uq_sync_run_idempotency"),)

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source: Mapped[str] = mapped_column(String(80), nullable=False)
    region: Mapped[str] = mapped_column(String(40), nullable=False)
    idempotency_key: Mapped[str] = mapped_column(Text, nullable=False)
    state: Mapped[str] = mapped_column(String(24), nullable=False, default="queued")
    watermark: Mapped[str | None] = mapped_column(Text)
    stats: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    error: Mapped[str | None] = mapped_column(Text)
    started_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    finished_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())


class CreditAccount(Base):
    __tablename__ = "credit_accounts"
    __table_args__ = (
        UniqueConstraint("subject_type", "subject_id", "month", name="uq_credit_account_month"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    subject_type: Mapped[str] = mapped_column(String(16), nullable=False)
    subject_id: Mapped[str] = mapped_column(Text, nullable=False)
    month: Mapped[date] = mapped_column(Date, nullable=False)
    free_quota: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    bonus_quota: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    used: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class CreditLedger(Base):
    __tablename__ = "credit_ledger"
    __table_args__ = (UniqueConstraint("idempotency_key", name="uq_credit_idempotency"),)

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    account_id: Mapped[UUID] = mapped_column(
        ForeignKey("credit_accounts.id", ondelete="RESTRICT"), nullable=False
    )
    delta: Mapped[int] = mapped_column(Integer, nullable=False)
    reason: Mapped[str] = mapped_column(String(80), nullable=False)
    rate_code: Mapped[str | None] = mapped_column(String(80))
    reference_type: Mapped[str | None] = mapped_column(String(80))
    reference_id: Mapped[str | None] = mapped_column(Text)
    idempotency_key: Mapped[str] = mapped_column(Text, nullable=False)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())


class CreditRate(Base):
    __tablename__ = "credit_rates"

    code: Mapped[str] = mapped_column(String(80), primary_key=True)
    amount: Mapped[int] = mapped_column(Integer, nullable=False)
    description: Mapped[str | None] = mapped_column(Text)
    active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class Favorite(Base):
    __tablename__ = "favorites"
    __table_args__ = (
        UniqueConstraint("subject_type", "subject_id", "listing_id", name="uq_favorite"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    subject_type: Mapped[str] = mapped_column(String(16), nullable=False)
    subject_id: Mapped[str] = mapped_column(Text, nullable=False)
    listing_id: Mapped[UUID] = mapped_column(
        ForeignKey("listings.id", ondelete="CASCADE"), nullable=False
    )
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())


class Conversation(Base):
    __tablename__ = "conversations"

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    subject_type: Mapped[str] = mapped_column(String(16), nullable=False)
    subject_id: Mapped[str] = mapped_column(Text, nullable=False)
    title: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ConversationMessage(Base):
    __tablename__ = "conversation_messages"

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    conversation_id: Mapped[UUID] = mapped_column(
        ForeignKey("conversations.id", ondelete="CASCADE"), nullable=False
    )
    role: Mapped[str] = mapped_column(String(24), nullable=False)
    content: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())


class Subscription(Base):
    __tablename__ = "subscriptions"

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    user_id: Mapped[str] = mapped_column(Text, nullable=False)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    criteria: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False)
    channels: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class SubscriptionMatch(Base):
    __tablename__ = "subscription_matches"
    __table_args__ = (
        UniqueConstraint("subscription_id", "listing_id", "event_type", name="uq_subscription_match"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    subscription_id: Mapped[UUID] = mapped_column(
        ForeignKey("subscriptions.id", ondelete="CASCADE"), nullable=False
    )
    listing_id: Mapped[UUID] = mapped_column(
        ForeignKey("listings.id", ondelete="CASCADE"), nullable=False
    )
    event_type: Mapped[str] = mapped_column(String(40), nullable=False)
    notified_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())


class PushEvent(Base):
    __tablename__ = "push_events"

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    user_id: Mapped[str] = mapped_column(Text, nullable=False)
    kind: Mapped[str] = mapped_column(String(40), nullable=False)
    payload: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False)
    status: Mapped[str] = mapped_column(String(24), nullable=False, default="queued")
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())


class NewsArticle(Base):
    __tablename__ = "news_articles"

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source: Mapped[str] = mapped_column(String(80), nullable=False)
    source_url: Mapped[str] = mapped_column(Text, nullable=False, unique=True)
    title: Mapped[str] = mapped_column(Text, nullable=False)
    original_language: Mapped[str | None] = mapped_column(String(16))
    translated_title: Mapped[str | None] = mapped_column(Text)
    summary: Mapped[str | None] = mapped_column(Text)
    published_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    fetched_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    translated_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    license_status: Mapped[str] = mapped_column(String(24), nullable=False, default="pending")


class AiAnalysisVersion(Base):
    __tablename__ = "ai_analysis_versions"
    __table_args__ = (UniqueConstraint("listing_id", "version", name="uq_analysis_version"),)

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    listing_id: Mapped[UUID] = mapped_column(
        ForeignKey("listings.id", ondelete="CASCADE"), nullable=False
    )
    version: Mapped[int] = mapped_column(Integer, nullable=False)
    model_name: Mapped[str] = mapped_column(String(80), nullable=False)
    prompt_hash: Mapped[str] = mapped_column(String(64), nullable=False)
    input_hash: Mapped[str] = mapped_column(String(64), nullable=False)
    status: Mapped[str] = mapped_column(String(24), nullable=False, default="pending")
    result: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())


class AiAnalysisCache(Base):
    __tablename__ = "ai_analysis_cache"

    listing_id: Mapped[UUID] = mapped_column(
        ForeignKey("listings.id", ondelete="CASCADE"), primary_key=True
    )
    current_version_id: Mapped[UUID] = mapped_column(
        ForeignKey("ai_analysis_versions.id", ondelete="SET NULL"), nullable=True
    )
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ModuleConfig(Base):
    __tablename__ = "module_configs"

    key: Mapped[str] = mapped_column(String(120), primary_key=True)
    config: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    enabled: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ProviderAllowlist(Base):
    __tablename__ = "provider_allowlist"

    provider_code: Mapped[str] = mapped_column(String(80), primary_key=True)
    base_url: Mapped[str] = mapped_column(Text, nullable=False)
    capabilities: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    auth_config_ref: Mapped[str | None] = mapped_column(String(160))
    active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


# --- AMP/PropTx RESO resources -------------------------------------------------
# Complex RESO objects are stored per resource. JSONB is used only for sparse,
# vendor-specific attributes and for retained raw payloads, never as a single
# dumping ground on listings.


class ProviderSyncCursor(Base):
    __tablename__ = "provider_sync_cursors"
    __table_args__ = (
        UniqueConstraint("source_id", "resource_name", "scope_key", name="uq_provider_sync_cursor"),
        Index("ix_provider_sync_cursor_state", "state", "updated_at"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    resource_name: Mapped[str] = mapped_column(String(80), nullable=False)
    scope_key: Mapped[str] = mapped_column(Text, nullable=False, default="")
    last_timestamp: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    last_key: Mapped[str | None] = mapped_column(Text)
    state: Mapped[str] = mapped_column(String(24), nullable=False, default="idle")
    stats: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ResoFieldMetadata(Base):
    __tablename__ = "reso_field_metadata"
    __table_args__ = (
        UniqueConstraint(
            "source_id", "resource_name", "field_name", name="uq_reso_field_metadata"
        ),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    resource_name: Mapped[str] = mapped_column(String(80), nullable=False)
    field_name: Mapped[str] = mapped_column(String(120), nullable=False)
    data_type: Mapped[str | None] = mapped_column(String(80))
    is_key: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    is_nullable: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    # SQL column stays "metadata"; Python attribute cannot shadow DeclarativeBase.metadata.
    field_metadata: Mapped[dict[str, Any]] = mapped_column(
        "metadata", JSONB, nullable=False, default=dict
    )
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ProviderRawRecord(Base):
    __tablename__ = "provider_raw_records"
    __table_args__ = (
        UniqueConstraint(
            "source_id",
            "resource_name",
            "external_key",
            "checksum_sha256",
            name="uq_provider_raw_record",
        ),
        Index(
            "ix_provider_raw_record_lookup",
            "source_id",
            "resource_name",
            "external_key",
            "captured_at",
        ),
        Index("ix_provider_raw_record_expiry", "expires_at"),
        Index("ix_provider_raw_record_payload_gin", "payload", postgresql_using="gin"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    resource_name: Mapped[str] = mapped_column(String(80), nullable=False)
    external_key: Mapped[str] = mapped_column(Text, nullable=False)
    listing_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("listings.id", ondelete="SET NULL")
    )
    checksum_sha256: Mapped[str] = mapped_column(String(64), nullable=False)
    payload: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False)
    captured_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    expires_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)


class PropertyMedia(Base):
    __tablename__ = "property_media"
    __table_args__ = (
        UniqueConstraint("source_id", "media_key", name="uq_property_media"),
        Index("ix_property_media_listing", "listing_id", "sort_order"),
        Index("ix_property_media_modified", "modification_timestamp"),
        Index("ix_property_media_attributes_gin", "attributes", postgresql_using="gin"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    listing_id: Mapped[UUID] = mapped_column(
        ForeignKey("listings.id", ondelete="CASCADE"), nullable=False
    )
    listing_key: Mapped[str] = mapped_column(Text, nullable=False)
    media_key: Mapped[str] = mapped_column(Text, nullable=False)
    media_url: Mapped[str | None] = mapped_column(Text)
    media_type: Mapped[str | None] = mapped_column(String(80))
    media_status: Mapped[str | None] = mapped_column(String(40))
    modification_timestamp: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    sort_order: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    width: Mapped[int | None] = mapped_column(Integer)
    height: Mapped[int | None] = mapped_column(Integer)
    attributes: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class PropertyRoom(Base):
    __tablename__ = "property_rooms"
    __table_args__ = (
        UniqueConstraint("source_id", "room_key", name="uq_property_rooms"),
        Index("ix_property_rooms_listing", "listing_id", "room_type"),
        Index("ix_property_rooms_modified", "modification_timestamp"),
        Index("ix_property_rooms_attributes_gin", "attributes", postgresql_using="gin"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    listing_id: Mapped[UUID] = mapped_column(
        ForeignKey("listings.id", ondelete="CASCADE"), nullable=False
    )
    listing_key: Mapped[str] = mapped_column(Text, nullable=False)
    room_key: Mapped[str] = mapped_column(Text, nullable=False)
    room_type: Mapped[str | None] = mapped_column(String(80))
    room_status: Mapped[str | None] = mapped_column(String(40))
    modification_timestamp: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    attributes: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class PropertyOpenHouse(Base):
    __tablename__ = "property_open_houses"
    __table_args__ = (
        UniqueConstraint("source_id", "open_house_key", name="uq_property_open_houses"),
        Index("ix_property_open_houses_listing", "listing_id", "start_at"),
        Index("ix_property_open_houses_attributes_gin", "attributes", postgresql_using="gin"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    listing_id: Mapped[UUID] = mapped_column(
        ForeignKey("listings.id", ondelete="CASCADE"), nullable=False
    )
    listing_key: Mapped[str] = mapped_column(Text, nullable=False)
    open_house_key: Mapped[str] = mapped_column(Text, nullable=False)
    start_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    end_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    attributes: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class PropertyHistory(Base):
    __tablename__ = "property_history"
    __table_args__ = (
        UniqueConstraint(
            "source_id",
            "resource_name",
            "record_key",
            "field_name",
            "changed_at",
            name="uq_property_history",
        ),
        Index("ix_property_history_changed", "changed_at"),
        Index("ix_property_history_listing", "listing_id", "changed_at"),
        Index("ix_property_history_attributes_gin", "attributes", postgresql_using="gin"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    listing_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("listings.id", ondelete="SET NULL")
    )
    listing_key: Mapped[str | None] = mapped_column(Text)
    resource_name: Mapped[str] = mapped_column(String(80), nullable=False, default="Property")
    record_key: Mapped[str] = mapped_column(Text, nullable=False)
    field_name: Mapped[str] = mapped_column(Text, nullable=False)
    old_value: Mapped[Any | None] = mapped_column(JSONB)
    new_value: Mapped[Any | None] = mapped_column(JSONB)
    changed_at: Mapped[datetime] = mapped_column(TIMESTAMP, nullable=False)
    attributes: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())


class ResoMember(Base):
    __tablename__ = "reso_members"
    __table_args__ = (
        UniqueConstraint("source_id", "member_key", name="uq_reso_members"),
        Index("ix_reso_members_office", "office_key"),
        Index("ix_reso_members_attributes_gin", "attributes", postgresql_using="gin"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    member_key: Mapped[str] = mapped_column(Text, nullable=False)
    office_key: Mapped[str | None] = mapped_column(Text)
    first_name: Mapped[str | None] = mapped_column(Text)
    last_name: Mapped[str | None] = mapped_column(Text)
    member_status: Mapped[str | None] = mapped_column(String(40))
    attributes: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ResoOffice(Base):
    __tablename__ = "reso_offices"
    __table_args__ = (
        UniqueConstraint("source_id", "office_key", name="uq_reso_offices"),
        Index("ix_reso_offices_attributes_gin", "attributes", postgresql_using="gin"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    office_key: Mapped[str] = mapped_column(Text, nullable=False)
    office_name: Mapped[str | None] = mapped_column(Text)
    office_status: Mapped[str | None] = mapped_column(String(40))
    attributes: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ListingOffice(Base):
    """Current listing-side office; names are as reported on each Property."""

    __tablename__ = "listing_offices"
    __table_args__ = (
        ForeignKeyConstraint(["source_id", "listing_id"], ["listings.source_id", "listings.id"],
                             ondelete="CASCADE", name="fk_listing_offices_listing"),
        ForeignKeyConstraint(["source_id", "office_key"], ["reso_offices.source_id", "reso_offices.office_key"],
                             name="fk_listing_offices_office"),
        Index("ix_listing_offices_source_key", "source_id", "office_key"),
    )
    listing_id: Mapped[UUID] = mapped_column(Uuid(as_uuid=True), primary_key=True)
    source_id: Mapped[UUID] = mapped_column(Uuid(as_uuid=True), nullable=False)
    office_key: Mapped[str] = mapped_column(Text, nullable=False)
    office_name: Mapped[str | None] = mapped_column(Text)


class ResoLookup(Base):
    __tablename__ = "reso_lookups"
    __table_args__ = (
        UniqueConstraint(
            "source_id", "lookup_name", "lookup_value", name="uq_reso_lookups"
        ),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    lookup_name: Mapped[str] = mapped_column(String(120), nullable=False)
    lookup_value: Mapped[str] = mapped_column(String(120), nullable=False)
    display_name: Mapped[str | None] = mapped_column(Text)
    active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    attributes: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class ResoQueue(Base):
    __tablename__ = "reso_queue"
    __table_args__ = (
        UniqueConstraint("source_id", "queue_key", name="uq_reso_queue"),
        Index("ix_reso_queue_resource_changed", "resource_name", "changed_at"),
        Index("ix_reso_queue_attributes_gin", "attributes", postgresql_using="gin"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    source_id: Mapped[UUID] = mapped_column(
        ForeignKey("sources.id", ondelete="CASCADE"), nullable=False
    )
    queue_key: Mapped[str] = mapped_column(Text, nullable=False)
    resource_name: Mapped[str] = mapped_column(String(80), nullable=False)
    record_key: Mapped[str] = mapped_column(Text, nullable=False)
    change_type: Mapped[str | None] = mapped_column(String(40))
    changed_at: Mapped[datetime | None] = mapped_column(TIMESTAMP)
    attributes: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=func.now())
