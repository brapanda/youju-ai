"""Deterministic synthetic AMP Property rows for guest Agent exercises."""
from collections.abc import Iterator
from datetime import date, timedelta


def properties() -> Iterator[dict]:
    # Two clusters in Toronto, one outside. Coordinates describe test points,
    # not the location of any real property or school.
    clusters = [
        ("Toronto", "Test Harbour", 43.6500, -79.3800),
        ("Toronto", "Test North", 43.7400, -79.4100),
        ("Markham", "Test East", 43.8550, -79.3350),
    ]
    for cluster, (city, community, lat, lon) in enumerate(clusters, start=1):
        for index in range(1, 25):
            number = 100 * cluster + index
            lease = 15 <= index <= 22
            closed = 9 <= index <= 14 or 19 <= index <= 22
            detached = index in (6, 7, 14, 18, 22)
            asking = 2100 + 50 * index if lease else 595000 + 15000 * index
            row = {
                "ListingKey": f"TEST-AGENT-{number}",
                "ListingId": f"TEST-AGENT-{number}",
                "StandardStatus": "Closed" if closed else "Active",
                "TransactionType": "For Lease" if lease else "For Sale",
                "PropertyType": "Residential Freehold" if detached else "Residential Condo & Other",
                "PropertySubType": "Detached" if detached else "Condo Apartment",
                "StreetNumber": str(number), "StreetName": "Agent Fixture", "StreetSuffix": "Lane",
                "City": city, "CityRegion": community, "ListPrice": asking,
                "BedroomsTotal": 3 if detached else 2,
                "BathroomsTotalInteger": 2 if detached else 1,
                "Latitude": round(lat + index * 0.0002, 6),
                "Longitude": round(lon + index * 0.0001, 6),
                "PublicRemarks": "Synthetic Agent test property. 仅用于联调，不是真实房源。",
                "InternetEntireListingDisplayYN": index != 24,
                "ListingContractDate": "2026-01-01",
                "ModificationTimestamp": "2026-03-01T12:00:00Z",
            }
            if closed:
                row["CloseDate"] = (date(2026, 2, 1) + timedelta(days=index)).isoformat()
                # Include a missing close price; never backfill it from ListPrice.
                if index != 11:
                    row["ClosePrice"] = asking - (50 if lease else 10000)
            if index == 8:
                row["StandardStatus"] = "Cancelled"
            if index == 23:
                row.pop("Latitude")
                row.pop("Longitude")
            yield row

    # A fixed two-month panel away from the original nearby-search fixtures.
    # Same type, beds and number of closes; one gain and two different declines.
    for group, (region, change) in enumerate([
        ("Test Ridge", 60000), ("Test Park", -12000), ("Test Grove", -36000),
    ]):
        for month in (10, 11):
            for sample in range(3):
                number = 400 + group * 20 + (month - 10) * 3 + sample
                price = 590000 + sample * 10000 + (change if month == 11 else 0)
                yield {
                    "ListingKey": f"TEST-AGENT-{number}", "ListingId": f"TEST-AGENT-{number}",
                    "City": "Toronto", "CityRegion": region,
                    "StreetNumber": str(number), "StreetName": "Fixture Trend", "StreetSuffix": "Lane",
                    "Latitude": 43.78 + group * .01, "Longitude": -79.24,
                    "PropertyType": "Residential Condo & Other", "PropertySubType": "Condo Apartment",
                    "BedroomsTotal": 2, "BathroomsTotalInteger": 1,
                    "TransactionType": "For Sale", "StandardStatus": "Closed",
                    "ListPrice": price + 25000, "ClosePrice": price,
                    "CloseDate": f"2026-{month}-{10 + sample}",
                    "ModificationTimestamp": f"2026-{month}-20T12:00:00Z",
                    "PublicRemarks": "Synthetic price-trend panel; not a real property.",
                }

    # Dense central group plus three satellites in the default Toronto viewport.
    # All match the default active-sale Freehold selection, not only a broad query.
    for group, (lat, lon) in enumerate([(43.6532, -79.3832), (43.695, -79.435),
                                        (43.622, -79.482), (43.675, -79.313)]):
        for i in range(36):
            n = 36 * group + i
            yield {
                "ListingKey": f"TEST-MAP-{n:03d}", "ListingId": f"TEST-MAP-{n:03d}",
                "StandardStatus": "Active", "TransactionType": "For Sale",
                "PropertyType": "Residential Freehold", "PropertySubType": "Detached",
                "City": "Toronto", "CityRegion": f"Fixture Map {group + 1}",
                "StreetNumber": str(1000 + n), "StreetName": "Map Fixture", "StreetSuffix": "Lane",
                "Latitude": round(lat + (i // 6 - 2.5) * .0009, 6),
                "Longitude": round(lon + (i % 6 - 2.5) * .0012, 6),
                "BedroomsTotal": i % 7, "BathroomsTotalInteger": 1 + (i // 3) % 6,
                "ParkingTotal": (i // 4 + group) % 7, "ListPrice": 550000 + 7500 * n,
                "PublicRemarks": "Synthetic map and open-house filter fixture.",
            }
