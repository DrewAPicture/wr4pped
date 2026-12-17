# publish

Publish a wr4pped dashboard (GitHub Wrapped today) to wr4pped.dev as a shareable link — without leaving Claude Code. Data skills such as `github` run it for you when they finish.

It proves to wr4pped.dev that you own your GitHub login using the `gh` CLI you're already logged in with: wr4pped.dev hands out a one-time challenge, the skill puts it in a temporary **secret** gist in your account, wr4pped.dev checks who owns that gist, and the skill deletes the gist again. The data skill's blob is then uploaded straight to wr4pped.dev — it's never put in a gist. No browser, no wr4pped.dev login, no tokens kept.

## Usage

This skill is part of the `wr4pped` Claude Code plugin — see the repo root [README](../../README.md) for both ways to install it.

Once installed, invoke it in Claude Code as:

```
/wr4pped:publish [kind] [year]
```

Both are optional and can come in either order. `kind` names the data skill whose output to publish and defaults to `github`, the only kind so far. `year` defaults to the most recently completed calendar year.

This skill publishes that data skill's output for the requested year. If you haven't run it yet (for example `/wr4pped:github [year]`), this skill runs it for you automatically before publishing.

## What you get

- **One command, no browser.** No gist URL to paste and no code to type in — this skill drives the whole flow.
- **A stable link per year, without your username in it.** Your page lives at `wr4pped.dev/w/<id>`, where `<id>` is 8 random characters. Re-running this skill for the same kind and year replaces the same page, at the same link, rather than creating duplicates.
- **Your login or an alias.** The first time you publish from a machine, the skill asks whether your wraps should show your GitHub login or an alias. An alias hides your login and GitHub picture on your pages, their preview images and the wr4pped.dev homepage, for every year you've published; wr4pped.dev remembers it, so later publishes keep it without asking. Ask the skill to "change my alias" or "use my login" any time. It hides the name, not the activity: someone comparing your stats with GitHub could still work out who you are.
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
└── output/                       local record of the last publish per kind and year (gitignored)
```

See `SKILL.md` for the full specification of the challenge, verification and publish steps.

## Requirements

- [Claude Code](https://claude.com/claude-code)
- [GitHub CLI](https://cli.github.com/) (`gh`), authenticated with the `gist` scope (`gh auth login`, or `gh auth refresh -h github.com -s gist` if already logged in without it)
- `curl` and [`jq`](https://jqlang.org/), used to call wr4pped.dev
- The data skill for the kind you're publishing (`github`) installed alongside this one, and its output for that year (generated automatically if missing)
