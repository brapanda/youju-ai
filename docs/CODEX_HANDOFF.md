# Codex frontend integration handoff

## Source of truth

- Read `contracts/openapi.yaml`. It is the only API contract.
- Do not infer paths, fields, enums, or error shapes from examples or backend code.
- FastAPI docs/OpenAPI are intentionally disabled; do not call `/docs` or `/openapi.json`.

## Local test backend

- Use the local `1.5.0-draft` contract for listing detail and cards on home/market/search.
  The public detail's `ampProperty` and `rooms[]` use case-sensitive AMP names.
  See `docs/proptx/LISTING_DETAIL_FIELDS.md` and the adjacent captured
  synthetic `listing-detail-example.json` before updating the detail UI.

- Base URL when Codex runs on this Ubuntu machine: `http://127.0.0.1:5011`
- Base URL when Codex/frontend runs on Windows:
  - Direct LAN: `http://192.168.50.166:5011`
  - Through upstream router `10.0.0.82`: `http://10.0.0.82:5011`
  - The Ubuntu test API must be started with `restart_test_api_lan.sh` so it listens on `0.0.0.0:5011`.
  - If using `10.0.0.82`, add router port forwards TCP 5011 -> `192.168.50.166:5011`, TCP 8123 -> `192.168.50.166:8123`, and TCP 5443 -> `192.168.50.166:5443`.
  - Production `5010` is never used for this frontend integration.
- CORS origins configured in `/etc/youju-ai/youju-test.env`:
  - `http://localhost:3000`
  - `http://127.0.0.1:3000`
- Test data is isolated. The baseline fixtures are marked `test-only-fixture`;
  a bounded Markham/Toronto AMP sample may additionally be loaded into the same
  test database by `download_sample_batch.sh`.
- Downloaded sample images are served from `https://10.0.0.82:5443/media/...`
  by a separate test-only HTTPS media server. This keeps `Photo.url` valid
  against the contract's `^https://` pattern without changing the contract.
  Images are test-only and are not public production assets.
- TLS trust: `deploy/generate_test_media_cert.sh` generated a private root on
  the Ubuntu test host. Port 5443 presents the IP-SAN leaf followed by its
  direct signer, **Youju Test Media CA** (no intermediate). Serving this chain
  does not establish device trust. No public CA issues for `10.0.0.82`.
- **Only after the test-device owner approves:** obtain the public certificate
  from the host (`test-media-tls/youju-test-ca.crt`) or
  `http://10.0.0.82:8123/youju-test-ca.crt`. Verify the X.509 SHA-256
  fingerprint out of band before import (`openssl x509 -in youju-test-ca.crt
  -noout -fingerprint -sha256`). The current certificate fingerprint is
  `8D:3F:BD:B7:31:08:CB:F2:8C:37:09:2B:CC:F6:24:7C:7B:75:77:9F:BB:D6:FC:1F:29:D9:EE:7B:70:65:51:FD`.
  This hashes the DER certificate, not the PEM text. Trusting a CA can affect
  other sites and apps using that trust store.
  - Windows Edge/Chrome: in the test account run
    `certutil -user -addstore Root .\youju-test-ca.crt`; to remove this exact
    certificate use `certutil -user -delstore Root BE92C6357D1A19B0104F66138D81B6A409C790FC`
    (SHA-1 thumbprint is the Windows store identifier).
  - Firefox using its own trust store: Settings → Privacy & Security →
    Certificates → View Certificates → Authorities → Import. To remove,
    select this exact CA in Authorities and Delete or Distrust.
  - Android test device: Settings → Security → Encryption & credentials →
    Install a certificate → CA certificate (names vary). Remove only this
    CA under Trusted credentials → User. Modern Android apps may intentionally
    exclude user-installed CAs; browser success then does not imply native-app
    trust. Use a publicly trusted hostname for apps requiring system roots.
  - iOS/iPadOS test device: open the verified certificate and install its
    profile under Settings → General → VPN & Device Management. Under General
    → About → Certificate Trust Settings enable full trust for this CA. To
    remove, disable trust and remove the corresponding profile.
  - For a device test, fetch a public listing from 5011 and request its actual
    `photos[].url` on the test network, with default verification, after trust
    setup. Check the status, image decode and (for browser fetch) CORS from
    both development origins. A successful `/healthz` is not an image test.
- A machine-readable sample progress file is available at
  `http://10.0.0.82:8123/sample-batch-status.json` when the handoff server is
  running. It contains counters only, no payloads or secrets.
- Production API on `5010` and all legacy .NET/MySQL/image assets are untouched.

## Rules

- Generate client/types from the contract file.
- Never call PropTx/AMP from the frontend.
- Never ask for, display, or proxy provider credentials.
- `listing-options.propertyTypes` uses contract `DictionaryEntry.label` (`LocalizedText`), not `name`.
- `photos` is an empty array unless the backend has a locally downloaded file
  and the test service's image gate is enabled. Do not guess image URLs and do
  not call AMP/MediaURL directly. Treat `photos[].url` as an opaque absolute
  URL supplied by the API; broken links use the client's generic placeholder.
- Restricted listings only serialize as `{ "id": "...", "access": "locked" }`; render the contract's generic locked placeholder.
- Invalid Bearer credentials return 401; do not silently downgrade to anonymous.
- Pending capabilities return 501 `NOT_CONFIRMED`; unavailable real sources return 503 `DATA_UNAVAILABLE`.
- Guest/user credits, analysis versions, schools, news, and push/admin write flows are pending in the contract; do not invent success UI state.

## Minimal search example

```http
POST /v1/listings/search
Content-Type: application/json

{
  "selection": {
    "kind": "filters",
    "filters": { "transaction": "sale" }
  }
}
```

Use `GET /v1/listing-options` for categories, statuses, and property types.

## Verified locally

- `GET /v1/app-config` -> 200
- `GET /v1/listing-options` -> 200
- `POST /v1/listings/search` -> 200
- `POST /v1/map/listings` -> 200
- Public detail -> 200 with contract fields
- Locked detail -> 200 with only `{id, access:"locked"}`
- Invalid Bearer -> 401 `AUTHENTICATION_REQUIRED`
