#!/usr/bin/env bash
# wr4pped publish: proves GitHub identity to wr4pped.dev with a temporary secret gist, then
# uploads the data blob. Usage: publish.sh <kind> <login> <year> <json-file>
# The identity proof (challenge, gist, verify, cleanup) lives in lib/wr4pped-auth.sh, shared
# with the unpublish skill. Kept out of SKILL.md on purpose: Claude Code substitutes $0-$9 and
# $ARGUMENTS in a skill's SKILL.md with the skill's arguments.
if [ "$#" -ne 4 ]; then echo "usage: <kind> <login> <year> <json-file>"; exit 64; fi
kind=$1; want=$2; year=$3; blobf=$4
lib="$(dirname "$0")/lib/wr4pped-auth.sh"
if [ ! -f "$lib" ]; then echo "error: $lib is missing; reinstall the publish skill"; exit 64; fi
# shellcheck source=lib/wr4pped-auth.sh
. "$lib"
case "$year" in [0-9][0-9][0-9][0-9]) ;; *) echo "error: year must be four digits"; exit 64 ;; esac
case "$kind" in ''|*[!a-z0-9-]*) echo "error: kind must be lowercase letters, digits and hyphens"; exit 64 ;; esac
case "$want" in ''|*[!A-Za-z0-9_-]*) echo "error: login must be a GitHub login"; exit 64 ;; esac
# A path starting with "-" would be read as an option.
case "$blobf" in -*) blobf=./$blobf ;; esac
if ! jq -e 'type == "object"' "$blobf" >/dev/null 2>&1; then echo "error: $blobf is missing or isn't a JSON object"; exit 64; fi
if ! jq -e '(.generatedAt | type) == "number"' "$blobf" >/dev/null 2>&1; then echo "error: $blobf is a cached file from before the $kind skill's current format; regenerate it with the $kind skill"; exit 64; fi
if ! jq -e --arg k "$kind" --arg l "$want" --arg y "$year" '((.kind // "github") == $k) and (.login | type == "string") and (.login | ascii_downcase) == ($l | ascii_downcase) and ((.year | tostring) == $y)' "$blobf" >/dev/null 2>&1; then
  echo "error: $blobf holds kind '$(jq -r '.kind // "github"' "$blobf" | clean 40)' login '$(jq -r '.login // ""' "$blobf" | clean 60)' year '$(jq -r '.year // ""' "$blobf" | clean 20)', expected '$kind' '$want' '$year'"; exit 64
fi
w4_start
w4_verify publish "$want"

# 4. Publish (one retry after 409 conflict or a short 429)
preq() { W4_P=$code jq -nc --slurpfile b "$blobf" '{code: env.W4_P, blob: $b[0]}'; }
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
# Step 6 pastes url and importedAt into a shell command, so accept only a wr4pped.dev /w/<id>
# link and plain timestamp characters.
if ! printf '%s' "$body" | jq -e '(.url | type == "string" and test("^(https://wr4pped\\.dev)?/w/[0-9a-z]{8}$")) and (.importedAt | type == "string" and test("^[0-9T:.Z+-]+$")) and (.updated | type == "boolean")' >/dev/null 2>&1; then
  echo "publish: HTTP 200, response: $(printf '%s' "$body" | clean 300)"; result=publish_failed; exit 0
fi
printf '%s' "$body" | jq -r --arg base https://wr4pped.dev '"url: \(if (.url | startswith("/")) then $base + .url else .url end)", "importedAt: \(.importedAt)", "updated: \(.updated)"'
result=published
