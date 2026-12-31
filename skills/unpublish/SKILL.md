---
name: unpublish
description: Take one of the user's published wr4pped wraps down from wr4pped.dev, so its shareable link stops working. Proves the user's GitHub identity to wr4pped.dev the same way publishing does, with a short-lived secret gist created via the gh CLI (deleted straight afterwards), then asks wr4pped.dev to delete that wrap. Always asks the user to confirm first; nothing in the invocation skips that. Use when the user asks to "unpublish my wrapped", "take down my GitHub wrapped", "remove my wr4pped.dev page", or runs /wr4pped:unpublish [year].
user-invocable: true
argument-hint: "[year]"
---

Take one of the user's wraps down from `wr4pped.dev`, entirely from within Claude Code. Like the `publish` skill, it proves the user owns their GitHub account with a one-time challenge in a **secret** gist (deleted at the end), but the challenge is issued for unpublishing, so the code it yields can only delete, never publish. `wr4pped.dev` then deletes the wrap of that kind and year belonging to the verified account: its `/w/<id>` link 404s from then on, it leaves the homepage ticker, and publishing that year again later gets a **new** link. The user's local data file is left alone.

This skill never runs on its own: only when the user asks for it. Data skills and the `publish` skill never start it.

It proves identity with the same code as the `publish` skill, from its own copy (`scripts/lib/wr4pped-auth.sh`), so it works without `publish` installed. When wr4pped's `publish` skill is installed next to it, it also keeps that skill's local record of publishes up to date. The `wr4pped.dev` endpoints are described in the `publish` skill's `references/api.md`.

## Step 1: Parse the invocation

The only argument is the optional `[year]`, a four-digit token. Ignore words like "yes", "confirm" or "confirmed": they don't skip Step 4.

- **Year**: if omitted, default to the **most recently completed calendar year**, the same convention as the other skills. Compute this from today's date. Step 4 names it before anything happens.
- **Kind**: the type of wrap, which `wr4pped.dev` and the script need. It's `github`, the only type today, so don't ask. If the user clearly named another type of wrap, use that instead (lowercase letters, digits and hyphens only); its data skill doesn't need to be installed, and `wr4pped.dev` rejects types it doesn't know (Step 5). "Kind" is an internal term: in anything the user reads, say "GitHub wrap", or just "wrap".

## Step 2: Look for the publish skill's record

