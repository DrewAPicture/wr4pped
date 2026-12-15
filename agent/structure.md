| Path | Contents |
|------|----------|
| `.claude-plugin/` | `plugin.json`, `marketplace.json` |
| `.claude/skills/review-loop/` | Maintainer-only PR review and merge process; outside the shipped `skills/` |
| `skills/github/` | `SKILL.md` (Steps 1, 2, 10, guardrails), `scripts/fetch-spec.sh`, and `references/` (`steps.md`, `example.json`, `templates/`): the fallback copy of what wr4pped.dev serves at `/skill/github/` |
| `skills/publish/` | `SKILL.md`, `scripts/publish.sh`, `scripts/lib/wr4pped-auth.sh`, `references/api.md` |
| `skills/unpublish/` | `SKILL.md`, `scripts/unpublish.sh` |
| `skills/*/output/` | Per-user generated data; only its `README.md` is committed |

| Adding | Where |
|--------|-------|
| Skill | `skills/<name>/` with `SKILL.md` and `README.md`; list it in the root `README.md` |
| Theme | wr4pped-web `templates/github/` (served to every run), then copy into `skills/github/references/templates/` |
| Stat | wr4pped-web `skill-spec/github/` (`steps.md`, `example.json`), blob schema and templates; then copy into `skills/github/references/` |
| Data kind | `skills/<kind>/` writing `output/<login>-<year>.json`, with those files added to `.gitignore`; see `skills/publish/SKILL.md` Step 1 |

`unpublish` sources `../publish/scripts/lib/wr4pped-auth.sh`, so the two folders stay siblings.
