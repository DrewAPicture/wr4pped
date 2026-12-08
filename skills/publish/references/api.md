# wr4pped.dev API — publish skill contract

Base URL: `https://wr4pped.dev/api`. All bodies are JSON. All error responses share this shape:

```json
{ "error": { "code": "string_error_code", "message": "human-readable message" } }
```

Device-flow endpoints are unauthenticated by design — that's how auth gets bootstrapped. `POST /wraps` requires `Authorization: Bearer <access_token>`.

Every endpoint below can also return `500` — `{"error": {"code": "internal_error", "message": "..."}}` — on a server-side failure. The server has no rate limiting: the `429` codes listed below are reserved and not sent today.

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

- `device_code` — long opaque string, used only by the polling endpoint. Single-use (deleted once a token is issued) and short-lived, so the skill may pass it as a script argument, but only `user_code` is shown to the user.
- `user_code` — short human-typeable code, shown to the user, who types it by hand at `verification_uri` (the page takes no `?code=` prefill). Tell the user to type it as shown, dash included.
- `verification_uri` — absolute when the server has its public base URL configured; otherwise a bare path (`/device`), which the skill prefixes with `https://wr4pped.dev`.
- `expires_in` — seconds until this device code is no longer valid.
- `interval` — minimum seconds between polls.

Errors: `500 internal_error` on server error minting a code.

## `POST /api/auth/device/poll`

Request body:
```json
{ "device_code": "opaque-server-side-token" }
```

Response `200` (always, for the normal states — switch on `status`):
- `{"status": "pending"}`
- `{"status": "approved", "access_token": "opaque-session-token", "token_type": "bearer", "login": "octocat"}` — cross-check `login` against the local `gh` identity before proceeding. Returned once: the server deletes the device code after this response, so a later poll with the same code gets `404 invalid_device_code`. The token is valid for 30 days. The skill never prints it, puts it on a command line or writes it to a file: its poll-and-publish script keeps it in a shell variable and passes the `Authorization` header to `curl` on stdin for the publish call straight after (SKILL.md Step 6).
- `{"status": "denied"}` — the user denied the code, or the account that approved it was deleted before the token was collected.
- `{"status": "expired"}` — the code expired, including an approval that wasn't collected before the code's `expires_in` ran out.

Non-2xx only for real failures:
- `400` — `{"error": {"code": "invalid_request", "message": "Missing \"device_code\""}}`
- `404` — `{"error": {"code": "invalid_device_code", "message": "Device code not recognized."}}` — unknown code, or the token was already handed out.
- `500` — `{"error": {"code": "internal_error", ...}}`
- `429` — `{"error": {"code": "slow_down", ...}}` — reserved for RFC 8628 polling back-off; the current server doesn't send it. If it appears, add 5 seconds to the interval.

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
- `gistId` — a gist id, or a gist URL (`https://gist.github.com/<owner>/<id>`); the server extracts the id. At most 64 characters once parsed.
- `login` — must be the token owner's own GitHub login (compared case-insensitively), and must match the gist blob's `login`. The skill sends the `login` from the poll response.
- `year` — a four-digit year, matching the gist blob's `year`.

`updated: true` means this import overwrote a prior publish for the same `login`+`year`; `false` means it's the first. `url` is absolute when the server has its public base URL configured; otherwise it's a bare path (`/octocat/gh/2026`), which the skill prefixes with `https://wr4pped.dev`. The login in `url` uses GitHub's casing, whatever casing the request used.

Errors:
- `400` — `{"error": {"code": "invalid_request", "message": "Missing \"gistId\", \"login\", or \"year\""}}` — also when `gistId` or `login` isn't a string, `gistId` doesn't parse as a gist id or URL or is over 64 characters, or `year` isn't four digits.
- `401` — `{"error": {"code": "unauthorized", "message": "Access token invalid or expired"}}` — also for a missing or malformed `Authorization` header, and when the token's account no longer exists.
- `403` — `{"error": {"code": "forbidden", "message": "..."}}` — `login` isn't the token owner's login, or this would replace a wrap for a login GitHub says the publisher no longer holds (e.g. after a GitHub rename). The message then tells the user to log in at wr4pped.dev again and republish.
- `404` — `{"error": {"code": "gist_not_found", "message": "..."}}` — GitHub returned 404 for the gist: it was deleted or is secret.
- `422` — `{"error": {"code": "invalid_schema", "message": "..."}}` — the gist's JSON isn't a wr4pped data blob, its `kind` isn't `github` (the only kind this endpoint publishes), or its `login`/`year` don't match the request's (login compared case-insensitively).
- `500` — `{"error": {"code": "internal_error", "message": "Failed to publish wrap"}}`
- `502` — `{"error": {"code": "github_unavailable", "message": "..."}}` — the server couldn't reach GitHub, or GitHub refused the request (rate limit, outage, network), either fetching the gist or checking the login's ownership. Nothing about the gist is wrong; retry later.
- `429` — `{"error": {"code": "rate_limited", ...}}` — reserved; the current server doesn't send it.

## `GET /api/wraps/recent`

Public, unauthenticated. Not called by this skill — included here for completeness since it shares the same server and data model. Powers the `wr4pped.dev` homepage ticker.

Query param: `limit` (default 20, max 50).

Response `200`:
```json
{ "wraps": [ { "login": "octocat", "year": 2026, "url": "https://wr4pped.dev/octocat/gh/2026", "importedAt": "2026-12-07T18:00:00Z" } ] }
```

Errors: `500 internal_error`.
