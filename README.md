# wr4pped

Your stats wrapped, in a dashboard with a random theme!

A Claude Code plugin collecting skills that turn a year of activity into a shareable, interactive dashboard. Each skill lives under `skills/<name>/` with its own `SKILL.md` and README.

## Commands

- **[`github`](skills/github/)** — your GitHub year in review: commits, lines changed, PRs, reviews, languages, streaks, and more, rendered in a random theme. Its steps and themes are downloaded from wr4pped.dev on each run, so they stay current without updating the skill. When it finishes, it publishes the dashboard to [wr4pped.dev](https://wr4pped.dev) as a shareable `wr4pped.dev/w/<id>` link, unless you ask to keep it local. Invoke as `/wr4pped:github [year]`.
- **[`unpublish`](skills/unpublish/)** — take a published wrap down from wr4pped.dev, so its link stops working. Always asks you to confirm before deleting anything. Invoke as `/wr4pped:unpublish [year]`.

Publishing is handled by a third skill, [`publish`](skills/publish/), which `github` runs for you. It has no slash command, but you can ask Claude for it: "publish my 2025 wrap" if you kept one local or a publish failed, or "change my alias" to change the name your wraps show. It proves your GitHub identity with a temporary secret gist (deleted straight away) and sends the data directly to wr4pped.dev, which needs the [GitHub CLI](https://cli.github.com/) logged in with the `gist` scope.

## Usage

There are two ways to install this, depending on what you want.

### Option A: install the plugin (recommended)

This gets you the full plugin experience, including the `/wr4pped:github` and `/wr4pped:unpublish` slash commands. In a Claude Code session:

```
/plugin marketplace add DrewAPicture/wr4pped
/plugin install wr4pped@wr4pped
```

Then, in Claude Code:

```
/wr4pped:github [year]
/wr4pped:unpublish [year]
```

### Option B: install just a skill with `npx skills`

[`npx skills`](https://github.com/vercel-labs/skills) doesn't know about plugins — it only discovers and installs individual skills. This repo has three skills, `github`, `publish` and `unpublish`, so this works too:

```bash
npx skills add DrewAPicture/wr4pped --skill github
npx skills add DrewAPicture/wr4pped --skill publish
npx skills add DrewAPicture/wr4pped --skill unpublish
```

Install `github` and `publish` together to get a shareable link: `github` makes the dashboard and `publish` puts it on wr4pped.dev. `unpublish` works on its own, and keeps `publish`'s local record up to date when both are installed.

With this path, invoke a skill however `npx skills` surfaces installed skills for your setup (not as `/wr4pped:github` or `/wr4pped:unpublish`, since that slash-command form only exists for plugins installed via Option A).

See each skill's own README (linked above) for details on what it does and how it works.

## Requirements

- [Claude Code](https://claude.com/claude-code)
- Per-skill requirements noted in each skill's own README (e.g. `github` needs the [GitHub CLI](https://cli.github.com/), authenticated)
