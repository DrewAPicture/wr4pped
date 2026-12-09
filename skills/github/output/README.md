# output/

This directory holds the data this skill generates each time it runs: one `<login>-<year>.json` data file per GitHub user/year, built from real GitHub activity, plus the `<login>-<year>.html` dashboard rendered from it.

These files are:
- **Not checked in.** They're generated locally per run and contain real (if aggregated/anonymized of repo names) activity data for whoever ran the skill. See `.gitignore`.
- **Reusable.** If a file for a given login/year already exists, the skill offers to reuse it instead of re-querying GitHub — it always asks first rather than reusing silently, so you'll see a prompt naming how old the cached data is before it's used.
- **Safe to delete.** Deleting a file just means the next run for that login/year re-fetches from GitHub instead of reusing cached data.

For the exact schema these files follow, see `references/example.json`.