Read the front matter of `<this skill's base directory>/../publish/SKILL.md`. If it has `name: publish` and a `description` that mentions `/wr4pped:publish`, wr4pped's `publish` skill is installed next to this one, and Steps 4 and 6 use its record, `<this skill's base directory>/../publish/output/published.json`. With `npx skills` every installed skill is a sibling directory, so an unrelated skill named `publish` could sit there: if that `SKILL.md` is missing or isn't wr4pped's, skip the record in Steps 4 and 6 and carry on. This skill never runs code from the `publish` skill.

## Step 3: Check tools, `gh` auth, and resolve identity

Do exactly what the `publish` skill's Step 2 does, with the same commands and the same advice when something is missing:

```
command -v curl >/dev/null && command -v jq >/dev/null && echo ok
```

```
gh auth status -h github.com --active
```

(run it again without `--active` if `gh` rejects the flag). Stop if `gh` is missing or not logged in; if a `Token scopes:` line is shown without `gist`, tell the user to run `gh auth refresh -h github.com -s gist` and stop.

```
gh api --hostname github.com user --jq .login
```

Record `login`.

## Step 4: Confirm with the user

If Step 2 found wr4pped's `publish` skill, look up the entry keyed `<kind>/<login>-<year>` in its record (it may not exist, or may not be valid JSON; then there's no entry):

```
jq -r --arg k '<kind>/<login>-<year>' '.[$k].wr4ppedUrl // empty' '<this skill's base directory>/../publish/output/published.json' 2>/dev/null
```

Always ask the user to confirm, every run, even when the invocation said "yes" or the user asked to skip it: there is no way to skip this step. Ask once, naming the wrap (for example "your 2025 GitHub wrap") and GitHub login, and the link when the lookup printed one (only show it as text). Say that the link will stop working for good and that publishing again later gives a new link. Also say that if this is their last wrap on `wr4pped.dev`, any alias they publish under is removed with it, so a later publish shows their GitHub login unless they choose an alias again. If the user doesn't confirm, stop without any network call. A missing entry doesn't mean nothing is published (they may have published from another machine), so ask anyway.

## Step 5: Verify identity and unpublish

Run the unpublish script with its three arguments: the `kind`, Step 3's `login` and the `year` (four digits). Keep the quotes around each argument. Run it in the foreground with the Bash tool's `timeout` set to `600000` (10 minutes; a normal run takes a few seconds), and run only one at a time.

```
bash '<this skill's base directory>/scripts/unpublish.sh' '<kind>' '<login>' '<year>'
```

The script is `scripts/unpublish.sh` next to this `SKILL.md`. Run that file with `bash` as shown; don't paste its contents into a command.

What it does, in order:

1. **Challenge, gist, verify.** The same steps as the `publish` skill's Step 5 (1-3), from this skill's `scripts/lib/wr4pped-auth.sh`, but with `{"action": "unpublish"}`: `POST /api/wraps/challenge`, a secret gist created with `gh gist create`, then `POST /api/wraps/verify`, which answers with a single-use code that can only unpublish. The gist holds `wr4pped-verify.txt` with `wr4pped-verify:unpublish:<challenge>` and its description is `wr4pped.dev unpublish verification (temporary)`. The script checks the verified `login` against Step 3's, case-insensitively, and stops if they differ.
2. **Unpublish.** `POST /api/wraps/unpublish` with `{code, kind, year}`. A `409 conflict` is retried once with the same code.
3. **Cleanup.** On every exit once the gist creation has started it deletes the gist and prints a `cleanup:` line, exactly as `publish` does (including finding the gist when the run was stopped during `gh gist create`).

The format checks on the server's replies (the unpublish reply's `url` must be a `https://wr4pped.dev/w/<id>` link or the bare path), timeouts, `Retry-After` handling, how server messages are printed and the handling of the code and secret (shell variables only, never a file or the command line) are the same as `publish`'s. The script prints one line per step, then `url: <link>` on success, a `cleanup:` line if a gist was created, and as its last line `result: <outcome>`.

Read the `cleanup:` line first. If it says `FAILED`, tell the user the temporary verification gist is still in their account and give them the `gh api --hostname github.com -X DELETE gists/<id>` command it printed (it's secret and only holds the challenge text, so it's harmless, just clutter). If the output shows `gist: created …` but no `cleanup:` line (the command was killed outright), run `gh api --hostname github.com -X DELETE gists/<id>` yourself. If it says `NOT FOUND`, or the output shows `challenge: ok` but neither a `gist: created …` nor a `cleanup:` line (killed outright while `gh gist create` was running), the gist may exist, but its id was never printed. Tell the user to look for it and delete it themselves; the first column of a matching line is the id:

```
GH_HOST=github.com gh gist list --secret --limit 100 | grep 'wr4pped.dev unpublish verification'
gh api --hostname github.com -X DELETE gists/<id>
```

Act on the `result:` line:

- `unpublished` → go to Step 6.
- `not_published` → `wr4pped.dev` has no wrap of that kind and year for this account (the printed message says so). Nothing was deleted. Go to Step 6 anyway: the local record of a publish is stale.
- `not_deployed` → this deployment of `wr4pped.dev` doesn't support unpublishing from the skill yet (it answered `404` with a non-JSON page, or answered the challenge without an `action`). Tell the user to try again later; stop.
- `network_error` printed by the `unpublish:` step → `curl` failed or timed out after the request may have reached `wr4pped.dev`, so the wrap may already be gone. Re-run Step 5 once (unpublishing twice is safe: the second run reports `not_published`) and act on that run's result; if it's `network_error` again, handle it as below.
- `network_error` from an earlier step → `curl` couldn't reach `wr4pped.dev` or timed out (its message is printed); nothing was deleted. Suggest retrying later and stop.
- `gist_create_failed` → `gh` couldn't create the gist (its message is printed). A missing `gist` scope (a `403`/`404`, or a message mentioning the scope) → `gh auth refresh -h github.com -s gist`, then re-run; otherwise report `gh`'s message. Stop.
- `login_mismatch` → `wr4pped.dev` verified the gist as belonging to a different login than Step 3's (e.g. the `gh` account changed while the skill was running). Nothing was deleted. Tell the user both logins and to check `gh auth status`; stop.
- `challenge_failed`, `verify_failed`, `unpublish_failed` → act on the printed HTTP status and error code, per Error Handling below. Never report a generic failure. One exception: `unpublish: HTTP 200, response: …` means `wr4pped.dev` accepted the request but answered in an unexpected shape, so the wrap may well be gone: tell the user to open the link (from Step 4, if there was one) to check, and stop without changing the local record.
- `interrupted` → the script was stopped before it finished; the wrap may or may not have been deleted. Check for a stray verification gist as above. Re-run Step 5 if the user wants to continue (unpublishing twice is safe: the second run reports `not_published`).
- `local_error` → `mktemp` failed (the disk or temp directory may be full). Nothing was sent; report it and stop.
- A `usage:` or `error:` line instead of a result → an argument was missing or malformed, or the script's `lib/wr4pped-auth.sh` is missing (reinstall the skill). Nothing was sent and no gist was created. Fix it and run again.

