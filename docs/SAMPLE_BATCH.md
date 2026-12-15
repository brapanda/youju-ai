# Bounded AMP sample export (Markham / Toronto)

This is an explicit data-build job for the **isolated test database**. It is not
an API operation and does not touch the production database, the .NET API,
MySQL, nginx, systemd units, or the legacy `house/{MLS}/` image tree.

## What it does

1. Applies additive migrations to `youju_ai_test`.
2. Probes which AMP `$filter` forms the provider accepts for
   `City eq 'Markham'` / `City eq 'Toronto'`.
3. Syncs up to `--listing-limit` properties (default 2,000) covering every
   `StandardStatus` AMP returns. Unknown statuses are stored verbatim and the
   contract `status` field is omitted for them because it is optional.
4. Fetches Media metadata for those listing keys and creates deterministic
   sharded paths for photo media only. PDFs, documents, and videos stay
   metadata-only and do not consume the image budget.
5. Queues and downloads up to `--images-per-listing` images per listing
   (default 10) and `--max-images` total (default 20,000), respecting a byte
   budget (default 30 GB) and a free-disk reserve.
6. Writes progress counters to `/tmp/opencode/youju-sample-status.json` and
   `/tmp/opencode/codex-handoff/sample-batch-status.json`.

The provider token is read from the root-owned production env and used only in
memory for read-only AMP requests. It is never written to the test env, the
database, the status file, or stdout.

## Run

```bash
cd /home/dell/youju-ai-backend-dev
./download_sample_batch.sh
```

Or double-click `download-sample-batch.desktop`.

Smaller first run:

```bash
./download_sample_batch.sh --listing-limit 200 --images-per-listing 5 --max-images 1000
```

Probe only, no writes:

```bash
./deploy/run_sample_sync.sh scripts/download_sample_batch.py --probe-only
```

Reruns are resumable. The script counts listings already present in the test
database, downloads only the remaining target, and uses independent
`sample:gta:v1:*` cursors. If a run stops on a transient provider or disk error,
fix the cause and rerun the same command; already-synced listings, media, and
images are reused instead of duplicated.

## After it finishes

Restart the test API so the `/media` static mount and photo gate are active:

```bash
cd /home/dell/youju-ai-backend-dev
./restart_test_api_lan.sh
```

Then from Windows/Codex:

```text
API:    http://10.0.0.82:5011
Media:  https://10.0.0.82:5443/media/...
CA:     http://10.0.0.82:8123/youju-test-ca.crt
Docs:   http://10.0.0.82:8123/api-docs.html
Status: http://10.0.0.82:8123/sample-batch-status.json
```

`photos[].url` points at `https://10.0.0.82:5443/media/...`,
served by the separate test-only HTTPS media server so the URL matches the
contract's `^https://` pattern. The server is started/restarted automatically
by `restart_test_api_lan.sh`. See `CODEX_HANDOFF.md` for Windows CA setup.

## Safety gates

- The script refuses any database whose name does not end in `_test`, and
  refuses the production database URL.
- The test API still has no `PROPTX_API_KEY`.
- Production keeps `IMAGE_PUBLIC_BASE_URL` empty and
  `IMAGE_EXPOSE_PENDING_LICENSE=false`, so provider image URLs and pending
  licence files are never serialized.
- Images are stored with `license_status=pending-review`; the test service is
  the only place they are exposed. Do not treat them as licensed for public
  production use.
- Unknown `TransactionType` values are still skipped because the contract
  requires `transaction` (`sale`/`rent`). Unknown category/status values are
  retained internally and omitted from optional contract fields rather than
  guessed.

## Verification

### Property and Lookup completeness (existing sample)

Run `./refresh_sample_properties.sh` from the project directory. It checks
the actual database is `youju_ai_test`, applies revision `0004_property_facts`,
audits the existing rows, fetches the authorized Property entities for those
same Toronto/Markham keys and the complete paginated Lookup feed, and audits
again. It does not redownload images, modify the OpenAPI contract, or advance
replication cursors. The schema migration alone does not correct old prices.
The fetch commits Property batches separately; rerun after an interruption.
Missing provider keys and stale/unmappable rows are reported, not deleted.

The before/after reports are `/tmp/opencode/youju-property-before.json` and
`/tmp/opencode/youju-property-after.json`. They contain counts, not records.
Check `counts.linked_current_snapshot` against `counts.sample_listings`,
`metadata_fields`, `missing_lookup_names`, `lookup_value_mismatches`,
`typed_column_mismatches` and `parking_mismatches`. For every metadata field,
`fields` distinguishes absent keys, explicit nulls, empty values, numeric zero
and other populated values (missing count category = 0). `by_transaction_status`
breaks out the key fields for sale/closed and rental/closed separately. A
metadata definition or a value in a lookup table does not mean this feed
returns that key or that any particular listing has a value.

The private raw table retains exactly what AMP returned, including arrays;
the public API does not serialize it. `price` is `ListPrice`, `close_price`
is `ClosePrice`, `close_date` is `CloseDate`. No status implies a price.
`living_area_range`/`living_area_units` are distinct from `building_area_total`/
`building_area_units`. `city_region` is the provider's text, not a canonical
community ID. `approximate_age` is not a year of construction. The existing
currency default is not evidence of a per-record currency. This audit covers
Property and Lookup; it does not claim full field coverage of other resources.

Read-only counts:

```bash
./deploy/run_python_test.sh scripts/verify_sample_db.py
```

Contract endpoints (no provider token needed by the test API):

```bash
curl -s http://127.0.0.1:5011/v1/app-config | head
curl -s http://127.0.0.1:5011/v1/listing-options | head
curl -s -X POST 'http://127.0.0.1:5011/v1/listings/search?limit=5' \
  -H 'Content-Type: application/json' \
  -d '{"selection":{"kind":"filters","filters":{"transaction":"sale"}}}'
```

## Relationship to Codex

Codex can read the contract, the generated HTML docs, and the status JSON over
HTTP. It cannot run root-owned scripts or read `/etc/youju-ai/*`; the one-click
script still requires the user to enter their own sudo password. Codex and this
session can share files and status artifacts, but neither can call the other
directly.
