# Confirmed API contract version

This is the only API contract used by the frontend and backend.

- Repository: https://github.com/brapanda/youju-ai
- Branch: `codex/youju-ui-preview`
- Upstream base commit: `04b9bb0752564e60cc0dbad7baf04abab0069505`
- Path: `contracts/openapi.yaml`
- OpenAPI: `3.1.0`
- Local integration version: `1.5.0-draft`
- SHA256: `e3995918dc7691ee694c70893d2b0dec0135cdeb144f97c5c5db64caf43216e6`

Map filter extension: `bedroomCounts`, `openHouse` and `minParkingSpaces` (AMP ParkingTotal).

Public listing cards additionally expose separate above-grade and below-grade bedroom counts.
It is distributed in the local integration handoff, not published to the
upstream commit above (whose original draft SHA256 is `81a7680ed71d813612d1f75adb45c422b9fbd5bc5df2a952a1a521cfe15716e3`).
If the contract changes, update this record, regenerate `app/schemas/generated.py`,
and re-run contract response validation tests.
