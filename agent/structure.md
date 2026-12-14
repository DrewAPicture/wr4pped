---
purpose: Directory layout and where new code goes; load when navigating or adding files
date: 2026-12-14
generated-by: gdc:analyze-repo
---

| Path | Contents |
|------|----------|
| `.claude-plugin/` | `plugin.json`, `marketplace.json` |
| `.claude/skills/review-loop/` | Maintainer-only PR review and merge process; outside the shipped `skills/` |
| `skills/github/` | `SKILL.md`, `references/example.json`, `references/templates/` (ten themes) |
| `skills/publish/` | `SKILL.md`, `scripts/publish.sh`, `scripts/lib/wr4pped-auth.sh`, `references/api.md` |
| `skills/unpublish/` | `SKILL.md`, `scripts/unpublish.sh` |
| `skills/*/output/` | Per-user generated data; only its `README.md` is committed |

| Adding | Where |
|--------|-------|
| Skill | `skills/<name>/` with `SKILL.md` and `README.md`; list it in the root `README.md` |
| Theme | `skills/github/references/templates/`, plus the pool in `skills/github/SKILL.md` Step 5a |
| Stat | `skills/github/SKILL.md` Steps 3-5 and 7, `example.json`, all templates, wr4pped-web |
| Data kind | `skills/<kind>/` writing `output/<login>-<year>.json`, with those files added to `.gitignore`; see `skills/publish/SKILL.md` Step 1 |

`unpublish` sources `../publish/scripts/lib/wr4pped-auth.sh`, so the two folders stay siblings.
