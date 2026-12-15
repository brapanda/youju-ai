# Youju AI Backend (new FastAPI service)

This is the new, independent Python backend. It does not replace, stop, or
modify the existing .NET API, MySQL, image directories, or frontend branches.

## Status

- PostgreSQL/PostGIS schema and non-destructive bootstrap: implemented.
- Additive `0002_proptx_resources` migration: normalized RESO resources (Media,
  Rooms, OpenHouse, History, Member, Office, Lookup, Queue, raw records, field
  metadata, sync cursors) so `listings` stays thin.
- Vendored GitHub contract + generated request/response models: implemented.
- All 32 contract operations are routed; unknown/unconfirmed capabilities return
  the contract's 501/503/409 envelopes instead of demo data.
- Destructive legacy migration/image movement: not started; requires a separate
  explicit plan and confirmation.

## Layout

- `app/api/routes/`: HTTP routers (operation IDs match the contract).
- `app/api/errors.py`: single contract error envelope.
- `app/api/pagination.py`: opaque, query-bound cursors and `PageInfo`.
- `app/services/`: business policy and response-model mapping.
- `app/repositories/`: database access; listing queries select only public fields.
- `app/models/`: SQLAlchemy resource models for the new database only.
- `app/schemas/generated.py`: generated from `contracts/openapi.yaml`; do not edit.
- `worker/`: independent sync and image-download worker.
- `migrations/`: Alembic migrations for the new database only.
- `deploy/`: systemd/nginx templates and sudo wrappers for root-owned env files.
- `contracts/`: shared integration contract and its upstream base/version record.

## API documentation

The running API intentionally keeps `/docs`, `/redoc`, and `/openapi.json`
disabled. `contracts/openapi.yaml` is the only contract; FastAPI's generated
schema must never be mistaken for it.

- Raw contract (source of truth): `contracts/openapi.yaml`
- Offline browsable reference: `docs/api-docs.html`
- Rebuild after a contract change: `./scripts/build_api_docs.sh`
- Open it: `./view-api-docs.sh` or double-click `view-api-docs.desktop`

The same self-contained HTML is included in the Codex handoff zip and is served
by `./share_codex_files.sh` at `http://<host>:8123/api-docs.html`.

## Bounded Markham / Toronto sample

`./download_sample_batch.sh` exports a bounded real-data sample into the
isolated test database: up to 2,000 listings from Markham/Toronto, all AMP
statuses, Media metadata, and up to 20,000 downloaded images (30 GB cap).

- Writes only to `youju_ai_test` and the test image store.
- Uses the root-owned token read-only; never writes it to the test env or DB.
- Unknown statuses are retained without guessing contract enums.
- Test API photo URLs are served from `/media`; production stays disabled.
- Progress is written to `/tmp/opencode/youju-sample-status.json` and exposed
  as `http://10.0.0.82:8123/sample-batch-status.json` by the handoff server.

See `docs/SAMPLE_BATCH.md` for flags, safety gates, and verification.

## Local setup

```bash
python3.12 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env  # fill local values; never commit .env
```

Database bootstrap requires sudo; see `deploy/bootstrap_postgres.sh`.

```bash
python scripts/validate_contract.py
python scripts/generate_schemas.py
alembic upgrade head        # or ./deploy/run_alembic.sh upgrade head
pytest -q
uvicorn app.main:app --host 127.0.0.1 --port 5010
python -m worker.main
```

## Providing the AMP/PropTx token safely

The AMP token is shown only once. **Do not paste it into chat, GitHub, logs,
or commit it.** The endpoint `https://query.ampre.ca/odata/` is public from
the docs; only `PROPTX_API_KEY` is secret.

From the project directory, on the server:

```bash
read -rsp 'PROPTX_API_KEY: ' SECRET; echo
printf '%s' "$SECRET" | ./deploy/set_env_secret.sh PROPTX_API_KEY
unset SECRET
./deploy/run_python.sh scripts/verify_proptx.py

# Save OData $metadata for field mapping; never writes the token.
./deploy/run_python.sh scripts/fetch_proptx_metadata.py

# Save referenced Lookup dictionaries for status/property/media mapping.
./deploy/run_python.sh scripts/fetch_proptx_lookups.py
```

