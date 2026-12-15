from types import SimpleNamespace

from fastapi.testclient import TestClient

from app.api.deps import current_subject
from app.main import app
from app.services import listing_service as service


def test_public_detail_response_and_locked_short_circuit(monkeypatch):
    listing = SimpleNamespace(
        id="sample-id", listing_type="sale", access_locked=False, status="sold",
        price=None, normalized_payload={}, address_line=None, bedrooms=2, bathrooms=1,
        latitude=0, longitude=-79, source_url=None, updated_at=None,
    )
    source = SimpleNamespace(code="proptx-on", provider="PropTx")
    settings = SimpleNamespace(test_fixtures_allowed=True, amp_public_remarks_allowed=False)
    monkeypatch.setattr(service, "get_settings", lambda: settings)
    monkeypatch.setattr(service.listing_repository, "by_id", lambda *_: (listing, source))
    monkeypatch.setattr(service.listing_repository, "downloaded_assets_for_listing", lambda *_: [])
    reads = []

    def fields(session, listing, *, allow_remarks):
        reads.append(listing.id)
        return {"ParkingSpaces": 0, "AssociationAmenities": [], "LinkYN": False, "GarageParkingSpaces": "2",
                 "Zoning": " ", "City": "Markham",
                "VirtualTourFlagYN": False, "VirtualTourURLBranded2": "https://example.invalid/tour?x=2",
                "VirtualTourURLBranded": "javascript:void(0)", "VirtualTourURLUnbranded": "https:///",
                "VirtualTourURLUnbranded2": "https://private@example.invalid/path",
                "ParkingFeatures": ["Private"], "ParkingType1": "Owned", "ParkingType2": None,
                "PublicRemarks": "approved sample" if allow_remarks else None}

    monkeypatch.setattr(service.listing_repository, "amp_detail_fields", fields)
    monkeypatch.setattr(service.listing_repository, "rooms_for_detail", lambda *_: [{"RoomKey": "R1"}])
    with TestClient(app) as client:
        details = client.get("/v1/listings/sample-id").json()
        assert details["access"] == "public"
        assert details["ampProperty"] == {
            "ParkingSpaces": 0, "GarageParkingSpaces": "2", "City": "Markham", "LinkYN": False,
            "VirtualTourFlagYN": False, "VirtualTourURLBranded2": "https://example.invalid/tour?x=2",
            "ParkingType1": "Owned", "ParkingFeatures": ["Private"],
        }
        assert details["rooms"] == [{"RoomKey": "R1"}]
        assert details["location"] == {"latitude": 0, "longitude": -79}
        assert client.get("/v1/listings/sample-id", headers={"Authorization": "Bearer invalid"}).status_code == 401
        app.dependency_overrides[current_subject] = lambda: "test-only-fixture"
        try:
            signed_in = client.get("/v1/listings/sample-id").json()
            assert signed_in["ampProperty"]["PublicRemarks"] == "approved sample"
            listing.access_locked = True
            assert client.get("/v1/listings/sample-id").json() == {"id": "sample-id", "access": "locked"}
            listing.access_locked = False
        finally:
            del app.dependency_overrides[current_subject]
        settings.amp_public_remarks_allowed = True
        assert client.get("/v1/listings/sample-id").json()["ampProperty"]["PublicRemarks"] == "approved sample"
        listing.access_locked = True
        assert client.get("/v1/listings/sample-id").json() == {"id": "sample-id", "access": "locked"}
        assert reads == ["sample-id"] * 3
