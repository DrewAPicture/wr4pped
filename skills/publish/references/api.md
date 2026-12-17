# wr4pped.dev API — publish and unpublish skill contract

Base URL: `https://wr4pped.dev`. All endpoints are unauthenticated; bodies are JSON. Error responses share this shape:

```json
{ "error": { "code": "string_error_code", "message": "human-readable message" } }
```

Identity is proved with a GitHub gist instead of a wr4pped.dev login or token: the server issues a challenge, the client puts it in a secret gist in the user's own account (via `gh`), and the server reads that gist from GitHub to learn who owns it. There are no bearer tokens, no `/device` page and no browser step.

Every endpoint can also return `500 internal_error` on a server-side failure, and `429 rate_limited` (per IP) with a `Retry-After` header. A deployment that doesn't have these routes yet answers `404` with a non-JSON page (`Cannot POST …`), and one from before per-action challenges answers the challenge with no `action` field; the scripts report both as `not_deployed`.

## 1. `POST /api/wraps/challenge`

Request body: `{ "action": "publish" }` or `{ "action": "unpublish" }`. The action is fixed for the challenge, written into the gist's content, and decides which endpoint the resulting code works on: a publish code can't unpublish, and an unpublish code can't publish.

Response `200`:
```json
{
  "challenge": "3f1c…",
  "secret": "9b2e…",
  "action": "publish",
  "verifyFile": "wr4pped-verify.txt",
  "verifyContent": "wr4pped-verify:publish:3f1c…",
  "expiresIn": 600
}
```

- `challenge` — exactly 64 lowercase hex characters (32 random bytes); goes in the gist and in the verify request.
- `secret` — 64 lowercase hex characters, like `challenge`; sent only in the verify request (the server stores its hash). Never put it in the gist.
- `verifyFile` / `verifyContent` — the one file the verification gist must hold, and its content (a trailing newline is fine).
- `expiresIn` — seconds until the challenge expires (10 minutes).

Errors: `400 invalid_request` (missing or unknown `action`), `429 rate_limited`, `500 internal_error`.

## 2. Verification gist (client side, no wr4pped.dev call)

Create a new **secret** gist (no `--public`) holding exactly one file, `verifyFile`, with content `verifyContent`, and nothing else. The server enforces this: a gist with any other file, a fork, or a gist edited since it was created (more than one revision) fails verification. So use a fresh gist for every challenge, never an existing one:

```
printf '%s\n' "$verifyContent" | gh gist create --filename wr4pped-verify.txt -
```

`--filename` names content read from stdin. `gh` prints the gist URL; the id is its last path segment. Secret gists are unlisted but readable by anyone with the id, which is how the server can read it without any access to the user's account.

## 3. `POST /api/wraps/verify`

Request body:
```json
{ "challenge": "3f1c…", "secret": "9b2e…", "gistId": "aa5a315d61ae9438b18d" }
```

`gistId` may be a gist id or a gist URL.

The server checks the challenge (exists, unused, unexpired, secret matches), fetches the gist from GitHub's API (authenticated only as the wr4pped.dev OAuth app, for its higher rate limit; that grants no access to anyone's account), requires `wr4pped-verify.txt` whose trimmed content equals `wr4pped-verify:<action>:<challenge>`, requires the gist to hold only that file, not be a fork and have a single revision by its owner, and records the gist owner's numeric id and login. The challenge is then used up: a second verify with it gets `400 invalid_challenge`.

Each verify that gets past the challenge and secret checks spends one of the challenge's **5 attempts** before the GitHub fetch, whatever the outcome (`gist_not_found`, `verification_failed`, `github_unavailable`). After 5, the challenge is unusable and every further verify gets `400 invalid_challenge`: start over with a new challenge (and a new gist). The skill's script spends at most 2 attempts per run (the first try and its one `gist_not_found` retry).

Response `200`:
```json
{ "code": "c0de…", "action": "publish", "login": "OctoCat", "expiresIn": 300 }
```

- `code` — 64 lowercase hex characters, single use, expires in 5 minutes, bound to the gist owner's GitHub account and to the challenge's `action`.
- `action` — the challenge's action; the scripts check it's the one they asked for.
- `login` — the gist owner's login, in GitHub's casing. The skill checks it against the local `gh` login, case-insensitively.

The scripts accept a `challenge`, `secret` or `code` only as 64 lowercase hex characters, and a `login` only as a GitHub login (letters, digits, `_` and `-`).

Errors:
- `400 invalid_request` — `gistId` is missing or isn't a gist id or URL.
- `400 invalid_challenge` — the challenge is unknown, expired, already used, out of attempts (5 per challenge, see above), or the secret doesn't match (the server doesn't say which). Start over with a new challenge.
- `404 gist_not_found` — GitHub returned 404 for the gist. A just-created gist can take a few seconds to be readable; the skill waits 5 seconds and retries once.
- `422 verification_failed` — the gist has no `wr4pped-verify.txt`, its content isn't `wr4pped-verify:<action>:<challenge>`, it holds other files too, it's a fork, or it has more than one revision.
- `502 github_unavailable` — the server couldn't reach GitHub or GitHub refused the request (rate limit, outage, timeout). Retry later.
- `429 rate_limited`, `500 internal_error`.

## 4. `POST /api/wraps`

Request body (route body limit about 1 MB):
```json
{ "code": "c0de…", "blob": { "kind": "github", "login": "octocat", "year": 2026, "…": "…" }, "alias": "night0wl" }
```

