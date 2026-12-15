"""Read-only queries for the Ontario school directory and attendance areas."""
from __future__ import annotations

import json
from typing import Any

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models.schools import School, SchoolBoundary
from app.schemas.generated import Bounds


def _apply_bounds(bounds: Bounds, conditions: list[Any]) -> None:
    south = float(bounds.southWest.latitude)
    north = float(bounds.northEast.latitude)
    west = float(bounds.southWest.longitude)
    east = float(bounds.northEast.longitude)
    conditions.append(School.latitude >= south)
    conditions.append(School.latitude <= north)
    if west <= east:
        conditions.append(School.longitude >= west)
        conditions.append(School.longitude <= east)
    else:
        # Bounds crossing the antimeridian.
        conditions.append(
            (School.longitude >= west) | (School.longitude <= east)
        )


def search(
    session: Session,
    bounds: Bounds,
    *,
    limit: int,
    offset: int,
) -> tuple[list[School], int]:
    conditions: list[Any] = [
        School.latitude.is_not(None),
        School.longitude.is_not(None),
    ]
    _apply_bounds(bounds, conditions)
    stmt = select(School).where(*conditions)
    total = int(
        session.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    )
    rows = session.scalars(
        stmt.order_by(School.name.asc(), School.bsid.asc()).limit(limit).offset(offset)
    ).all()
    return list(rows), total


def get(session: Session, bsid: str) -> School | None:
    return session.get(School, bsid)


def has_data(session: Session) -> bool:
    return session.scalar(select(School.bsid).limit(1)) is not None


def schools_in_bounds(session: Session, bounds: Bounds) -> list[School]:
    conditions: list[Any] = [
        School.latitude.is_not(None),
        School.longitude.is_not(None),
    ]
    _apply_bounds(bounds, conditions)
    return list(
        session.scalars(
            select(School)
            .where(*conditions)
            .order_by(School.name.asc(), School.bsid.asc())
        ).all()
    )


def by_ids(session: Session, ids: list[str]) -> list[School]:
    if not ids:
        return []
    rows = session.scalars(select(School).where(School.bsid.in_(ids))).all()
    found = {row.bsid: row for row in rows}
    return [found[bsid] for bsid in ids if bsid in found]


def boundary_metadata(session: Session, bsid: str) -> SchoolBoundary | None:
    return session.scalars(
        select(SchoolBoundary)
        .where(SchoolBoundary.bsid == bsid)
        .order_by(SchoolBoundary.school_key, SchoolBoundary.program)
        .limit(1)
    ).first()


def boundary_geojson(session: Session, bsid: str) -> dict[str, Any] | None:
    raw = session.scalar(
        select(
            func.ST_AsGeoJSON(
                func.ST_Multi(
                    func.ST_CollectionExtract(
                        func.ST_Union(SchoolBoundary.geom), 3
                    )
                )
            )
        ).where(SchoolBoundary.bsid == bsid)
    )
    if not raw:
        return None
    return json.loads(raw)


def boundary_wkt(session: Session, bsid: str) -> str | None:
    return session.scalar(
        select(
            func.ST_AsText(
                func.ST_CollectionExtract(
                    func.ST_Union(SchoolBoundary.geom), 3
                )
            )
        ).where(SchoolBoundary.bsid == bsid)
    )
