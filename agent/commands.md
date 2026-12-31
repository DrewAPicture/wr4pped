There is no build, test suite, linter config or CI. Checks are manual.

| Task | Command or method |
|------|-------------------|
| Validate JSON | `jq . .claude-plugin/*.json skills/github/references/example.json` |
| Syntax-check a script | `bash -n <script.sh>` (and `shellcheck` if installed) |
| Check the auth library copies match | `diff skills/publish/scripts/lib/wr4pped-auth.sh skills/unpublish/scripts/lib/wr4pped-auth.sh` |
| Check the fallback copy | `diff -r` wr4pped-web's `skill-spec/github/` and `templates/github/` against `skills/github/references/` |
| Check a `SKILL.md` | Front matter parses and `name` matches the folder |
| Check `gh` changes | Run only `gh api -X GET` calls and GraphQL `query` calls; the rest can write |
| Run the skills | `/wr4pped:github [year]`, `/wr4pped:unpublish [year]`; `publish` has no slash command (`user-invocable: false`), so ask for it in words |

Preview a theme with sample data, then open it in a headless browser and check for console errors:

```bash
node -e 'const f=require("fs"),[t,d,o]=process.argv.slice(1);f.writeFileSync(o,f.readFileSync(t,"utf8").replace("__DATA__",()=>f.readFileSync(d,"utf8")))' \
  skills/github/references/templates/github.html skills/github/references/example.json <out.html>
```

`publish.sh` and `unpublish.sh` act on the live wr4pped.dev and the logged-in GitHub account.
`/wr4pped:github` also publishes there, without asking, when it finishes unless told to keep it
local (`skills/github/SKILL.md` Step 10). To verify a change, use the sample-data preview.
PR review and merge steps, and changes that need the owner's OK: `.claude/skills/review-loop/SKILL.md`.
