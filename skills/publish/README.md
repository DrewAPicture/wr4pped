# publish

Publish your GitHub Wrapped dashboard to wr4pped.dev as a shareable link — without leaving Claude Code.

It proves to wr4pped.dev that you own your GitHub login using the `gh` CLI you're already logged in with: wr4pped.dev hands out a one-time challenge, the skill puts it in a temporary **secret** gist in your account, wr4pped.dev checks who owns that gist, and the skill deletes the gist again. Your `github` skill data blob is then uploaded straight to wr4pped.dev — it's never put in a gist. No browser, no wr4pped.dev login, no tokens kept.

## Usage

This skill is part of the `wr4pped` Claude Code plugin — see the repo root [README](../../README.md) for both ways to install it.

Once installed, invoke it in Claude Code as:

```
/wr4pped:publish [year]
```

`year` is optional — it defaults to the most recently completed calendar year.

This skill depends on `skills/github`'s output for the requested year. If you haven't run `/wr4pped:github [year]` yet, this skill runs it for you automatically before publishing.

## What you get

- **One command, no browser.** No gist URL to paste and no code to type in — this skill drives the whole flow.
- **A stable link per year.** Re-running this skill for the same year replaces the same wr4pped.dev page (`/<login>/gh/<year>`) rather than creating duplicates.
- **Nothing left behind.** The verification gist is secret, holds only the challenge text, and is deleted at the end of the run, whether the publish worked or not. If the run is killed while the gist is being created, its id was never printed, so it can't be deleted automatically: the skill then tells you how to find it (`gh gist list --secret`, look for the description `wr4pped.dev publish verification (temporary)`) and delete it.
- **Skips redundant publishes.** If nothing's changed since your last successful publish, the skill tells you and skips the network round-trip instead of re-publishing a no-op.

## Layout

```
skills/publish/
├── SKILL.md                      the skill definition Claude Code reads
├── references/
│   └── api.md                    the wr4pped.dev REST contract this skill calls
└── output/                       local record of the last publish per year (gitignored)
```

See `SKILL.md` for the full specification of the challenge, verification and publish steps.

## Requirements

- [Claude Code](https://claude.com/claude-code)
- [GitHub CLI](https://cli.github.com/) (`gh`), authenticated with the `gist` scope (`gh auth login`, or `gh auth refresh -h github.com -s gist` if already logged in without it)
- `curl` and [`jq`](https://jqlang.org/), used to call wr4pped.dev
- The `github` skill installed alongside this one, and its output for the year you're publishing (generated automatically if missing)