`set_env_secret.sh` reads the value from stdin (not argv), writes atomically to
`/etc/youju-ai/youju.env` with mode `0600`, and never prints the value. Do not
enable shell tracing (`set -x`) while doing this. If the token is lost,
regenerate it in AMP; it cannot be recovered from the docs.

## Complete PropTx/AMP Lookup coverage

`fetch_proptx_lookups.py` now discovers every `LookupName` referenced by
`$metadata` instead of using a static 15-name allowlist. Run it again after
refreshing metadata:

```bash
./deploy/run_python.sh scripts/fetch_proptx_metadata.py
./deploy/run_python.sh scripts/fetch_proptx_lookups.py
```

Expect `lookup_name_filter_count=158` from the current metadata and a higher
`lookup_count`. Missing values are reported in `lookupNamesMissing`; do not
guess them. Regenerate the dictionary from the local JSON files (not
`--from-db`, which only sees values already synced):

```bash
.venv/bin/python scripts/generate_proptx_docs.py \
  --metadata /tmp/opencode/proptx_metadata.json \
  --lookups /tmp/opencode/proptx_lookups.json \
  --out docs/proptx
```

Inspect `docs/proptx/README.md` and `docs/proptx/lookup-coverage.md`. Values
still marked `missing` are unresolved, not inferred.

## PropTx/AMP sync (normalized, opt-in)

The adapter uses the fetched `$metadata` for field names and the fetched Lookup
dictionaries for allowed values. It writes raw objects to `provider_raw_records`
and typed sub-resources to their own tables; it never dumps RESO objects into
`listings`. Incremental replication uses
`ModificationTimestamp + ListingKey` and follows `@odata.nextLink` verbatim.

Before the first sync, apply the additive schema and verify it:

```bash
./deploy/run_alembic.sh upgrade head
./deploy/run_python.sh scripts/verify_db.py
# expect alembic_revision=0002_proptx_resources, table_count=36, missing_tables=[]
```

The provider endpoint is gated by a controlled allowlist and a ModuleConfig row.
Nothing is synced until both are explicitly enabled:

```bash
./deploy/run_python.sh scripts/enable_proptx_source.py --enable
./deploy/run_python.sh scripts/sync_proptx.py --resources Property --batch-size 100 --max-batches 1
```

`sync_proptx.py` prints only counters and never prints the token, headers, or
listing payloads. Unmapped status/transaction/category values are skipped and
counted in `skipped_unmapped`, never guessed. Confirmed `Active Under Contract`
stays `Active` in contract status and keeps `underContract/offerReceived` flags
in internal payload. Backfill older history with a separate cursor; it does not change the live
incremental cursor and can be resumed by repeating the command:

```bash
./deploy/run_python.sh scripts/sync_proptx.py \
  --resources Property,Media,PropertyRooms,OpenHouse,Office,Lookup \
  --batch-size 100 --max-batches 20 --backfill
```

Verify the normalized result at any time (read-only, no token printed):

```bash
./deploy/run_python.sh scripts/verify_proptx_sync.py
```

To stop syncing without deleting
data:

```bash
./deploy/run_python.sh scripts/enable_proptx_source.py --disable
```

## Isolated test database (frontend integration)

The test database is separate from `youju_ai` and from all legacy data. It
never receives `PROPTX_API_KEY`; `APP_ENV=test`, `TEST_FIXTURES_ENABLED=true`,
and a `*_test` database name are required before any fixture can be written.
The wrappers use `env -i` so production credentials cannot be inherited.

Run these yourself; the agent cannot use `sudo` non-interactively:

