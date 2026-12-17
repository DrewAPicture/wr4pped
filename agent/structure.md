| Path | Contents |
|------|----------|
| `.claude-plugin/` | `plugin.json`, `marketplace.json` |
| `.claude/skills/review-loop/` | Maintainer-only PR review and merge process; outside the shipped `skills/` |
| `skills/github/` | `SKILL.md` (Steps 1, 2, 10, guardrails), `scripts/fetch-spec.sh`, and `references/` (`steps.md`, `example.json`, `templates/`): the fallback copy of what wr4pped.dev serves at `/skill/github/` |
| `skills/publish/` | `SKILL.md`, `scripts/publish.sh`, `scripts/lib/wr4pped-auth.sh`, `references/api.md` |
| `skills/unpublish/` | `SKILL.md`, `scripts/unpublish.sh`, `scripts/lib/wr4pped-auth.sh` (identical copy of publish's) |
| `skills/*/output/` | Per-user generated data; only its `README.md` is committed |

| Adding | Where |
|--------|-------|
| Skill | `skills/<name>/` with `SKILL.md` and `README.md`; list it in the root `README.md` |
| Theme | wr4pped-web `templates/github/` (served to every run), then copy into `skills/github/references/templates/` |
| Stat | wr4pped-web `skill-spec/github/` (`steps.md`, `example.json`), blob schema and templates; then copy into `skills/github/references/` |
| Data kind | `skills/<kind>/` writing `output/<login>-<year>.json` (`.gitignore` already covers everything in `skills/*/output/` but its `README.md`); see `skills/publish/SKILL.md` Step 1 |

`publish` and `unpublish` each ship `scripts/lib/wr4pped-auth.sh`, since either can be installed alone. Keep the two copies identical (`agent/commands.md`). `unpublish` reads and updates `../publish/output/published.json` only when wr4pped's `publish` is its sibling.
