---
purpose: GitHub and wr4pped.dev connections; load when touching data fetching, auth or publishing
date: 2026-12-14
generated-by: gdc:analyze-repo
---
<!-- Sourced in part from skills/publish/references/api.md -->

```mermaid
graph LR
  github[github skill] -->|gh api| GH[GitHub]
  publish[publish / unpublish] -->|secret gist via gh| GH
  publish -->|curl| W[wr4pped.dev]
  W -->|reads gist owner| GH
```

| Integration | Purpose | Client | Config | Access pattern |
|-------------|---------|--------|--------|----------------|
| GitHub GraphQL and Search | Yearly activity stats | `gh api` | `gh` login | Read-only; Search is 30/min, 1000 results per query |
| GitHub Gists | Identity proof | `gh gist create` | `gist` scope | Temporary secret gist, deleted on exit |
| wr4pped.dev | Publish, unpublish | `curl`, `jq` | `w4_base`, hardcoded | Challenge, verify, then `POST /api/wraps[/unpublish]` |

Contract (endpoints, error codes): `skills/publish/references/api.md`.
