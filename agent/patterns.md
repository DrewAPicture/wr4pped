---
purpose: Project-specific conventions; load before editing skills, scripts or templates
date: 2026-12-14
generated-by: gdc:analyze-repo
---

**Scripts live outside `SKILL.md`**, because Claude Code substitutes `$0`-`$9` and `$ARGUMENTS`
there (`skills/publish/scripts/lib/wr4pped-auth.sh:10`). Secrets reach `jq` by environment, not argv:
`creq=$(W4_A=$w4_action jq -nc '{action: env.W4_A}')` (`wr4pped-auth.sh:87`)

**Script errors end in a result token** that the `SKILL.md` acts on. Scripts set `result` and
`exit 0`; the exit trap deletes the gist and prints `result: <outcome>` (usage errors exit 64).
`[ "$http" = 200 ] || fail publish publish_failed` (`skills/publish/scripts/publish.sh:34`)

**The data blob holds no free text and no repo or org names** (`skills/github/SKILL.md:254`, `:274`).
Values are numbers, booleans, timestamps or enum IDs (login, time zone and language names are
strings); templates map IDs to labels, e.g. `'wlb-warrior': 'WLB WARRIOR'`
(`skills/github/references/templates/github.html:357`).

**Templates are filled by substitution, not regenerated** (`skills/github/SKILL.md:303`):
`<script type="application/json" id="wrapped-data">__DATA__</script>`
`wr4ppedNormalize()` is identical in all ten (canonical copy in wr4pped-web); the rest of each
script differs by theme, so a structural change is applied file by file.
Templates use no inline event handlers (nonce CSP on wr4pped.dev) and fit phone width (`SKILL.md:344`).
