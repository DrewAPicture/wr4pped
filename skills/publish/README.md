# publish

Publish a wr4pped dashboard (GitHub Wrapped today) to wr4pped.dev as a shareable link — without leaving Claude Code. `/wr4pped:github` runs it for you when it finishes, so there's no command to type.

It proves to wr4pped.dev that you own your GitHub login using the `gh` CLI you're already logged in with: wr4pped.dev hands out a one-time challenge, the skill puts it in a temporary **secret** gist in your account, wr4pped.dev checks who owns that gist, and the skill deletes the gist again. The data skill's blob is then uploaded straight to wr4pped.dev — it's never put in a gist. No browser, no wr4pped.dev login, no tokens kept.

## Usage

This skill is part of the `wr4pped` Claude Code plugin — see the repo root [README](../../README.md) for both ways to install it.

It isn't in the slash menu. `/wr4pped:github` starts it at the end of a run, and you can ask Claude for it in your own words:

- "Publish my 2025 wrap", if a publish failed or the wrap never got published
- "Publish my 2025 wrap again anyway", if it says nothing has changed
- "Change my alias" or "use my GitHub login"

If you don't name a year, it's the year of the wrap you were just working on, or else the most recently completed calendar year. Changing your alias updates the wrap you published last. If you haven't made that year's wrap yet, Claude makes it first, then publishes it.

## What you get

- **No browser.** No gist URL to paste and no code to type in — this skill drives the whole flow.
- **A stable link per year, without your username in it.** Your page lives at `wr4pped.dev/w/<id>`, where `<id>` is 8 random characters. Publishing the same year again replaces the same page, at the same link, rather than creating duplicates.
- **Your login or an alias.** The first time you publish from a machine, the skill asks whether your wraps should show your GitHub login or an alias. An alias hides your login and GitHub picture on your pages, their preview images and the wr4pped.dev homepage, for every year you've published; wr4pped.dev remembers it, so later publishes keep it without asking. Ask Claude to "change my alias" or "use my login" any time. It hides the name, not the activity: someone comparing your stats with GitHub could still work out who you are.
- **Nothing left behind.** The verification gist is secret, holds only the challenge text, and is deleted at the end of the run, whether the publish worked or not. That includes a run stopped with Ctrl-C while the gist is being created: the script then finds that run's gist in your account and deletes it. Only a run killed outright can leave it behind; the skill then tells you how to find it (`gh gist list --secret`, look for the description `wr4pped.dev publish verification (temporary)`) and delete it.
- **Skips redundant publishes.** If nothing's changed since your last successful publish, the skill tells you and skips the network round-trip instead of re-publishing a no-op.

## Layout

```
skills/publish/
├── SKILL.md                      the skill definition Claude Code reads
├── scripts/
│   ├── publish.sh                the publish script SKILL.md runs
│   └── lib/wr4pped-auth.sh       the challenge, gist and verify steps (unpublish ships an identical copy)
├── references/
│   └── api.md                    the wr4pped.dev REST contract this skill calls
└── output/                       local record of the last publish per wrap (gitignored)
```

See `SKILL.md` for the full specification of the challenge, verification and publish steps.

## Requirements

- [Claude Code](https://claude.com/claude-code)
- [GitHub CLI](https://cli.github.com/) (`gh`), authenticated with the `gist` scope (`gh auth login`, or `gh auth refresh -h github.com -s gist` if already logged in without it)
- `curl` and [`jq`](https://jqlang.org/), used to call wr4pped.dev
- The [`github`](../github/) skill installed alongside this one, and its output for that year (generated automatically if missing)
