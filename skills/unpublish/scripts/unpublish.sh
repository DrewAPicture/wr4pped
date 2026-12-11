#!/usr/bin/env bash
# wr4pped unpublish: proves GitHub identity to wr4pped.dev with a temporary secret gist, then
# asks it to take down that account's wrap of one kind and year.
# Usage: unpublish.sh <kind> <login> <year>
# The identity proof (challenge, gist, verify, cleanup) is the publish skill's
# scripts/lib/wr4pped-auth.sh, so the publish skill must be installed next to this one. Kept
# out of SKILL.md on purpose: Claude Code substitutes $0-$9 and $ARGUMENTS in a skill's
# SKILL.md with the skill's arguments.
if [ "$#" -ne 3 ]; then echo "usage: <kind> <login> <year>"; exit 64; fi
kind=$1; want=$2; year=$3
lib="$(dirname "$0")/../../publish/scripts/lib/wr4pped-auth.sh"
if [ ! -f "$lib" ]; then echo "error: the publish skill isn't installed next to this one ($lib is missing)"; exit 64; fi
# shellcheck source=../../publish/scripts/lib/wr4pped-auth.sh
. "$lib"
case "$year" in [0-9][0-9][0-9][0-9]) ;; *) echo "error: year must be four digits"; exit 64 ;; esac
case "$kind" in ''|*[!a-z0-9-]*) echo "error: kind must be lowercase letters, digits and hyphens"; exit 64 ;; esac
case "$want" in ''|*[!A-Za-z0-9-]*) echo "error: login must be a GitHub login"; exit 64 ;; esac
w4_start
w4_verify unpublish "$want"

# 4. Unpublish (one retry after 409 conflict or a short 429)
ureq() { W4_P=$code W4_K=$kind W4_Y=$year jq -nc '{code: env.W4_P, kind: env.W4_K, year: (env.W4_Y | tonumber)}'; }
post /api/wraps/unpublish "$(ureq)" || neterr unpublish
if [ "$http" = 409 ]; then
  echo "unpublish: 409 conflict, retrying once"; sleep 2
  post /api/wraps/unpublish "$(ureq)" || neterr unpublish
fi
if [ "$http" = 429 ] && wait_retry_after unpublish; then
  post /api/wraps/unpublish "$(ureq)" || neterr unpublish
fi
code=
if [ "$http" = 404 ] && [ "$(errcode)" = not_published ]; then
  printf '%s' "$body" | jq -r '"unpublish: nothing to take down: \(.error.message // "")"'
  result=not_published; exit 0
fi
[ "$http" = 200 ] || fail unpublish unpublish_failed
# The link is only shown, but accept only plain URL characters anyway.
if ! printf '%s' "$body" | jq -e '.unpublished == true and (.url | type == "string" and test("^(https://[A-Za-z0-9.-]+)?/[A-Za-z0-9._~/-]*$"))' >/dev/null 2>&1; then
  echo "unpublish: HTTP 200, response: $(printf '%s' "$body" | head -c 300)"; result=unpublish_failed; exit 0
fi
printf '%s' "$body" | jq -r --arg base https://wr4pped.dev '"url: \(if (.url | startswith("/")) then $base + .url else .url end)"'
result=unpublished
