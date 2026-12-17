---
name: unpublish
description: Take a published wr4pped wrap (a kind, such as github, and a year) down from wr4pped.dev, so its shareable link stops working. Proves the user's GitHub identity to wr4pped.dev the same way /wr4pped:publish does, with a short-lived secret gist created via the gh CLI (deleted straight afterwards), then asks wr4pped.dev to delete that wrap. Always asks the user to confirm first; nothing in the invocation skips that. Use when the user asks to "unpublish my wrapped", "take down my GitHub wrapped", "remove my wr4pped.dev page", or runs /wr4pped:unpublish [kind] [year].
user-invocable: true
argument-hint: "[kind] [year]"
---

Take one of the user's wraps down from `wr4pped.dev`, entirely from within Claude Code. Like `/wr4pped:publish`, the skill proves the user owns their GitHub account with a one-time challenge in a **secret** gist (deleted at the end), but the challenge is issued for unpublishing, so the code it yields can only delete, never publish. `wr4pped.dev` then deletes the wrap of that kind and year belonging to the verified account: its `/w/<id>` link 404s from then on, it leaves the homepage ticker, and publishing that year again later gets a **new** link. The user's local data file is left alone.

This skill never runs on its own: only when the user asks for it. Data skills and `/wr4pped:publish` never start it.

It shares the identity-proof code with the `publish` skill (`../publish/scripts/lib/wr4pped-auth.sh`), so `publish` must be installed next to it. The `wr4pped.dev` endpoints are described in `../publish/references/api.md`.

## Step 1: Parse the invocation

