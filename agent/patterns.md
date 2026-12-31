**Scripts live outside `SKILL.md`**, because Claude Code substitutes `$0`-`$9` and `$ARGUMENTS`
there (`skills/publish/scripts/lib/wr4pped-auth.sh:15`). Secrets reach `jq` by environment, not argv:
`creq=$(W4_A=$w4_action jq -nc '{action: env.W4_A}')` (`wr4pped-auth.sh:133`)

**Script errors end in a result token** that the `SKILL.md` acts on. Scripts set `result` and
`exit 0`; the exit trap deletes the gist and prints `result: <outcome>` (usage errors exit 64).
`[ "$http" = 200 ] || fail publish publish_failed` (`skills/publish/scripts/publish.sh:37`)
Replies from wr4pped.dev are format-checked before use (hex tokens, logins, `/w/<id>` links, booleans), and any
text from the server or `gh` is printed only through `clean` (one line, no control characters, length-capped).

**The data blob holds no free text and no repo or org names** (`skills/github/references/steps.md`, Step 5).
Values are numbers, booleans, timestamps or enum IDs (login, time zone and language names are
strings); templates map IDs to labels, e.g. `'wlb-warrior': 'WLB WARRIOR'`
(`skills/github/references/templates/github.html:366`).

**Templates are filled by substitution, not regenerated** (`skills/github/references/steps.md`, Step 7):
`<script type="application/json" id="wrapped-data">__DATA__</script>`
`wr4ppedNormalize()` is identical in every template (canonical copy in wr4pped-web); the rest of each
script differs by theme, so a structural change is applied file by file.
Templates use no inline event handlers (nonce CSP on wr4pped.dev) and fit phone width (`steps.md`, Step 7).

**Steps 3-9 of the github skill are downloaded every run** from wr4pped.dev by
`skills/github/scripts/fetch-spec.sh`; `skills/github/references/` is only the fallback.
The canonical `steps.md`, `example.json` and templates live in wr4pped-web
(`skill-spec/github/`, `templates/github/`). Change them there and copy them here unchanged.
`fetch-spec.sh` only accepts a `steps.md` that has every section `SKILL.md` hands over to ("Reusing a cached
file", Steps 3-9, `### 5a.`), so keep those headings stable in wr4pped-web. `SKILL.md` keeps the guardrails the downloaded steps can't override; changes to it need a plugin
release, which users rarely install, so avoid them.

**Users see two commands**, `/wr4pped:github` and `/wr4pped:unpublish`. `publish` is `user-invocable: false`: `github` starts it, or
Claude does when asked in words. Don't show users "kind" or tell them to run `/wr4pped:publish`. Keep the text `/wr4pped:publish` in
`publish`'s `description`, though: `github` and `unpublish` (older installed copies too) look for it to recognise wr4pped's `publish`.
