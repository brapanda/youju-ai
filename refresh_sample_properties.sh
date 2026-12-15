#!/usr/bin/env bash
# Reconcile only the isolated sample; no live cursors or media downloads.
set -euo pipefail
cd "$(dirname "$0")"
./deploy/run_python_test.sh - <<'PY'
from app.core.config import get_settings
from app.core.db import SessionLocal
from scripts.seed_test_fixtures import require_test_database

with SessionLocal() as session:
    require_test_database(session)
    if get_settings().database_name != "youju_ai_test":
        raise SystemExit("sample migration requires youju_ai_test")
PY
./deploy/run_alembic_test.sh upgrade head
dir=/tmp/opencode
report="$(mktemp "$dir/property-coverage.XXXXXX")"
trap 'rm -f "$report"' EXIT
./deploy/run_python_test.sh scripts/audit_property_fields.py > "$report"
cp "$report" "$dir/youju-property-before.json"
status=0
./deploy/run_sample_sync.sh scripts/refresh_sample_details.py || status=$?
./deploy/run_python_test.sh scripts/audit_property_fields.py > "$report"
mv "$report" "$dir/youju-property-after.json"
echo "Before/after field counts: $dir/youju-property-{before,after}.json"
./.venv/bin/python - "$dir/youju-property-after.json" <<'PY'
import json
import sys
from pathlib import Path

audit = json.loads(Path(sys.argv[1]).read_text())
print("sample:", dict(audit["counts"]))
print("missing lookup groups:", audit["missing_lookup_names"])
print("typed mismatches:", audit["typed_column_mismatches"], "parking mismatches:", audit["parking_mismatches"])
for field in ("ListPrice", "ClosePrice", "CloseDate", "LivingAreaRange", "CityRegion",
              "ApproximateAge", "GarageParkingSpaces", "ParkingSpaces", "ParkingTotal",
              "ParkingFeatures", "ParkingType1", "ParkingType2", "GarageType", "ListOfficeName",
              "VirtualTourFlagYN", "VirtualTourURLBranded", "VirtualTourURLBranded2",
              "VirtualTourURLUnbranded", "VirtualTourURLUnbranded2"):
    print(field, audit["fields"].get(field, "not in source metadata"))
PY
exit "$status"
