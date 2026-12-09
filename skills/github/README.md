# github

Your GitHub stats wrapped, in a dashboard with a random theme!

Pulls a full year of your own GitHub activity — commits, lines changed, PRs, reviews, languages, streaks, and more — and turns it into a shareable, interactive dashboard. Every run picks a random theme: a *Hackers* (1995) terminal, a neon arcade cabinet, a New Year's Eve celebration (confetti included), an intentionally-garish 90s Geocities homepage, or GitHub's own native dark mode.

## Usage

This skill is part of the `wr4pped` Claude Code plugin — see the repo root [README](../../README.md) for both ways to install it (as a standalone skill via `npx skills`, or as the full plugin via Claude Code's own marketplace mechanism).

Once installed, invoke it in Claude Code as:

```
/wr4pped:github [year]
```

`year` is optional — it defaults to the most recently completed calendar year. The dashboard is saved as `output/<login>-<year>.html` next to the skill, then the skill publishes it to wr4pped.dev as a shareable `wr4pped.dev/w/<id>` link with the [`publish`](../publish/) skill, unless you ask it to keep things local. The skill authenticates as whoever is logged into the `gh` CLI and reports on that account only; it never looks up another user's activity.

## What you get

- **Real numbers, not GitHub's public-profile estimate.** This skill pulls private-repo activity you can actually see, instead of the masked/undercounted totals GitHub shows on a public contribution graph.
- **A full year, accurately.** Every API call is paginated to completion — no sampling, no early cutoffs, even when that means more requests.
- **No repo or org names in the output.** Every stat is aggregated (counts, line totals, language weights) with nothing identifying a specific repository ever written into the data or shown on the dashboard.
- **Five themes, picked at random each run** — see `references/templates/` for all five, fully self-contained HTML files.
- **A clickable language breakdown**, an AI co-authorship table (Individual / Claude / Cursor / Codex), work-life-balance and schedule badges, a contribution heatmap, and more.

## Layout

```
skills/github/
├── SKILL.md                     the skill definition Claude Code reads
├── references/
│   ├── example.json              the data schema, documented with placeholder values
│   └── templates/                the five themed dashboard templates
└── output/                       generated per-run data (gitignored, not committed)
```

See `SKILL.md` for the full specification of how data is gathered, computed, and rendered.

## Requirements

- [Claude Code](https://claude.com/claude-code)
- [GitHub CLI](https://cli.github.com/) (`gh`), authenticated (`gh auth login`)
- For the automatic publish to wr4pped.dev: the [`publish`](../publish/) skill installed alongside, `gh` with the `gist` scope, and `curl` and `jq` (see its README). Say "local only" to skip publishing.
