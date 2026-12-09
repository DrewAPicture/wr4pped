# output/

This directory holds `published.json`, a small local record of this skill's successful publishes, keyed `<kind>/<login>-<year>` (for example `github/octocat-2026`). Each entry has only:

- `wr4ppedUrl` — the shareable wr4pped.dev link,
- `lastPublishedAt` — when wr4pped.dev accepted the publish (its `importedAt`),
- `contentHash` — the SHA-256 of the JSON file that was published (left out when neither `shasum` nor `sha256sum` is installed; the skill then never skips a publish).

An entry is written only after wr4pped.dev accepts a publish, so it describes what's live there. The skill uses it to skip re-publishing data that hasn't changed. It never holds the challenge secret, the publish code, or any gist id (the verification gist is deleted at the end of each run).

This file is:
- **Not checked in.** Generated locally per run. See `.gitignore`.
- **Just a cache, not the source of truth.** It only knows about publishes from this machine; wr4pped.dev itself is authoritative.
- **Safe to delete.** The next run then publishes to wr4pped.dev again even if the data hasn't changed, which replaces the same page; nothing else is affected.
