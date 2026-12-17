# unpublish

Take one of your wraps down from wr4pped.dev, without leaving Claude Code. Its `wr4pped.dev/w/<id>` link stops working straight away.

It proves you own your GitHub login the same way the [`publish`](../publish/) skill does: wr4pped.dev hands out a one-time challenge for unpublishing, the skill puts it in a temporary **secret** gist in your account, wr4pped.dev checks who owns that gist, and the skill deletes the gist again. A challenge issued for unpublishing can only unpublish, and one issued for publishing can only publish.

## Usage

This skill is part of the `wr4pped` Claude Code plugin — see the repo root [README](../../README.md) for both ways to install it. It works on its own, but if you also install the `publish` skill it keeps `publish`'s local record of your publishes up to date.

```
/wr4pped:unpublish [kind] [year]
```

Both are optional and can come in either order. `kind` defaults to `github`, and `year` to the most recently completed calendar year. The skill always asks you to confirm before taking anything down.

## What happens

- **The wrap is deleted, not hidden.** Its data is removed from wr4pped.dev, the link 404s, and it leaves the homepage ticker. Publishing the same year again later works, but gets a new link.
- **Your local data is untouched.** The data skill's JSON file stays where it is, so you can publish it again whenever you like.
- **Nothing left behind.** The verification gist is deleted at the end of the run, whether the unpublish worked or not.
- **Previews may linger.** Sites that already unfurled the link (Slack, X and so on) cache their preview card on their side for a while.

## Layout

```
skills/unpublish/
├── SKILL.md                      the skill definition Claude Code reads
└── scripts/
    ├── unpublish.sh              the unpublish script SKILL.md runs
    └── lib/wr4pped-auth.sh       the challenge, gist and verify steps (an identical copy of publish's)
```

The wr4pped.dev endpoints are described in [`../publish/references/api.md`](../publish/references/api.md).
