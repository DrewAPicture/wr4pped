# output/

This directory holds the data this skill generates each time it runs: one `<login>-<year>.json` data blob per GitHub user/year, built from real GitHub activity, plus the `<login>-<year>.html` dashboard rendered from it. The blob and the dashboard hold aggregated activity and no repo, org or gist names. The blob is the only file that's ever published: the last step sends it, and nothing else, to wr4pped.dev through the `publish` skill.

While a run gathers activity, this directory also holds working files that **do** contain repo names: the commit-search pages (`<login>-<year>-commits-<date>.json`) and `.ghr-out`, the last raw GitHub response. They stay on your machine and are never published. The steps delete them once the blob is written. If a run stops before that, they stay until the next run for the same login and year fetches from GitHub again, which deletes them before its first call (a run that reuses the cached blob leaves them), or until you delete them yourself.

These files are:
- **Not checked in.** They're generated locally per run. See `.gitignore`.
- **Reusable.** If a data blob for a given login/year already exists, the skill offers to reuse it instead of re-querying GitHub. It always asks first rather than reusing silently, so you'll see a prompt naming how old the cached data is before it's used.
- **Safe to delete.** Deleting a blob just means the next run for that login/year re-fetches from GitHub instead of reusing cached data.

It also holds `.spec/`, the last steps, example blob and templates downloaded from wr4pped.dev (see `scripts/fetch-spec.sh`). Deleting it is safe too: the next run downloads it again.

For the exact schema these files follow, see `.spec/example.json` (or `references/example.json`, the bundled copy).
