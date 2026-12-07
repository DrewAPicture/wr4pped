# output/

This directory holds `gists.json`, a small local cache mapping `<login>-<year>` to the gist this skill created/updated for it (`gistId`, `gistUrl`, `description`, `contentHash`, `lastPublishedAt`, `wr4ppedUrl`).

This file is:
- **Not checked in.** Generated locally per run. See `.gitignore`.
- **Just a cache, not the source of truth.** GitHub's own gist list is authoritative — if this file is missing or stale, the skill falls back to scanning `gh gist list`/`gh api gists` and matching by description, then backfills this file.
- **Safe to delete.** Deleting it just costs one extra `gh` list call on the next run; nothing is lost.
