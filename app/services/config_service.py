"""Application configuration endpoints driven only by contract fields."""
from __future__ import annotations

from sqlalchemy import select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.api.pagination import decode_cursor, empty_page, page_info
from app.core.config import get_settings
from app.core.db import SessionLocal
from app.models.domain import ModuleConfig
from app.models.schools import School
from app.schemas.generated import (
    AppConfig,
    Availability,
    Boundary,
    Capabilities,
    Category,
    Discovery,
    ListingOptions,
    Provenance,
    RegionPage,
    Schools,
    Status,
)
from app.services.property_types import dictionary_entries


def config_value(key: str, default: object) -> object:
    """Read a controlled DB config value; fall back safely if DB is unavailable."""
    try:
        session: Session = SessionLocal()
        try:
            row = session.get(ModuleConfig, key)
            if row is None or not row.enabled:
                return default
            return row.config.get("value", default)
        finally:
            session.close()
    except SQLAlchemyError:
        return default


def _school_data_available() -> bool:
    """True only when the isolated database has the imported school directory."""
    try:
        session: Session = SessionLocal()
        try:
            return session.scalar(select(School.bsid).limit(1)) is not None
        finally:
            session.close()
    except SQLAlchemyError:
        return False


def app_config() -> AppConfig:
    settings = get_settings()
    threshold = int(
        config_value("map.listing_threshold", settings.listing_map_threshold)
    )
    # The school threshold is independent. It is reported only once the school
    # directory is actually imported; the listing threshold is never reused.
    schools_available = _school_data_available()
    school_threshold = (
        int(config_value("map.school_threshold", settings.school_map_threshold))
        if schools_available
        else None
    )
    return AppConfig.model_validate(
        {
            "propertyClusterThreshold": threshold,
            "schoolClusterThreshold": school_threshold,
            "maximumMapZoom": None,
            "discovery": Discovery.model_validate(
                {
                    "fallbackMunicipalityName": "Toronto",
                    "fallbackMunicipalityId": None,
                    "defaultRadiusKm": 5,
                }
            ).model_dump(mode="json", warnings=False),
            "capabilities": Capabilities.model_validate(
                {
                    "schools": (
                        Schools.available.value
                        if school_threshold is not None
                        else Schools.pending.value
                    ),
                    "subscriptions": "pending",
                    "credits": "pending",
                    "analyses": "pending",
                }
            ).model_dump(mode="json", warnings=False),
        }
    )


def listing_options() -> ListingOptions:
    return ListingOptions.model_validate(
        {
            "categories": [value.value for value in Category],
            "statuses": [value.value for value in Status],
            "propertyTypes": dictionary_entries(),
            "garageDefinition": None,
            "parkingDefinition": "AMP ParkingTotal",
            "source": Provenance.model_validate(
                {"provider": None, "asOf": None, "referenceUrl": None}
            ).model_dump(mode="json", warnings=False),
        }
    )


def regions(*, limit: int, cursor: str | None, parent_id: str | None) -> RegionPage:
    context = {
        "operation": "regions.list",
        "parentId": parent_id,
    }
    offset = decode_cursor(context, cursor)
    return RegionPage.model_validate(
        {
            "items": [],
            "page": page_info(
                limit=limit, offset=offset, total=0, context=context, has_more=False
            ).model_dump(mode="json", warnings=False),
        }
    )


def pending_boundary() -> Boundary:
    return Boundary.model_validate(
        {
            "availability": Availability.pending.value,
            "geometry": None,
            "source": Provenance.model_validate(
                {"provider": None, "asOf": None, "referenceUrl": None}
            ).model_dump(mode="json", warnings=False),
            "version": None,
        }
    )