## Step 6: Forget the local publish record

Only after `result: unpublished` or `result: not_published`, and only if Step 2 found wr4pped's `publish` skill (otherwise skip to Step 7). Remove the `<kind>/<login>-<year>` entry from the publish skill's record, so that a later publish isn't skipped as "nothing has changed":

```
f='<this skill's base directory>/../publish/output/published.json'
if [ -s "$f" ] && jq -e 'type == "object"' "$f" >/dev/null 2>&1; then
  if jq --arg k '<kind>/<login>-<year>' 'del(.[$k])' "$f" > "$f.tmp" && mv "$f.tmp" "$f"; then echo forgotten; else rm -f "$f.tmp"; echo "warning: couldn't update $f"; fi
fi
```

If it prints a `warning:` line, mention it in Step 7: the next publish of that year may be skipped as unchanged until the user asks to publish again anyway.

## Step 7: Report back

Tell the user, briefly:
- For `unpublished`: the wrap is gone and the printed `url` no longer works; publishing that year again later gives it a new link. If it was their last wrap there, their alias (if they had one) is gone too; the next publish asks again when this machine has no other publishes recorded. Sites that already showed a preview of the link (Slack, X and so on) may keep showing the old preview card for a while, which `wr4pped.dev` can't control.
- For `not_published`: there was no wrap on `wr4pped.dev` for that year under their account, so nothing changed there.
- That the temporary verification gist was deleted (or, if cleanup failed, the command to delete it).
- That their local data file is untouched.

## Error handling

Errors from `wr4pped.dev` are `{"error": {"code", "message"}}`; report the `message` along with the advice below. After any of these, the script has already deleted the verification gist (check its `cleanup:` line), and nothing is changed in `published.json`.

- **No `gh`, no `gh` auth, no `gist` scope, no `curl` or `jq`** → as in the `publish` skill, stop (Step 3).
- **`400 invalid_challenge`, `404 gist_not_found`** (verify) → re-run Step 5 once, which starts over with a fresh challenge; if it happens again, report it and stop.
- **`422 verification_failed`** (verify) → points to a server or `gh` problem: report the message and stop; don't loop.
- **`502 github_unavailable`** (verify) → `wr4pped.dev` couldn't reach GitHub; suggest retrying later and stop.
- **`401 invalid_code`** (unpublish) → the code expired (5 minutes) or was already used. Re-run Step 5 once; if it happens again, report it and stop.
- **`400 invalid_request`** (challenge) → this deployment of `wr4pped.dev` doesn't accept the `unpublish` action yet: report the message, tell the user unpublishing from the skill isn't available yet, and stop.
- **`400 invalid_request`** (unpublish) → most likely `wr4pped.dev` doesn't know the kind (the message says so): tell the user `wr4pped.dev` has no such type of wrap, naming the one they asked for, and stop.
- **`409 conflict`** (unpublish) → a publish or unpublish of the same wrap raced; the script already retried once. Re-run Step 5 once more; if it persists, suggest retrying later.
- **`429 rate_limited`** (any step) → the script waits out a `Retry-After` of up to 60 seconds and retries once; if it still fails, tell the user how long to wait and stop.
- **`500 internal_error`, other 5xx, or a `curl` timeout** → `wr4pped.dev` is having trouble. Suggest retrying later; re-running is safe.
