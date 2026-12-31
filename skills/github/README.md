# github

Your GitHub stats wrapped, in a dashboard with a random theme!

Pulls a full year of your own GitHub activity — commits, lines changed, PRs, reviews, languages, streaks, and more — and turns it into a shareable, interactive dashboard. Every run picks a theme at random, such as a *Hackers* (1995) terminal, a neon arcade cabinet, a New Year's Eve celebration (confetti included), an intentionally-garish 90s Geocities homepage, GitHub's own native dark mode, a mid-2000s social profile, a plain classified-ads listing, an old link-aggregator front page, a 1997 starfield homepage, or a neon light-grid.

## Usage

This skill is part of the `wr4pped` Claude Code plugin — see the repo root [README](../../README.md) for both ways to install it (as a standalone skill via `npx skills`, or as the full plugin via Claude Code's own marketplace mechanism).

Once installed, invoke it in Claude Code as:

```
/wr4pped:github [year]
```

`year` is optional — it defaults to the most recently completed calendar year. The dashboard is saved as `output/<login>-<year>.html` next to the skill, then the skill publishes it to wr4pped.dev as a shareable `wr4pped.dev/w/<id>` link with the [`publish`](../publish/) skill. The page is public: anyone with the link can see it, and wr4pped.dev's homepage can list it too, under your GitHub login or the alias you choose when publishing. The skill authenticates as whoever is logged into the `gh` CLI and reports on that account only; it never looks up another user's activity.

## What you get

- **Real numbers, not GitHub's public-profile estimate.** This skill pulls private-repo activity you can actually see, instead of the masked/undercounted totals GitHub shows on a public contribution graph.
- **A full year, accurately.** Every API call is paginated to completion — no sampling, no early cutoffs, even when that means more requests.
- **No repo or org names in the output.** Every stat is aggregated (counts, line totals, language weights) with nothing identifying a specific repository ever written into the data or shown on the dashboard.
- **A random theme each run.** The themes, along with how the stats are gathered, are downloaded from wr4pped.dev at the start of every run, so new themes and stats arrive without updating the skill. If the download fails, the copy in `references/` is used.
- **A top-five language breakdown**, work-life-balance, schedule and account-age badges, a contribution heatmap, and more.

## Layout

```
skills/github/
├── SKILL.md                     the skill definition Claude Code reads
├── scripts/fetch-spec.sh        downloads the current steps, example blob and templates
├── references/                   the copy used when the download fails
│   ├── steps.md                  how data is gathered, computed and rendered (Steps 3-9)
│   ├── example.json              the data schema, documented with placeholder values
│   └── templates/                the themed dashboard templates
└── output/                       generated per-run data (gitignored, not committed)
```

`SKILL.md` covers setup, guardrails and publishing; `references/steps.md` (or the downloaded copy, which wr4pped.dev serves from wr4pped-web's `skill-spec/github/`) has the full specification of how data is gathered, computed, and rendered.

## Requirements

- [Claude Code](https://claude.com/claude-code)
- [GitHub CLI](https://cli.github.com/) (`gh`), authenticated (`gh auth login`)
- For the automatic publish to wr4pped.dev: the [`publish`](../publish/) skill installed alongside, `gh` with the `gist` scope, and `curl` and `jq` (see its README).
