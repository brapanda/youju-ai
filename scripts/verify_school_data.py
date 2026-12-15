"""Read-only verification of imported Ontario school data. Prints no secrets."""
from __future__ import annotations

import sys
from pathlib import Path

from sqlalchemy import text

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.db import SessionLocal  # noqa: E402
from scripts.seed_test_fixtures import require_test_database  # noqa: E402


def main() -> int:
    require_test_database()
    with SessionLocal() as session:
        require_test_database(session)

        schools = session.execute(text("SELECT count(*) FROM schools")).scalar_one()
        boundaries = session.execute(
            text("SELECT count(*) FROM school_boundaries")
        ).scalar_one()
        with_bsid = session.execute(
            text("SELECT count(*) FROM school_boundaries WHERE bsid IS NOT NULL")
        ).scalar_one()
        joinable = session.execute(
            text(
                "SELECT count(*) FROM school_boundaries b "
                "JOIN schools s ON s.bsid = b.bsid"
            )
        ).scalar_one()
        invalid = session.execute(
            text(
                "SELECT count(*) FROM school_boundaries "
                "WHERE NOT ST_IsValid(geom)"
            )
        ).scalar_one()
        bad_srid = session.execute(
            text(
                "SELECT count(*) FROM school_boundaries "
                "WHERE ST_SRID(geom) <> 4326"
            )
        ).scalar_one()
        empty_names = session.execute(
            text(
                "SELECT count(*) FROM school_boundaries "
                "WHERE btrim(school_name) = ''"
            )
        ).scalar_one()
        rated = session.execute(
            text("SELECT count(*) FROM schools WHERE eqao_avg5_rating IS NOT NULL")
        ).scalar_one()
        ranked = session.execute(
            text("SELECT count(*) FROM schools WHERE rank_province IS NOT NULL")
        ).scalar_one()
        qualified = session.execute(
            text(
                "SELECT count(*) FROM schools "
                "WHERE qualified IS TRUE AND rank_province_qualified IS NOT NULL"
            )
        ).scalar_one()
        ratings_out_of_range = session.execute(
            text(
                "SELECT count(*) FROM schools "
                "WHERE (eqao_avg5_rating IS NOT NULL "
                "       AND (eqao_avg5_rating < 0 OR eqao_avg5_rating > 10)) "
                "   OR (latest_rating IS NOT NULL "
                "       AND (latest_rating < 0 OR latest_rating > 10))"
            )
        ).scalar_one()
        no_coords = session.execute(
            text(
                "SELECT count(*) FROM schools "
                "WHERE latitude IS NULL OR longitude IS NULL"
            )
        ).scalar_one()

    print(f"schools={schools}")
    print(f"rated_schools={rated}")
    print(f"ranked_schools={ranked}")
    print(f"qualified_ranked_schools={qualified}")
    print(f"ratings_outside_0_to_10={ratings_out_of_range}")
    print(f"schools_without_coordinates={no_coords}")
    print(f"school_boundaries={boundaries}")
    print(f"boundaries_with_bsid={with_bsid}")
    print(f"boundaries_joinable_to_schools={joinable}")
    print(f"invalid_boundary_geometries={invalid}")
    print(f"boundaries_with_wrong_srid={bad_srid}")
    print(f"boundaries_with_empty_name={empty_names}")

    ok = (
        schools > 0
        and boundaries > 0
        and joinable > 0
        and invalid == 0
        and bad_srid == 0
        and empty_names == 0
        and rated > 0
        and ranked > 0
        and qualified > 0
        and ratings_out_of_range == 0
    )
    print("school_data_ok" if ok else "school_data_problem")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
