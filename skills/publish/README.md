# publish

Publish your GitHub Wrapped dashboard to wr4pped.dev as a shareable link — without leaving Claude Code.

Creates/updates a public gist with the `github` skill's data blob, authenticates to wr4pped.dev via GitHub's OAuth device flow (the same UX as `gh auth login` — a short code, a URL to open, then it polls until approved), and links the gist to your wr4pped.dev account.

## Usage

This skill is part of the `wr4pped` Claude Code plugin — see the repo root [README](../../README.md) for both ways to install it.

Once installed, invoke it in Claude Code as:

```
/wr4pped:publish [year]
```

`year` is optional — it defaults to the most recently completed calendar year.

This skill depends on `skills/github`'s output for the requested year. If you haven't run `/wr4pped:github [year]` yet, this skill runs it for you automatically before publishing.

## What you get

- **One command, no browser copy-paste.** No need to manually paste a gist URL into the wr4pped.dev dashboard — this skill drives the whole flow.
- **A stable link per year.** Re-running this skill for the same year updates the same gist and the same wr4pped.dev page (`/<login>/gh/<year>`) rather than creating duplicates.
- **Skips redundant publishes.** If nothing's changed since your last successful publish, the skill tells you and skips the network round-trip instead of re-publishing a no-op.

## Layout

```
skills/publish/
├── SKILL.md                      the skill definition Claude Code reads
├── references/
│   └── api.md                    the wr4pped.dev REST contract this skill calls
└── output/                       runtime state cache (gitignored, not committed)
```

See `SKILL.md` for the full specification of the gist and device-flow steps.

## Requirements

- [Claude Code](https://claude.com/claude-code)
- [GitHub CLI](https://cli.github.com/) (`gh`), authenticated with the `gist` scope (`gh auth login`, or `gh auth refresh -h github.com -s gist` if already logged in without it)
- `curl` and [`jq`](https://jqlang.org/), used to call wr4pped.dev without printing the access token
- The `github` skill installed alongside this one, and its output for the year you're publishing (generated automatically if missing)
