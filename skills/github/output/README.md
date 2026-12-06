# output/

This directory holds the data this skill generates each time it runs: one `<login>-<year>.json` file per GitHub user/year, built from real GitHub activity.

These files are:
- **Not checked in.** They're generated locally per run and contain real (if aggregated/anonymized of repo names) activity data for whoever ran the skill. See `.gitignore`.
- **Reusable.** Re-rendering the same year in a different theme reads from the existing file here instead of re-querying GitHub, as long as it's still present.
- **Safe to delete.** Deleting a file just means the next run for that login/year re-fetches from GitHub instead of reusing cached data.

For the exact schema these files follow, see `references/example.json`.
