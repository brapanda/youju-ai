"""Import the Youju Ontario schools package into an isolated test database.

Real public school directory, EQAO ratings, and board-published attendance
areas only. The script refuses to run unless the connected database is the
isolated ``*_test`` database (same guard as the test fixtures), so it can never
write to production.

The attendance polygons are internal test/evaluation data: board source terms
vary, and several layers are still pending written permission. Do not expose
them as production data until each board licence is confirmed.

Usage:
    ./deploy/run_python_test.sh scripts/import_school_data.py \
        --dataset-dir /tmp/opencode/school-data
"""
from __future__ import annotations

import argparse
import csv
import json
import sys
from pathlib import Path
from typing import Any, Iterable

from sqlalchemy import text

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.db import SessionLocal  # noqa: E402
from scripts.seed_test_fixtures import require_test_database  # noqa: E402

DEFAULT_DATASET = Path("/tmp/opencode/school-data")


def _num(value: Any, cast=float):
    if value is None or value == "":
        return None
    try:
        return cast(str(value))
    except (TypeError, ValueError):
        return None


def _int(value: Any) -> int | None:
    return _num(value, int)


def _bool(value: Any) -> bool | None:
    if value is None or value == "":
        return None
    return str(value).strip().lower() in {"1", "true", "t", "yes", "y"}


def _rows(path: Path) -> list[dict[str, str]]:
    with path.open(encoding="utf-8-sig", newline="") as fh:
        return list(csv.DictReader(fh))


def load_schools(dataset: Path) -> list[dict[str, Any]]:
    ratings = {r["bsid"]: r for r in _rows(dataset / "school_ratings.csv")}
    schools: list[dict[str, Any]] = []
    for row in _rows(dataset / "schools.csv"):
        rating = ratings.get(row["bsid"], {})
        schools.append(
            {
                "bsid": row["bsid"],
                "name": row["name"],
                "board_number": row.get("board_number"),
                "board_name": row["board_name"],
                "level": row.get("level"),
                "grades": row.get("grades"),
                "city": row.get("city"),
                "address": row.get("address"),
                "postal_code": row.get("postal_code"),
                "latitude": _num(row.get("lat")),
                "longitude": _num(row.get("lon")),
                "phone": row.get("phone"),
                "website": row.get("website"),
                "eqao_avg5_rating": _num(rating.get("eqao_avg5_rating")),
                "latest_rating": _num(rating.get("latest_rating")),
                "latest_year": rating.get("latest_year"),
                "years_used": _int(rating.get("years_used")),
                "qualified": _bool(rating.get("qualified")),
                "rank_province": _int(rating.get("rank_province")),
                "rank_board": _int(rating.get("rank_board")),
                "rank_province_qualified": _int(rating.get("rank_province_qualified")),
                "rank_board_qualified": _int(rating.get("rank_board_qualified")),
                "board_median_avg5": _num(rating.get("board_median_avg5")),
                "province_median_avg5": _num(rating.get("province_median_avg5")),
                "payload": json.dumps(row, ensure_ascii=False),
            }
        )
    return schools


def load_boundaries(dataset: Path) -> list[dict[str, Any]]:
    path = dataset / "school_boundaries.geojson"
    data = json.loads(path.read_text(encoding="utf-8"))
    rows: list[dict[str, Any]] = []
    for feature in data.get("features", []):
        geom = feature.get("geometry")
        props = feature.get("properties") or {}
        if not geom or not props.get("school_name"):
            continue
        rows.append(
            {
                "board": props.get("board") or "",
                "school_key": props.get("school_key") or "",
                "school_name": props["school_name"],
                "bsid": props.get("bsid") or None,
                "level": props.get("level"),
                "program": props.get("program"),
                "grades": props.get("grades"),
                "address": props.get("address"),
                "effective": props.get("effective"),
                "source_file": props.get("source_file"),
                "source_url": props.get("source_url"),
                "source_layer": props.get("source_layer"),
                "geojson": json.dumps(geom, ensure_ascii=False),
                "properties": json.dumps(props, ensure_ascii=False),
            }
        )
    return rows


def _chunks(values: list[Any], size: int = 500) -> Iterable[list[Any]]:
    for start in range(0, len(values), size):
        yield values[start : start + size]


