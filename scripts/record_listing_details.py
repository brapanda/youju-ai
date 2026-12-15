"""Record anonymous 5011 responses beside their linked AMP snapshots in the test DB."""
import json
import sys
from datetime import datetime, timezone

import httpx
from sqlalchemy import select

from app.core.config import get_settings
from app.core.db import SessionLocal
from app.models.domain import Listing, PropertyRoom, ProviderRawRecord, Source
from app.schemas.generated import AmpPropertyDetail, AmpRoomDetail, ListingDetail
from app.services.listing_service import TOUR_URL_FIELDS, tour_link
from scripts.audit_property_fields import value_state
from scripts.seed_test_fixtures import require_test_database


def snapshot(session, listing, resource, key, digest):
    if digest is None:
        return None
    return session.scalar(select(ProviderRawRecord.payload).where(
        ProviderRawRecord.listing_id == listing.id, ProviderRawRecord.source_id == listing.source_id,
        ProviderRawRecord.resource_name == resource, ProviderRawRecord.external_key == key,
        ProviderRawRecord.checksum_sha256 == digest,
    ))


def compare(resource, fields, raw, api):
    rows = {}
    for field in fields:
        hidden = field == "PublicRemarks" and not get_settings().amp_public_remarks_allowed
        if hidden and api is not None and api.get(field) is not None:
            raise SystemExit("5011 remarks policy differs from audit configuration; no report written")
        if field in TOUR_URL_FIELDS and raw and raw.get(field) and tour_link(raw[field]) is None:
            hidden = True
            if api and api.get(field):
                raise SystemExit("unexpected tour URL in 5011 response; no report written")
        state = "no-linked-snapshot" if raw is None else value_state(raw, field)
        rows[field] = entry = {"ampField": f"{resource}.{field}", "ampState": state}
        if not hidden and raw is not None and field in raw:
            entry["ampValue"] = raw[field]
        if api is not None and field in api:
            entry["apiValue"] = api[field]
        if hidden:
            entry["comparison"] = "withheld"
        elif raw is None:
            entry["comparison"] = "unverified"
        elif api is None or field not in api:
            value = raw.get(field)
            omitted = value is None or value == [] or (isinstance(value, str) and not value.strip())
            entry["comparison"] = "omitted-empty" if omitted else "mismatch"
        else:
            entry["comparison"] = "match" if raw.get(field) == api[field] else "mismatch"
    return rows


def capture(session, http, listing):
    path = f"/v1/listings/{listing.id}"
    response = http.get(path)
    response.raise_for_status()
    body = response.json()
    ListingDetail.model_validate(body)
    record = {"path": path, "status": response.status_code, "response": body}
    if body.get("id") != str(listing.id):
        raise SystemExit("listing identity mismatch")
    if listing.access_locked or body.get("access") == "locked":
        if body != {"id": str(listing.id), "access": "locked"}:
            raise SystemExit("locked shape mismatch; no report written")
        return record
    if not isinstance(body.get("rooms"), list):
        raise SystemExit("5011 does not serve the expanded detail contract; restart the test API")
    raw = snapshot(session, listing, "Property", listing.external_listing_id,
                   listing.normalized_payload.get("propertySnapshot"))
    record["ampPropertyComparison"] = compare("Property", AmpPropertyDetail.model_fields, raw, body.get("ampProperty"))
    linked_rooms = {r.room_key: r for r in session.scalars(select(PropertyRoom).where(
        PropertyRoom.source_id == listing.source_id, PropertyRoom.listing_id == listing.id,
        PropertyRoom.listing_key == listing.external_listing_id, PropertyRoom.room_status == "Active",
    ))}
    if sorted(room["RoomKey"] for room in body["rooms"]) != sorted(linked_rooms):
        raise SystemExit("active room keys differ from the response; repeat after sync")
    record["roomComparisons"] = {}
    for room in body["rooms"]:
        key = room["RoomKey"]
        raw = snapshot(session, listing, "PropertyRooms", key, linked_rooms[key].attributes.get("roomSnapshot"))
        record["roomComparisons"][key] = compare("PropertyRooms", AmpRoomDetail.model_fields, raw, room)
    return record


def main():
    if get_settings().database_name != "youju_ai_test":
        raise SystemExit("requires the isolated youju_ai_test database")
    with SessionLocal() as session, httpx.Client(base_url="http://127.0.0.1:5011", trust_env=False) as http:
        require_test_database(session)
        query = select(Listing).join(Source).where(Source.code == "proptx-on").order_by(Listing.id)
        public = Listing.access_locked.is_(False)
        has_rooms = select(PropertyRoom.id).where(
            PropertyRoom.listing_id == Listing.id, PropertyRoom.source_id == Listing.source_id,
            PropertyRoom.room_status == "Active",
        ).exists()
        cases = {
            "saleClosed": (public, Listing.listing_type == "sale", Listing.close_price.is_not(None)),
            "rentClosed": (public, Listing.listing_type == "rent", Listing.close_price.is_not(None)),
            "noClosePrice": (public, Listing.close_price.is_(None)),
            "withRooms": (public, has_rooms),
            "locked": (Listing.access_locked.is_(True),),
        }
        report = {"capturedAt": datetime.now(timezone.utc).isoformat(), "cases": {}}
        for label, conditions in cases.items():
            listing = session.scalar(query.where(*conditions).limit(1))
            report["cases"][label] = capture(session, http, listing) if listing else {"state": "no-sample"}
        json.dump(report, sys.stdout, ensure_ascii=False, indent=2)
        print()


if __name__ == "__main__":
    main()
