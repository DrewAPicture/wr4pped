# wr4pped.dev API — publish skill contract

Base URL: `https://wr4pped.dev/api`. All bodies are JSON. All error responses share this shape:

```json
{ "error": { "code": "string_error_code", "message": "human-readable message" } }
```

Device-flow endpoints are unauthenticated by design — that's how auth gets bootstrapped. `POST /wraps` requires `Authorization: Bearer <access_token>`.

## `POST /api/auth/device/start`

Starts a device-code flow, modeled on GitHub's own device flow / RFC 8628.

Request body: `{}`.

Response `200`:
```json
{
  "device_code": "opaque-server-side-token",
  "user_code": "ABCD-1234",
  "verification_uri": "https://wr4pped.dev/device",
  "expires_in": 900,
  "interval": 5
}
```

- `device_code` — long opaque string, used only by the polling endpoint, never shown to the user.
- `user_code` — short human-typeable code, shown to the user, entered at `verification_uri`.
- `expires_in` — seconds until this device code is no longer valid.
- `interval` — minimum seconds between polls.

Errors: `500` on server error minting a code.

## `POST /api/auth/device/poll`

Request body:
```json
{ "device_code": "opaque-server-side-token" }
```

Response `200` (always, for the normal states — switch on `status`):
- `{"status": "pending"}`
- `{"status": "approved", "access_token": "opaque-session-token", "token_type": "bearer", "login": "octocat"}` — cross-check `login` against the local `gh` identity before proceeding.
- `{"status": "denied"}`
- `{"status": "expired"}`

Non-2xx only for real failures:
- `429` — `{"error": {"code": "slow_down", "message": "Polling too frequently; increase your interval."}}`
- `404` — `{"error": {"code": "invalid_device_code", "message": "Device code not recognized."}}`

## `POST /api/wraps`

Header: `Authorization: Bearer <access_token>` (from the `poll` response above).

Request body:
```json
{
  "gistId": "abc123def456",
  "login": "octocat",
  "year": 2026
}
```

Response `200`:
```json
{
  "url": "https://wr4pped.dev/octocat/gh/2026",
  "importedAt": "2026-12-07T18:00:00Z",
  "updated": false
}
```
`updated: true` means this import overwrote a prior publish for the same `login`+`year`; `false` means it's the first.

Errors:
- `401` — `{"error": {"code": "unauthorized", "message": "Access token invalid or expired."}}`
- `404` — `{"error": {"code": "gist_not_found", "message": "Could not fetch the specified gist. It may be private or deleted."}}`
- `422` — `{"error": {"code": "invalid_schema", "message": "Gist content does not match the expected wr4pped data schema."}}`
- `429` — `{"error": {"code": "rate_limited", "message": "Too many import requests; try again later."}}`

## `GET /api/wraps/recent`

Public, unauthenticated. Not called by this skill — included here for completeness since it shares the same server and data model. Powers the `wr4pped.dev` homepage ticker.

Query param: `limit` (default 20, max 50).

Response `200`:
```json
{ "wraps": [ { "login": "octocat", "year": 2026, "url": "https://wr4pped.dev/octocat/gh/2026", "importedAt": "2026-12-07T18:00:00Z" } ] }
```