`alias` is optional and goes next to the blob, never inside it. Left out, the account keeps the name it already has on wr4pped.dev (its login if it never set one); `null` goes back to the GitHub login; a string sets that alias (3 to 24 letters, digits, `-` or `_`, starting with a letter or digit). The alias belongs to the GitHub account, for every year and kind, and only changes what's shown: while it's set, every one of the account's wraps shows it in place of the login (page, title, preview image, homepage ticker with the wr4pped mark as avatar). Ownership stays keyed on the verified account, so republishing and unpublishing don't need it. It's removed with the account's last wrap.

`blob` is the data skill's output JSON, unchanged. Only kind `github` can be published so far. The skill builds this body with `jq --slurpfile` and sends it to `curl` on stdin (`--data-binary @-`), so the blob never goes on a command line.

Response `200`:
```json
{ "url": "https://wr4pped.dev/w/k7m3pq9x", "importedAt": "2026-12-08T18:00:00Z", "updated": false, "displayName": "night0wl", "alias": true, "dropped": [] }
```

- `url` — the shareable page, `/w/<id>`, where `<id>` is 8 random characters (from `23456789bcdfghjkmnpqrstvwxyz`) assigned on the first publish and kept on every republish of the same kind and year. It never contains the login. Absolute when the server has its public base URL configured; otherwise a bare path, which the skill prefixes with `https://wr4pped.dev`.
- `updated` — `true` when this replaced an earlier publish for the same kind, account and year (a JSON boolean).
- `displayName`, `alias` — the name the account's wraps now show, and whether it's an alias. A deployment from before aliases sends neither and ignores `alias` in the request.
- `dropped` — optional: the dotted paths (e.g. `stats.someField`, `languages[0].extra`) of fields in the blob the server didn't store, because the schema doesn't know them; at most 50. Empty or absent when everything was stored. The page renders without them.

The publish script accepts the response only when `url` is `https://wr4pped.dev/w/<id>` or the bare `/w/<id>` (8 lowercase letters or digits), `importedAt` is a timestamp and `updated` is a boolean; anything else is reported as `publish_failed` with the start of the response. The unpublish script holds its response's `url` to the same format.

The publish is an upsert keyed by the kind, the GitHub account (numeric id) and the year, so re-publishing replaces the same page at the same URL. The code is consumed only on success, but still expires after 5 minutes.

Errors:
- `401 invalid_code` — the code is unknown, expired, already used, or an unpublish code. Start over from a new challenge.
- `403 owner_mismatch` — `blob.login` isn't the verified gist owner's login (compared case-insensitively): `gh` is logged in as another account, or the blob is stale (e.g. from before a GitHub rename). Regenerate the blob with its data skill (choose refresh).
- `422 invalid_schema` — the blob (or the `blob` field) is missing, isn't a valid wr4pped data blob, or its `kind` isn't `github`. For an invalid blob, regenerate it with its data skill (choose refresh); for an unsupported kind, the message says so (`Kind "<kind>" can't be published via /api/wraps.`) and regenerating won't help.
- `422 invalid_alias` — the alias is malformed, matches the word list, is another GitHub account's login or already used on wr4pped.dev (one shared message for these), the account switched to a new alias 3 times in 24 hours, or the code was already used to check 5 aliases. Nothing was published; the code stays usable for another try with a different alias.
- `502 github_unavailable` — also when wr4pped.dev couldn't check a new alias with GitHub. Nothing was published.
- `413 payload_too_large` — the request body is over the 1 MB limit.
- `409 conflict` — a concurrent publish for the same account, kind and year; retry (the skill retries once with the same code).
- `429 rate_limited`, `500 internal_error`.

## 4b. `POST /api/wraps/unpublish`

Request body, with a code from an `unpublish` challenge:
```json
{ "code": "c0de…", "kind": "github", "year": 2026 }
```

Response `200`:
```json
{ "unpublished": true, "kind": "github", "year": 2026, "url": "https://wr4pped.dev/w/k7m3pq9x" }
```

`url` is the link that no longer works. The wrap of that kind and year owned by the verified GitHub account (by numeric id, so it works after a rename) is deleted outright with its data: the page and its preview image 404 from then on, it leaves the homepage ticker, and publishing that kind and year again later gets a new link. Social sites and CDNs may keep showing an already-fetched preview image for up to a day. The code is used up even when there was nothing to delete.

Errors:
- `401 invalid_code` — the code is unknown, expired, already used, or a publish code. Start over from a new challenge.
- `400 invalid_request` — `kind` isn't a kind wr4pped.dev knows, or `year` isn't four digits.
- `404 not_published` — that account has no wrap of that kind and year (JSON body, unlike the non-JSON `404` of a deployment without this route).
- `409 conflict` — a concurrent publish or unpublish of the same wrap; retry (the script retries once with the same code).
- `429 rate_limited`, `500 internal_error`.

## 5. Cleanup (client side)

Delete the verification gist afterwards, whether the publish or unpublish succeeded or failed:

```
gh api --hostname github.com -X DELETE gists/<gistId>
```

(`gh gist delete <gistId> --yes` does the same on recent `gh`, but older releases don't have `--yes`.)

## `GET /api/wraps/recent`

Public. Not called by this skill — included for completeness since it shares the same server and data model. Powers the `wr4pped.dev` homepage ticker.

Query param: `limit` (default 20, max 50).

Response `200`:
```json
{ "wraps": [ { "kind": "github", "name": "octocat", "alias": false, "year": 2026, "theme": "arcade", "url": "https://wr4pped.dev/w/k7m3pq9x?theme=arcade", "importedAt": "2026-12-07T18:00:00Z" } ] }
```

- `theme` — a theme picked at random for this entry (pages pick one per view), or `null` for a kind with no themes. `url` pins the page to it with `?theme=<name>`, so the link opens the theme the ticker names.
- `name` — the name the wrap is shown under: the account's alias when it has one (`alias: true`), otherwise its GitHub login.

Errors: `500 internal_error`.
