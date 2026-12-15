"""Read-only school/map contract checks. No DB credentials or AI calls.

Example:
  .venv/bin/python scripts/verify_school_api.py \
    --base-url http://127.0.0.1:5011 --origin http://localhost:3000 --audit-listings

Contract success does not imply real-listing map readiness or UI acceptance.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import httpx
import yaml
from jsonschema import Draft202012Validator


ROOT = Path(__file__).resolve().parents[1]
ONTARIO = {
    "southWest": {"latitude": 41.6, "longitude": -95.2},
    "northEast": {"latitude": 56.9, "longitude": -74.3},
}
DOWNTOWN = {
    "southWest": {"latitude": 43.63, "longitude": -79.42},
    "northEast": {"latitude": 43.68, "longitude": -79.33},
}


class Probe:
    def __init__(self, client: httpx.Client):
        self.client = client
        self.results = []
        self.schemas = yaml.safe_load(
            (ROOT / "contracts/openapi.yaml").read_text(encoding="utf-8")
        )["components"]["schemas"]

    def record(self, name, ok):
        self.results.append({"check": name, "passed": bool(ok)})

    def call(self, name, method, path, body=None, *, schema, status=200, code=None):
        validator = Draft202012Validator({
            "components": {"schemas": self.schemas},
            "$ref": f"#/components/schemas/{schema}",
        })
        try:
            response = self.client.request(method, path, json=body)
            payload = response.json()
        except (httpx.HTTPError, ValueError):
            self.record(name, False)
            return {}
        ok = response.status_code == status and validator.is_valid(payload)
        if code is not None:
            ok = ok and payload.get("error", {}).get("code") == code
        self.record(name, ok)
        # Do not let an unexpected response masquerade as valid data.
        return payload if ok else {}

    def run(self, origin=None):
        config = self.call("app-config", "GET", "/v1/app-config", schema="AppConfig")
        self.record("school capability", config.get("capabilities", {}).get("schools") == "available"
                    and config.get("schoolClusterThreshold") == 10)
        body = {"bounds": ONTARIO, "zoom": 5, "page": {"limit": 5}}
        schools = self.call("Ontario school search", "POST", "/v1/schools/search",
                            body, schema="SchoolPage")
        self.record("Ontario school count", schools.get("page", {}).get("total") == 4945)
        cursor = schools.get("page", {}).get("nextCursor")
        if cursor:
            second = self.call("school cursor page", "POST", "/v1/schools/search",
                               {**body, "page": {"limit": 5, "cursor": cursor}}, schema="SchoolPage")
            self.record("school pages do not overlap",
                        bool(second.get("items")) and not (
                            {s["id"] for s in schools.get("items", [])}
                            & {s["id"] for s in second.get("items", [])}))
        else:
            self.record("school cursor page", False)
        detail = self.call("school detail", "GET", "/v1/schools/835536", schema="SchoolDetail")
        scores = detail.get("scores", [])
        self.record("EQAO 0-10 scale", bool(scores) and all(
            0 <= s["value"] <= 10 and s["scale"] == "0-10 index" for s in scores))
        boundary = self.call("school boundary", "GET", "/v1/schools/835536/boundary",
                             schema="Boundary")
        self.record("known boundary available", boundary.get("availability") == "available")
        self.call("school listings", "POST", "/v1/schools/835536/listings",
                  {"filters": {"transaction": "sale"}, "page": {"limit": 3}}, schema="ListingPage")
        pending = self.call("pending boundary", "GET", "/v1/schools/000230/boundary",
                            schema="Boundary")
        self.record("pending has no geometry",
                    pending.get("availability") == "pending" and pending.get("geometry") is None)
        self.call("pending school has no radius fallback", "POST", "/v1/schools/000230/listings",
                  {"filters": {"transaction": "sale"}}, schema="ErrorEnvelope",
                  status=503, code="DATA_UNAVAILABLE")
        self.call("unknown school", "GET", "/v1/schools/no-such-school",
                  schema="ErrorEnvelope", status=404, code="NOT_FOUND")
        mapped = self.call("school map", "POST", "/v1/map/schools",
                           {"bounds": DOWNTOWN, "zoom": 12, "page": {"limit": 100}},
                           schema="SchoolMapPage")
        cluster = next((i for i in mapped.get("items", []) if i["kind"] == "cluster"), None)
        if cluster:
            members = self.call("school cluster members", "GET",
                                f"/v1/map/clusters/{cluster['id']}/schools?limit=100",
                                schema="SchoolPage")
            self.record("school cluster count", members.get("page", {}).get("total") == cluster["count"])
        else:
            self.record("school cluster members", False)
        filters = {"transaction": "sale", "near": {"latitude": 43.6, "longitude": -79.4}}
        self.call("school endpoint rejects near", "POST", "/v1/schools/835536/listings",
                  {"filters": filters}, schema="ErrorEnvelope", status=422, code="INVALID_FILTER")
        selection = {"kind": "filters", "filters": {**filters, "schoolId": "835536"}}
        for path in ("/v1/listings/search", "/v1/map/listings"):
            request = {"selection": selection}
            if path == "/v1/map/listings":
                request.update(bounds=DOWNTOWN, zoom=12)
            self.call(f"{path} rejects near+schoolId", "POST", path, request,
                      schema="ErrorEnvelope", status=422, code="INVALID_FILTER")
        if origin:
            response = self.client.options("/v1/listings/search", headers={
                "Origin": origin, "Access-Control-Request-Method": "POST",
                "Access-Control-Request-Headers": "content-type",
            })
            self.record("browser CORS", response.status_code == 200
                        and response.headers.get("access-control-allow-origin") == origin)

    def audit_listings(self):
        """Count public sale/Active coordinates, excluding declared fixtures."""
        counts = {"public": 0, "locked": 0, "fixtures": 0, "real": 0,
                  "real_with_coordinates": 0, "unknown_source": 0}
        cursor = None
        seen = set()
        for _ in range(100):
            page = {"limit": 100}
            if cursor:
                page["cursor"] = cursor
            payload = self.call("listing audit page", "POST", "/v1/listings/search", {
                "selection": {"kind": "filters", "filters": {"transaction": "sale", "statuses": ["Active"]}},
                "page": page,
            }, schema="ListingPage")
            if not payload:
                break
            for item in payload["items"]:
                if item["access"] != "public":
                    counts["locked"] += 1
                    continue
                counts["public"] += 1
                provider = item["source"].get("provider") or ""
                if "fixture" in provider.casefold():
                    counts["fixtures"] += 1
                elif provider == "PropTx":
                    counts["real"] += 1
                    counts["real_with_coordinates"] += int(item["location"] is not None)
                else:
                    counts["unknown_source"] += 1
            if not payload["page"]["hasMore"]:
                return {**counts, "complete": True,
                        "real_listing_map_ready": counts["real_with_coordinates"] > 0}
            cursor = payload["page"]["nextCursor"]
            if cursor in seen:
                break
            seen.add(cursor)
        self.record("listing audit completed", False)
        return {**counts, "complete": False, "real_listing_map_ready": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-url", required=True, help="Explicit test API URL; no default data source")
    parser.add_argument("--origin", help="Exact browser origin for CORS preflight")
    parser.add_argument("--audit-listings", action="store_true")
    args = parser.parse_args()
    try:
        with httpx.Client(base_url=args.base_url.rstrip("/"), timeout=60, trust_env=False) as client:
            probe = Probe(client)
            probe.run(args.origin)
            audit = probe.audit_listings() if args.audit_listings else None
    except httpx.HTTPError:
        print(json.dumps({"error": "test API connection failed"}))
        return 1
    passed = sum(r["passed"] for r in probe.results)
    print(json.dumps({"passed": passed, "total": len(probe.results),
                      "checks": probe.results, "sale_active_listing_audit": audit,
                      "agent": "not called; requires configured model",
                      "ui": "not verified"}, indent=2))
    return 0 if passed == len(probe.results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
