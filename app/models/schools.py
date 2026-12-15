"""School directory, EQAO ratings, and published attendance-area polygons.

These tables are populated by ``scripts/import_school_data.py`` from the
versioned dataset in the Ontario schools package. They are read-only for the
public API; nothing here links to listings until a real boundary exists.
"""
from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any

from geoalchemy2 import Geometry
from sqlalchemy import Boolean, Index, Integer, Numeric, String, Text, TIMESTAMP, Uuid, func
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base


class School(Base):
    __tablename__ = "schools"
    __table_args__ = (
        Index("ix_schools_board_level", "board_name", "level"),
        Index("ix_schools_location", "latitude", "longitude"),
    )

    bsid: Mapped[str] = mapped_column(String(20), primary_key=True)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    board_number: Mapped[str | None] = mapped_column(String(20))
    board_name: Mapped[str] = mapped_column(Text, nullable=False)
    level: Mapped[str | None] = mapped_column(String(20))
    grades: Mapped[str | None] = mapped_column(Text)
    city: Mapped[str | None] = mapped_column(Text)
    address: Mapped[str | None] = mapped_column(Text)
    postal_code: Mapped[str | None] = mapped_column(String(20))
    latitude: Mapped[float | None] = mapped_column(Numeric(10, 7))
    longitude: Mapped[float | None] = mapped_column(Numeric(10, 7))
    phone: Mapped[str | None] = mapped_column(Text)
    website: Mapped[str | None] = mapped_column(Text)

    # Self-computed EQAO composite, not a Fraser Institute rank.
    eqao_avg5_rating: Mapped[float | None] = mapped_column(Numeric(6, 2))
    latest_rating: Mapped[float | None] = mapped_column(Numeric(6, 2))
    latest_year: Mapped[str | None] = mapped_column(String(20))
    years_used: Mapped[int | None] = mapped_column(Integer)
    qualified: Mapped[bool | None] = mapped_column(Boolean)
    rank_province: Mapped[int | None] = mapped_column(Integer)
    rank_board: Mapped[int | None] = mapped_column(Integer)
    rank_province_qualified: Mapped[int | None] = mapped_column(Integer)
    rank_board_qualified: Mapped[int | None] = mapped_column(Integer)
    board_median_avg5: Mapped[float | None] = mapped_column(Numeric(6, 2))
    province_median_avg5: Mapped[float | None] = mapped_column(Numeric(6, 2))

    payload: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )


class SchoolBoundary(Base):
    __tablename__ = "school_boundaries"
    __table_args__ = (
        Index("ix_school_boundaries_bsid", "bsid"),
        Index("ix_school_boundaries_board_key", "board", "school_key"),
        Index("ix_school_boundaries_geom", "geom", postgresql_using="gist"),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, server_default=func.gen_random_uuid()
    )
    board: Mapped[str] = mapped_column(Text, nullable=False)
    school_key: Mapped[str] = mapped_column(Text, nullable=False)
    school_name: Mapped[str] = mapped_column(Text, nullable=False)
    bsid: Mapped[str | None] = mapped_column(String(20))
    level: Mapped[str | None] = mapped_column(String(20))
    program: Mapped[str | None] = mapped_column(String(80))
    grades: Mapped[str | None] = mapped_column(Text)
    address: Mapped[str | None] = mapped_column(Text)
    effective: Mapped[str | None] = mapped_column(String(40))
    source_file: Mapped[str | None] = mapped_column(Text)
    source_url: Mapped[str | None] = mapped_column(Text)
    source_layer: Mapped[str | None] = mapped_column(Text)
    geom: Mapped[Any] = mapped_column(Geometry("Geometry", srid=4326), nullable=False)
    properties: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=func.now(), onupdate=func.now()
    )
