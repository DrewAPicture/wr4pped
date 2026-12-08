---
name: review-loop
description: Maintainer tool for the DrewAPicture/wr4pped repo only. Runs a wr4pped PR through the review loop. Each round uses the code-review skill, then fixes critical and important findings, and rounds repeat until one comes back clean. Then merge. Use only when working in the wr4pped repo and asked to "run it through the review loop".
---

# The review loop

Adapted from the loop Drew uses on ishList. If Drew says "run it through the review loop", that also approves the merge at the end. Nothing else needs asking, except the items under "Stop and ask Drew".

This repo is a Claude Code plugin: the shipped skills live in `skills/<name>/` (`SKILL.md`, `README.md`, `references/`), and `.claude-plugin/` holds the plugin and marketplace manifests. This `review-loop` skill lives in `.claude/skills/` so the plugin (README Option A, which loads `skills/`) doesn't ship it. `npx skills` (README Option B) also scans `.claude/skills/`, so it can still list this skill to someone installing from the repo without `--skill github`. That's why its description limits it to this repo.

## Steps

1. **Start from a working PR.** There is no test suite or CI, so the fast checks are manual. Before pushing, run what applies to the change:
   - `.claude-plugin/*.json` and any changed `references/*.json`: parse with `node -e 'JSON.parse(require("fs").readFileSync(process.argv[1]))' <file>` (or `jq . <file>`).
   - Changed `SKILL.md`: the YAML front matter still parses, and `name` matches the skill's folder.
   - Changed theme templates (`skills/<name>/references/templates/*.html`): fill each changed template (all five when the shared data-binding JS or DOM changes, since SKILL.md Step 7 keeps them identical) with that skill's `references/example.json` the way `SKILL.md` describes, open it in a headless browser, and check it renders with no console errors.
   - Changed `gh` commands or GraphQL queries in a `SKILL.md`: once you've read them, run the read-only ones for real against the reviewer's own account and check the output shape still matches what later steps expect. Only two kinds count as read-only: `gh api -X GET ...`, and `gh api graphql` with a `query` (no `mutation`). Plain `gh api` with `-f`/`-F`/`--input` and no `-X GET` sends a POST, and other `gh` subcommands (`gh gist create`, `gh repo create`, `gh pr merge` and so on) can write, so treat all of those as writes. Never run a command that writes; stop and ask Drew instead.
2. **Each round runs in a subagent.** Give it the PR number, the branch, what the PR does, these rules and the "Stop and ask Drew" section. It runs the `code-review` skill at level `high` on the diff against `origin/main`, after a `git fetch origin`. Every finding code-review marks important stays important. Since most of this repo is instructions for an agent, a finding also counts as important when it would make the skill produce wrong numbers, skip data, break a template, contradict another step, or put repo or org names or other private data into the published dashboard or the cached JSON (SKILL.md Step 5 promises the blob holds no repo or org names).
3. **The same subagent fixes every critical or important finding.** It checks that each one is real. If the fix falls under "Stop and ask Drew", it doesn't make it and reports the finding instead. Otherwise it fixes it, re-runs the checks from step 1 on what it touched, then commits and pushes to the PR branch. It reports the findings and the fixes, the findings it rejected as not real (with why), lists the nits and optional findings without fixing them, and gives the pushed SHA, or says nothing changed. If it reported a stop-and-ask finding, the main agent pauses the loop and asks Drew before starting another round. If Drew decides not to change it (keep the current behaviour, or defer it), pass that decision to every later round's subagent, which lists that finding as decided by Drew instead of reporting it again.
4. **Start a new round on the new head.** The loop ends when a round on the final commit finds no confirmed critical or important finding (ones the subagent checked and rejected as not real, and ones Drew decided not to change, don't count). A round that pushed fixes never counts as the clean round.
5. **Security-sensitive PRs also get one `security-review` pass.** That means PRs that change which `gh` commands a skill runs or what auth it needs, what private-repo or work-account data ends up in the published output or the cached JSON, or how templates insert user data into HTML (escaping, scripts, outside URLs). Run it before the loop ends, in a round's subagent or the main agent. Real findings from it get fixed the same way, and any push from it sends the loop back to step 4 for a new round on the new head.
6. **Stop after 8 rounds.** If round 8 still finds important issues, stop and ask Drew, with the open findings.
7. **Bring the final head up to date.** Run `git fetch origin`. If `origin/main` has moved, merge it into the branch, re-run the step 1 checks and push the merge commit, since GitHub squashes the pushed head. If the merge had conflicts, or `origin/main`'s new commits touch any file the PR touches (root files such as `README.md` included) or any file in a folder the PR touches (the same `skills/<name>/`, `.claude-plugin/` or `.claude/skills/<name>/`, since a template and the `SKILL.md` or `example.json` it binds to can break each other from different files), run one more round on it (back to step 4). Never rebase or force-push. The final head is the clean commit, or a merge of `origin/main` right after it that touched none of those files or folders.
8. **Squash-merge the PR into `main`**, matching the repo's history, with `gh pr merge <PR> --squash --match-head-commit <final-head-SHA>` so nothing pushed after the last review gets merged. If the PR head has moved past the final head, go back to step 4. Then tell Drew the number of rounds, the important fixes in plain words, and any nits left open.

## Stop and ask Drew

- **A security finding whose fix is a judgement call.** Fix it yourself only when the fix is clearly right.
- **A fix that would change product behaviour**, such as which stats a skill reports, how it counts them, which account or data it reads, or what goes in the published dashboard. Put the choice to Drew instead of deciding.
- **Plugin manifests.** Any edit to `.claude-plugin/plugin.json` or `.claude-plugin/marketplace.json` (name, version, source) changes what users install, so it needs Drew's explicit OK, even mid-loop.
- **The data blob's shape.** A change to the JSON a skill writes (`references/example.json` and the fields `SKILL.md` documents) also breaks wr4pped-web, which renders that JSON. Ask Drew before changing it, and flag that wr4pped-web needs a matching PR.

## Keeping wr4pped-web in sync

wr4pped-web keeps its own copy of each skill's theme templates in `templates/<skill>/`. When a PR changes `skills/<name>/references/templates/`, say in the final report that the same change needs a PR in wr4pped-web.

## Reporting

- **Progress:** keep the thread checklist current with the round count and the important fixes so far, for example "Review-and-fix loop on PR #5 (round 3 running, 4 important fixes so far)".

## Past runs

| PR | What | Rounds | Important fixes |
| --- | --- | --- | --- |