Extract the optional `[kind]` and `[year]` from the arguments, in either order: a four-digit token is the year, a word like "yes", "confirm" or "confirmed" is not a kind (ignore it: it doesn't skip Step 4), and any other single word is the kind (lowercase it).

- **Kind**: defaults to `github`. It must be lowercase letters, digits and hyphens only. Unlike `publish`, the kind's data skill doesn't need to be installed: a user can take down a wrap of a kind whose skill they've since removed. `wr4pped.dev` rejects kinds it doesn't know (Step 5).
- **Year**: if omitted, default to the **most recently completed calendar year**, the same convention as the other skills. Compute this from today's date. Step 4 names it before anything happens.

## Step 2: Check the publish skill is installed

```
test -f '<this skill's base directory>/../publish/scripts/lib/wr4pped-auth.sh' && echo ok
```

Then read the front matter of `<this skill's base directory>/../publish/SKILL.md`. It must have `name: publish` and a `description` that mentions `/wr4pped:publish`. With `npx skills` every installed skill is a sibling directory, so an unrelated skill named `publish` could sit there, and Step 5 runs its code: never run it unless it is wr4pped's.

If the `test` printed nothing, or that `SKILL.md` is missing or isn't wr4pped's, tell the user this skill needs the `publish` skill installed alongside it (it ships in the plugin; with `npx skills`, run `npx skills add DrewAPicture/wr4pped --skill publish`), and stop.

## Step 3: Check tools, `gh` auth, and resolve identity

Do exactly what `/wr4pped:publish`'s Step 2 does, with the same commands and the same advice when something is missing:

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

Look up the entry keyed `<kind>/<login>-<year>` in `<this skill's base directory>/../publish/output/published.json` (it may not exist, or may not be valid JSON; then there's no entry):

```
jq -r --arg k '<kind>/<login>-<year>' '.[$k].wr4ppedUrl // empty' '<this skill's base directory>/../publish/output/published.json' 2>/dev/null
```

Always ask the user to confirm, every run, even when the invocation said "yes" or the user asked to skip it: there is no way to skip this step. Ask once, naming the kind, year and GitHub login, and the link when the lookup printed one (only show it as text). Say that the link will stop working for good and that publishing again later gives a new link. Also say that if this is their last wrap on `wr4pped.dev`, any alias they publish under is removed with it, so a later publish shows their GitHub login unless they choose an alias again. If the user doesn't confirm, stop without any network call. A missing entry doesn't mean nothing is published (they may have published from another machine), so ask anyway.

## Step 5: Verify identity and unpublish

Run the unpublish script with its three arguments: the `kind`, Step 3's `login` and the `year` (four digits). Keep the quotes around each argument. Run it in the foreground with the Bash tool's `timeout` set to `600000` (10 minutes; a normal run takes a few seconds), and run only one at a time.

```
bash '<this skill's base directory>/scripts/unpublish.sh' '<kind>' '<login>' '<year>'
```

The script is `scripts/unpublish.sh` next to this `SKILL.md`. Run that file with `bash` as shown; don't paste its contents into a command.

What it does, in order:

1. **Challenge, gist, verify.** The same steps as `/wr4pped:publish`'s Step 5 (1-3), from the shared library, but with `{"action": "unpublish"}`: the gist holds `wr4pped-verify.txt` with `wr4pped-verify:unpublish:<challenge>` and its description is `wr4pped.dev unpublish verification (temporary)`. The script checks the verified `login` against Step 3's, case-insensitively, and stops if they differ.
2. **Unpublish.** `POST /api/wraps/unpublish` with `{code, kind, year}`. A `409 conflict` is retried once with the same code.
3. **Cleanup.** On every exit once the gist's id is known it deletes the gist and prints a `cleanup:` line, exactly as `publish` does.

Timeouts, `Retry-After` handling and the handling of the code and secret (shell variables only, never a file or the command line) are the same as `publish`'s. The script prints one line per step, then `url: <link>` on success, a `cleanup:` line if a gist was created, and as its last line `result: <outcome>`.

Read the `cleanup:` line first and handle a `FAILED` cleanup, a missing `cleanup:` line, or a run stopped during gist creation exactly as `/wr4pped:publish`'s Step 5 describes, except that a stray gist's description is `wr4pped.dev unpublish verification (temporary)`:

```
GH_HOST=github.com gh gist list --secret --limit 100 | grep 'wr4pped.dev unpublish verification'
gh api --hostname github.com -X DELETE gists/<id>
```

Act on the `result:` line:

- `unpublished` → go to Step 6.
- `not_published` → `wr4pped.dev` has no wrap of that kind and year for this account (the printed message says so). Nothing was deleted. Go to Step 6 anyway: the local record of a publish is stale.
- `not_deployed` → this deployment of `wr4pped.dev` doesn't support unpublishing from the skill yet (it answered `404` with a non-JSON page, or answered the challenge without an `action`). Tell the user to try again later; stop.
- `network_error` printed by the `unpublish:` step → `curl` failed or timed out after the request may have reached `wr4pped.dev`, so the wrap may already be gone. Re-run Step 5 once (unpublishing twice is safe: the second run reports `not_published`) and act on that run's result; if it's `network_error` again, handle it as below.
- `network_error` from an earlier step, `gist_create_failed`, `login_mismatch` → handle them as `/wr4pped:publish` does for the same results; stop.
- `challenge_failed`, `verify_failed`, `unpublish_failed` → act on the printed HTTP status and error code, per Error Handling below. Never report a generic failure. One exception: `unpublish: HTTP 200, response: …` means `wr4pped.dev` accepted the request but answered in an unexpected shape, so the wrap may well be gone: tell the user to open the link (from Step 4, if there was one) to check, and stop without changing the local record.
- `interrupted` → the script was stopped before it finished; the wrap may or may not have been deleted. Check for a stray verification gist as above. Re-run Step 5 if the user wants to continue (unpublishing twice is safe: the second run reports `not_published`).
- `local_error` → `mktemp` failed (the disk or temp directory may be full). Nothing was sent; report it and stop.
- A `usage:` or `error:` line instead of a result → an argument was missing or malformed, or the publish skill's library is missing (Step 2). Nothing was sent and no gist was created. Fix it and run again.

## Step 6: Forget the local publish record

Only after `result: unpublished` or `result: not_published`. Remove the `<kind>/<login>-<year>` entry from the publish skill's record, so that a later `/wr4pped:publish` isn't skipped as "nothing has changed":

```
f='<this skill's base directory>/../publish/output/published.json'
if [ -s "$f" ] && jq -e 'type == "object"' "$f" >/dev/null 2>&1; then
  if jq --arg k '<kind>/<login>-<year>' 'del(.[$k])' "$f" > "$f.tmp" && mv "$f.tmp" "$f"; then echo forgotten; else rm -f "$f.tmp"; echo "warning: couldn't update $f"; fi
fi
```

If it prints a `warning:` line, mention it in Step 7: the next publish of that year may be skipped as unchanged until the user asks to publish again anyway.

## Step 7: Report back

Tell the user, briefly:
- For `unpublished`: the wrap is gone and the printed `url` no longer works; publishing that kind and year again later gives it a new link. If it was their last wrap there, their alias (if they had one) is gone too; the next `/wr4pped:publish` asks again when this machine has no other publishes recorded. Sites that already showed a preview of the link (Slack, X and so on) may keep showing the old preview card for a while, which `wr4pped.dev` can't control.
- For `not_published`: there was nothing on `wr4pped.dev` for that kind and year under their account, so nothing changed there.
- That the temporary verification gist was deleted (or, if cleanup failed, the command to delete it).
- That their local data file is untouched.

## Error handling

Errors from `wr4pped.dev` are `{"error": {"code", "message"}}`; report the `message` along with the advice below. After any of these, the script has already deleted the verification gist (check its `cleanup:` line), and nothing is changed in `published.json`.

- **No `gh`, no `gh` auth, no `gist` scope, no `curl` or `jq`** → as in `/wr4pped:publish`, stop (Step 3).
- **`400 invalid_challenge`, `404 gist_not_found`** (verify) → re-run Step 5 once, which starts over with a fresh challenge; if it happens again, report it and stop.
- **`422 verification_failed`** (verify) → points to a server or `gh` problem: report the message and stop; don't loop.
- **`502 github_unavailable`** (verify) → `wr4pped.dev` couldn't reach GitHub; suggest retrying later and stop.
- **`401 invalid_code`** (unpublish) → the code expired (5 minutes) or was already used. Re-run Step 5 once; if it happens again, report it and stop.
- **`400 invalid_request`** (challenge) → this deployment of `wr4pped.dev` doesn't accept the `unpublish` action yet: report the message, tell the user unpublishing from the skill isn't available yet, and stop.
- **`400 invalid_request`** (unpublish) → most likely `wr4pped.dev` doesn't know the kind (the message says so): tell the user which kind was asked for and stop.
- **`409 conflict`** (unpublish) → a publish or unpublish of the same wrap raced; the script already retried once. Re-run Step 5 once more; if it persists, suggest retrying later.
- **`429 rate_limited`** (any step) → the script waits out a `Retry-After` of up to 60 seconds and retries once; if it still fails, tell the user how long to wait and stop.
- **`500 internal_error`, other 5xx, or a `curl` timeout** → `wr4pped.dev` is having trouble. Suggest retrying later; re-running is safe.
