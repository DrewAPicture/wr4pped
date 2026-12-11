#!/usr/bin/env bash
# wr4pped publish: proves GitHub identity to wr4pped.dev with a temporary secret gist, then
# uploads the data blob. Usage: publish.sh <kind> <login> <year> <json-file>
# Kept out of SKILL.md on purpose: Claude Code substitutes $0-$9 and $ARGUMENTS in a skill's
# SKILL.md with the skill's arguments, which would rewrite this script's positional parameters.
if [ "$#" -ne 4 ]; then echo "usage: <kind> <login> <year> <json-file>"; exit 64; fi
kind=$1; want=$2; year=$3; blobf=$4
base=https://wr4pped.dev
GH_HOST=github.com; export GH_HOST
nl='
'
case "$year" in [0-9][0-9][0-9][0-9]) ;; *) echo "error: year must be four digits"; exit 64 ;; esac
case "$kind" in ''|*[!a-z0-9-]*) echo "error: kind must be lowercase letters, digits and hyphens"; exit 64 ;; esac
if ! jq -e 'type == "object"' "$blobf" >/dev/null 2>&1; then echo "error: $blobf is missing or isn't a JSON object"; exit 64; fi
if ! jq -e '(.generatedAt | type) == "number"' "$blobf" >/dev/null 2>&1; then echo "error: $blobf is a cached file from before the $kind skill's current format; regenerate it with the $kind skill"; exit 64; fi
if ! jq -e --arg k "$kind" --arg l "$want" --arg y "$year" '((.kind // "github") == $k) and (.login | type == "string") and (.login | ascii_downcase) == ($l | ascii_downcase) and ((.year | tostring) == $y)' "$blobf" >/dev/null 2>&1; then
  echo "error: $blobf holds kind '$(jq -r '.kind // "github"' "$blobf" | head -c 40)' login '$(jq -r '.login // ""' "$blobf" | head -c 60)' year '$(jq -r '.year // ""' "$blobf" | head -c 20)', expected '$kind' '$want' '$year'"; exit 64
fi
hdrs=; gist=; result=
# On every exit (including Ctrl-C/TERM after the gist exists): delete the verification gist, then
# print the last line, "result: <outcome>".
finish() {
  if [ -n "$gist" ]; then
    if derr=$(gh api -X DELETE "gists/$gist" 2>&1); then
      echo "cleanup: deleted verification gist $gist"
    else
      echo "cleanup: FAILED to delete verification gist $gist ($(printf '%s' "$derr" | head -c 200)); delete it with: gh api --hostname github.com -X DELETE gists/$gist"
    fi
    gist=
  fi
  if [ -n "$hdrs" ]; then rm -f "$hdrs"; fi
  echo "result: ${result:-interrupted}"
}
trap finish EXIT
trap 'exit 130' INT HUP TERM
hdrs=$(mktemp) || { echo "mktemp: couldn't create a temporary file"; result=local_error; exit 0; }
lc() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
# post <path> <json-body>: sets http, body and retry_after; returns 1 on a network error.
post() {
  resp=$(printf '%s' "$2" | curl -sS --max-time 30 -X POST "$base$1" -H 'Content-Type: application/json' --data-binary @- -D "$hdrs" -w "$nl%{http_code}") || { resp=; return 1; }
  http=${resp##*"$nl"}; body=${resp%"$nl"*}; resp=
  retry_after=$(tr -d '\r' < "$hdrs" | sed -n 's/^[Rr][Ee][Tt][Rr][Yy]-[Aa][Ff][Tt][Ee][Rr]: *//p' | tail -n 1)
  return 0
}
errcode() { printf '%s' "$body" | jq -r '.error.code? // empty' 2>/dev/null; }
# Wait out a 429 once if Retry-After is a short whole number of seconds; returns 1 otherwise.
wait_retry_after() {
  case "$retry_after" in ''|*[!0-9]*) return 1 ;; esac
  if [ "$retry_after" -gt 60 ]; then return 1; fi
  echo "$1: rate limited, waiting ${retry_after}s (Retry-After)"
  sleep "$retry_after"
}
# fail <step> <result>: print the server's error (or the start of a non-JSON reply) and the result.
fail() {
  if printf '%s' "$body" | jq -e '.error | type == "object"' >/dev/null 2>&1; then
    printf '%s' "$body" | jq -r --arg s "$1" --arg h "$http" '"\($s): HTTP \($h), error: \(.error.code // "?"): \(.error.message // "")"'
  elif [ "$http" = 404 ]; then
    echo "$1: HTTP 404 with a non-JSON body: $(printf '%s' "$body" | head -c 200)"
    result=not_deployed; exit 0
  else
    echo "$1: HTTP $http, response: $(printf '%s' "$body" | head -c 300)"
  fi
  if [ "$http" = 429 ] && [ -n "$retry_after" ]; then echo "retry-after: $retry_after"; fi
  result=$2; exit 0
}
neterr() { echo "$1: network error (curl's message is above)"; result=network_error; exit 0; }