SCHOOL_SQL = text(
    """
    INSERT INTO schools (
        bsid, name, board_number, board_name, level, grades, city, address,
        postal_code, latitude, longitude, phone, website, eqao_avg5_rating,
        latest_rating, latest_year, years_used, qualified, rank_province,
        rank_board, rank_province_qualified, rank_board_qualified,
        board_median_avg5, province_median_avg5, payload
    ) VALUES (
        :bsid, :name, :board_number, :board_name, :level, :grades, :city,
        :address, :postal_code, :latitude, :longitude, :phone, :website,
        :eqao_avg5_rating, :latest_rating, :latest_year, :years_used,
        :qualified, :rank_province, :rank_board, :rank_province_qualified,
        :rank_board_qualified, :board_median_avg5, :province_median_avg5,
        CAST(:payload AS jsonb)
    )
    ON CONFLICT (bsid) DO UPDATE SET
        name = EXCLUDED.name,
        board_number = EXCLUDED.board_number,
        board_name = EXCLUDED.board_name,
        level = EXCLUDED.level,
        grades = EXCLUDED.grades,
        city = EXCLUDED.city,
        address = EXCLUDED.address,
        postal_code = EXCLUDED.postal_code,
        latitude = EXCLUDED.latitude,
        longitude = EXCLUDED.longitude,
        phone = EXCLUDED.phone,
        website = EXCLUDED.website,
        eqao_avg5_rating = EXCLUDED.eqao_avg5_rating,
        latest_rating = EXCLUDED.latest_rating,
        latest_year = EXCLUDED.latest_year,
        years_used = EXCLUDED.years_used,
        qualified = EXCLUDED.qualified,
        rank_province = EXCLUDED.rank_province,
        rank_board = EXCLUDED.rank_board,
        rank_province_qualified = EXCLUDED.rank_province_qualified,
        rank_board_qualified = EXCLUDED.rank_board_qualified,
        board_median_avg5 = EXCLUDED.board_median_avg5,
        province_median_avg5 = EXCLUDED.province_median_avg5,
        payload = EXCLUDED.payload,
        updated_at = now()
    """
)

BOUNDARY_SQL = text(
    """
    INSERT INTO school_boundaries (
        board, school_key, school_name, bsid, level, program, grades, address,
        effective, source_file, source_url, source_layer, geom, properties
    ) VALUES (
        :board, :school_key, :school_name, :bsid, :level, :program, :grades,
        :address, :effective, :source_file, :source_url, :source_layer,
        ST_CollectionExtract(
            ST_MakeValid(ST_SetSRID(ST_GeomFromGeoJSON(:geojson), 4326)), 3
        ),
        CAST(:properties AS jsonb)
    )
    """
)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset-dir", type=Path, default=DEFAULT_DATASET)
    args = parser.parse_args()
    dataset = args.dataset_dir.expanduser().resolve()
    for name in ("schools.csv", "school_ratings.csv", "school_boundaries.geojson"):
        if not (dataset / name).is_file():
            print(f"missing {dataset / name}", file=sys.stderr)
            return 2

    schools = load_schools(dataset)
    boundaries = load_boundaries(dataset)
    if not schools or not boundaries:
        print("dataset is empty; refusing to import", file=sys.stderr)
        return 1

    require_test_database()
    with SessionLocal() as session:
        require_test_database(session)

        for batch in _chunks(schools):
            session.execute(SCHOOL_SQL, batch)

        session.execute(text("DELETE FROM school_boundaries"))
        for batch in _chunks(boundaries, 250):
            session.execute(BOUNDARY_SQL, batch)

        session.commit()

        school_count = session.execute(
            text("SELECT count(*) FROM schools")
        ).scalar_one()
        boundary_count = session.execute(
            text("SELECT count(*) FROM school_boundaries")
        ).scalar_one()
        boundary_with_bsid = session.execute(
            text("SELECT count(*) FROM school_boundaries WHERE bsid IS NOT NULL")
        ).scalar_one()
        joinable = session.execute(
            text(
                "SELECT count(*) FROM school_boundaries b "
                "JOIN schools s ON s.bsid = b.bsid"
            )
        ).scalar_one()

    print(f"schools={school_count}")
    print(f"school_boundaries={boundary_count}")
    print(f"boundaries_with_bsid={boundary_with_bsid}")
    print(f"boundaries_joinable_to_schools={joinable}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
