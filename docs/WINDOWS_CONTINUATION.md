# Backend source handoff for Windows / Codex / Claude

## Repository layout

- Repository: `https://github.com/brapanda/youju-ai.git`.
- This standalone backend source is on the independent `backend` branch.
- Flutter stays on `codex/youju-api-integration` in a separate directory.
- Default Windows directory: `%USERPROFILE%\Documents\ChatGPT\YoujuAiBackend`.
- The original Ubuntu source at `/home/dell/youju-ai-backend-dev` was not
  replaced, reinitialized or deployed by this handoff.
- This is the first Git snapshot of that previously unversioned backend
  directory, not a claim to preserve an existing backend Git history.
- Start with this file; older `STATUS.md` entries describe historical milestones
  and do not supersede the current integration status below.

## Current code and validation

- FastAPI, SQLAlchemy, PostgreSQL/PostGIS; Python 3.12.
- Source includes migrations through `0009_schools`, school search/details/
  boundary/map/cluster/listing endpoints, contract error envelopes and filter
  validation, and empty exact-ID SQL fix using SQLAlchemy `false()`.
- `pytest -q`: **124 passed, 1 skipped** on Ubuntu at handoff time.
- Live test API school/contract/CORS checks: **29/29 passed**.
- Contract: `contracts/openapi.yaml`, integration `1.5.0-draft`,
  SHA256 `e3995918dc7691ee694c70893d2b0dec0135cdeb144f97c5c5db64caf43216e6`.
- Frontend contract has the same bytes. Do not invent routes or change this
  contract just to make a client test pass.
- Unit tests do not establish production deployment or real account readiness.

## Continue frontend work without moving the database

The existing isolated test API remains on Ubuntu:

- LAN: `http://192.168.50.166:5011`.
- Across the previously configured upstream router, possibly
  `http://10.0.0.82:5011`; verify actual reachability from Windows.
- Allowed browser origins include localhost/127.0.0.1 port 3000.
- Production 5010 and legacy .NET/MySQL services are not part of this update.

No database dump, `.env`, real account, provider/model secret, private TLS key,
image storage or restricted boundary research coordinates are included.
Do not run Linux deploy/sudo wrappers as Windows commands.
Do not run migrations, enable provider sync, call a model or restart any server
merely to begin frontend editing.

Optional source-only Windows tests, using a separately configured Python 3.12:

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m pytest -q
```

These commands create a new local virtualenv; they do not configure PostGIS or
copy Ubuntu credentials. Environment examples contain placeholders only.

## Blockers and data acceptance

- Last actual Agent readiness check reported missing model configuration 503;
  no model call was made for this handoff. Debug fixtures are not real Agent
  service/authentication.
- Sale/Active audit: 648 real AMP public records, all without coordinates;
  1 separate public synthetic fixture and 3 locked records. Do not use the
  fixture to accept real-listing maps/clustering.
- School data: 4,945 schools, self-computed EQAO 0–10, thresholds 10 schools /
  20 listings. Missing boundaries must not suppress school scores.
- Current API audit: 2,317 unflagged, 2,575 pending, 50 association-review,
  3 invalid geometry. This audit was not changed by research downloads.
- 51 research: 922 missing-target schools have valid-geometry candidates
  (66 need some group review), 1,030 groups. Not imported and no current
  effective school year established.
- crea_new zero-padding relink: 57 extra TDSB historical candidates / 64 groups,
  all matching address and school phone; one point-coverage warning.
- TDSB 517 pending targets: 408 old-DB candidates, 393 API candidates,
  433 deduplicated union, 84 without a passing candidate in either source.
- The source circa 2021 date is a user estimate; modern API accessibility
  does not establish freshness. No radius/fake polygon substitutes.
- Research source snapshots and phone reports remain in Ubuntu internal
  `/tmp/opencode/boundary-research/crea-new-relink-study/`, not this branch.

Empty exact-ID code is included here, but do not assume the current test API
process has reloaded it. A restart requires the server operator's approval.
No model/provider keys, legacy MySQL connection or high-privilege identity
should be copied into a Windows agent configuration.
