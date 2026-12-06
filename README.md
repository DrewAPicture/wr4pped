# wr4pped

Your stats wrapped, in a dashboard with a random theme!

A Claude Code plugin collecting skills that turn a year of activity into a shareable, interactive dashboard. Each skill lives under `skills/<name>/` with its own `SKILL.md` and README, and is invoked as `/wr4pped:<name>`.

## Skills

- **[`github`](skills/github/)** — your GitHub year in review: commits, lines changed, PRs, reviews, languages, streaks, and more, rendered in one of five random themes. Invoke as `/wr4pped:github`.

## Usage

There are two ways to install this, depending on what you want.

### Option A: install the plugin (recommended)

This gets you the full plugin experience, including the `/wr4pped:github` slash command. In a Claude Code session:

```
/plugin marketplace add ajaynes-godaddy/wr4pped
/plugin install wr4pped@wr4pped
```

Then, in Claude Code:

```
/wr4pped:github [year]
```

### Option B: install just the skill with `npx skills`

[`npx skills`](https://github.com/vercel-labs/skills) doesn't know about plugins — it only discovers and installs individual skills. This repo currently has one skill, `github`, so this works too:

```bash
npx skills add ajaynes-godaddy/wr4pped --skill github
```

With this path, invoke the skill however `npx skills` surfaces installed skills for your setup (not as `/wr4pped:github`, since that slash-command form only exists for plugins installed via Option A).

See that skill's own README (linked above) for details on what it does and how it works.

## Requirements

- [Claude Code](https://claude.com/claude-code)
- Per-skill requirements noted in each skill's own README (e.g. `github` needs the [GitHub CLI](https://cli.github.com/), authenticated)