```bash
# 1. Create youju_ai_test / youju_ai_test and root-owned 0600 test env.
./deploy/bootstrap_test_postgres.sh

# 2. Apply migrations to the test database only.
./deploy/run_alembic_test.sh upgrade head
./deploy/run_python_test.sh scripts/verify_db.py

# 3. Seed controlled fixtures. Dictionary values come from local schema JSON;
#    sample listings are synthetic and marked test-only-fixture.
./deploy/run_python_test.sh scripts/seed_test_fixtures.py \
  --metadata /tmp/opencode/proptx_metadata.json \
  --lookups /tmp/opencode/proptx_lookups.json
./deploy/run_python_test.sh scripts/verify_test_db.py

# 4. Start the test API on http://127.0.0.1:5011 (production 5010 untouched).
./deploy/run_api_test.sh
```

### Ontario schools (test-only)

Migration `0009_schools` adds `schools` and `school_boundaries`. The import is
guarded by the same `*_test` database checks and can be re-run safely:

```bash
# One command (prompts for your sudo password):
./deploy/run_school_data_test.sh

# Or step by step:
./deploy/run_alembic_test.sh upgrade head
./deploy/run_python_test.sh scripts/import_school_data.py \
  --dataset-dir /tmp/opencode/school-data
./deploy/run_python_test.sh scripts/verify_school_data.py
```

The verified package has 4,945 schools, 4,498 EQAO composite ratings (0–10
index, two decimals), and 3,282 board-published attendance polygons (35 boards,
about 49.6% school coverage).
`/v1/app-config` reports `schoolClusterThreshold` and
`capabilities.schools=available` only after the directory is imported; without
the tables it stays `null`/`pending`. School ranks are computed by Youju from
EQAO results, not Fraser Institute rankings.

`/v1/schools/search`, `/v1/schools/{id}`, `/v1/map/schools`, and
`/v1/map/clusters/{id}/schools` read the imported directory.
`/v1/schools/{id}/boundary` returns `pending` when that school has no published
polygon, and `/v1/schools/{id}/listings` returns 503 rather than substituting a
radius. Boundary coverage is partial and board source terms vary; treat the
polygons as internal test/evaluation data until each board licence is confirmed.

Read-only HTTP verification (no sudo, provider token, or AI/model call):

```bash
.venv/bin/python scripts/verify_school_api.py \
  --base-url http://127.0.0.1:5011 \
  --origin http://localhost:3000 --audit-listings
```

This checks the current school delivery, cursor paging, real boundaries,
0–10 scores, error envelopes, geographic-filter conflicts, and CORS. The
optional listing audit reports sale/Active coordinate coverage separately,
excluding declared fixture sources. Contract checks passing is **not** UI or
real-listing clustering acceptance. Missing AMP coordinates must remain
unknown; do not replace them with city/school centroids or fixture points.

The image-link migration (`0003_image_links`) and test-only image files can be
refreshed in one step:

```bash
./update_test_images.sh
```

This writes only to `IMAGE_STORAGE_ROOT` under a test path, creates no AMP
download, and keeps API `photos=[]`. The sharded layout and legacy integration
rules are documented in `docs/IMAGE_STORAGE_DESIGN.md`.

To skip listing samples and seed only metadata/lookups, add
`--skip-listings`. `--skip-dictionary` is the inverse. The seed script refuses
to overwrite any row not marked `test-only-fixture`, creates no provider
allowlist row, and explicitly keeps live PropTx sync disabled.

For Codex frontend integration: generate the client/types from
`contracts/openapi.yaml`, use `http://127.0.0.1:5011` as the API base URL, and
keep CORS limited to the origins configured in `/etc/youju-ai/youju-test.env`.
The frontend must not call PropTx/AMP directly. `listing-options.propertyTypes`
uses contract `DictionaryEntry.label` (`LocalizedText`), not a `name` field.
Photos stay empty until image licensing is confirmed.

## Contract policy

`contracts/openapi.yaml` from the GitHub project is the only API contract.
FastAPI docs/OpenAPI are disabled so generated schema details cannot be mistaken
for a different contract version. Do not hand-edit generated schemas or invent
fields, paths, or error formats.

The upstream base is `04b9bb0752564e60cc0dbad7baf04abab0069505`.
The local 5011 integration draft extends listing detail; its version and digest
are in `contracts/CONTRACT_VERSION.md`. The upstream branch has not been updated.
