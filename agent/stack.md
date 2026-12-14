---
purpose: Languages, runtime tools and architecture; load when starting any task
date: 2026-12-14
generated-by: gdc:analyze-repo
---
<!-- Sourced in part from README.md and skills/*/README.md -->

Claude Code plugin `wr4pped`. No package manifest, build step or installed dependencies.

| Area | What is used |
|------|--------------|
| Skills | Markdown `SKILL.md` files with YAML front matter; the agent executes the prose steps |
| Scripts | Bash (`skills/publish/scripts/`, `skills/unpublish/scripts/`) |
| Dashboards | Self-contained HTML, inline CSS and vanilla JS; Google Fonts stylesheets only |
| Data | JSON blob per login and year; shape in `skills/github/references/example.json` |
| Tools needed at run time | `gh` (`gist` scope to publish), `curl`, `jq`; `shasum` or `sha256sum` optional |
| Distribution | `.claude-plugin/` marketplace, or `npx skills add DrewAPicture/wr4pped --skill <name>` |
| Version | `.claude-plugin/plugin.json` |

Flow: `github` collects stats, writes JSON, fills a theme; `publish` uploads the JSON to wr4pped.dev.
The separate wr4pped-web repo renders that JSON with its own copy of the templates.