# 1. Challenge
post /api/wraps/challenge '{}' || neterr challenge
if [ "$http" = 429 ] && wait_retry_after challenge; then post /api/wraps/challenge '{}' || neterr challenge; fi
[ "$http" = 200 ] || fail challenge challenge_failed
ch=$(printf '%s' "$body" | jq -r '.challenge? // empty' 2>/dev/null)
secret=$(printf '%s' "$body" | jq -r '.secret? // empty' 2>/dev/null)
vfile=$(printf '%s' "$body" | jq -r '.verifyFile? // empty' 2>/dev/null)
vcontent=$(printf '%s' "$body" | jq -r '.verifyContent? // empty' 2>/dev/null)
body=
if [ -z "$ch" ] || [ -z "$secret" ] || [ "$vfile" != wr4pped-verify.txt ] || [ "$vcontent" != "wr4pped-verify:$ch" ]; then
  echo "challenge: HTTP 200, but not the expected challenge/secret/verifyFile/verifyContent"; result=challenge_failed; exit 0
fi
echo "challenge: ok"

# 2. Secret verification gist holding only wr4pped-verify.txt
out=$(printf '%s\n' "$vcontent" | gh gist create --filename "$vfile" --desc "wr4pped.dev publish verification (temporary)" - 2>&1)
rc=$?
url=$(printf '%s\n' "$out" | grep -E '^https://gist\.github\.com/' | tail -n 1)
gist=${url##*/}
case "$gist" in ''|*[!0-9A-Za-z]*) gist= ;; esac
if [ "$rc" -ne 0 ] || [ -z "$gist" ]; then
  echo "gist: create failed: $(printf '%s' "$out" | head -c 500)"; result=gist_create_failed; exit 0
fi
echo "gist: created secret verification gist $gist"

# 3. Verify (one retry after a 404: a new gist can take a moment to be readable)
# The secret and the publish code reach jq through its environment, not its arguments, which
# other local users could read from the process list.
vreq=$(W4_C=$ch W4_S=$secret W4_G=$gist jq -nc '{challenge: env.W4_C, secret: env.W4_S, gistId: env.W4_G}')
post /api/wraps/verify "$vreq" || neterr verify
if [ "$http" = 404 ] && [ "$(errcode)" = gist_not_found ]; then
  echo "verify: gist not visible to the server yet, retrying in 5s"; sleep 5
  post /api/wraps/verify "$vreq" || neterr verify
fi
if [ "$http" = 429 ] && wait_retry_after verify; then
  post /api/wraps/verify "$vreq" || neterr verify
fi
vreq=
[ "$http" = 200 ] || fail verify verify_failed
code=$(printf '%s' "$body" | jq -r '.publishCode? // empty' 2>/dev/null)
got=$(printf '%s' "$body" | jq -r '.login? // empty' 2>/dev/null)
body=
if [ -z "$code" ] || [ -z "$got" ]; then echo "verify: HTTP 200, but no publishCode or login"; result=verify_failed; exit 0; fi
if [ "$(lc "$got")" != "$(lc "$want")" ]; then
  echo "verify: the server verified gist owner '$got', expected '$want'; not publishing"; result=login_mismatch; exit 0
fi
echo "verify: ok (login $got)"

# 4. Publish (one retry after 409 conflict or a short 429)
preq() { W4_P=$code jq -nc --slurpfile b "$blobf" '{publishCode: env.W4_P, blob: $b[0]}'; }
post /api/wraps "$(preq)" || neterr publish
if [ "$http" = 409 ]; then
  echo "publish: 409 conflict, retrying once"; sleep 2
  post /api/wraps "$(preq)" || neterr publish
fi
if [ "$http" = 429 ] && wait_retry_after publish; then
  post /api/wraps "$(preq)" || neterr publish
fi
code=
[ "$http" = 200 ] || fail publish publish_failed
# Step 6 pastes url and importedAt into a shell command, so accept only plain URL and timestamp characters.
if ! printf '%s' "$body" | jq -e '(.url | type == "string" and test("^(https://[A-Za-z0-9.-]+)?/[A-Za-z0-9._~/-]*$")) and (.importedAt | type == "string" and test("^[0-9T:.Z+-]+$"))' >/dev/null 2>&1; then
  echo "publish: HTTP 200, response: $(printf '%s' "$body" | head -c 300)"; result=publish_failed; exit 0
fi
printf '%s' "$body" | jq -r --arg base https://wr4pped.dev '"url: \(if (.url | startswith("/")) then $base + .url else .url end)", "importedAt: \(.importedAt)", "updated: \(.updated)"'
result=published
