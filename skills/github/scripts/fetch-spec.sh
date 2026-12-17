#!/usr/bin/env bash
# fetch-spec.sh: loads the github skill's current steps (steps.md, example.json and the theme
# templates) from wr4pped.dev, so the data format, stats and themes can change without users
# updating the installed skill. Run it with bash; it takes no arguments.
#
# The last line it prints is one of:
#   spec: hosted <dir>             freshly downloaded and checked
#   spec: cached <dir> (<reason>)  the download failed; the last good download is used
#   spec: bundled <dir> (<reason>) the download failed and there's no earlier one; the copy
#                                  shipped with the skill is used
# <dir> holds steps.md, example.json and templates/*.html.
#
# Every file listed in the manifest is checked against its SHA-256 and the download only
# replaces the cache once all of them pass, so a cut-off transfer never leaves a half-updated
# spec. Kept out of SKILL.md on purpose: Claude Code substitutes $0-$9 and $ARGUMENTS in a
# skill's SKILL.md with the skill's arguments.

set -u
base=https://wr4pped.dev/skill/github
skill_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd) || exit 1
bundled="$skill_dir/references"
out="$skill_dir/output"
cache="$out/.spec"
stage=

cleanup() { if [ -n "$stage" ]; then rm -rf "$stage"; fi; }
trap cleanup EXIT

fallback() {
  if [ -f "$cache/steps.md" ]; then
    echo "spec: cached $cache ($1)"
  else
    echo "spec: bundled $bundled ($1)"
  fi
  exit 0
}

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# get <remote path> <local file>: HTTPS only, no redirects to other protocols, 2 MB per file.
get() {
  curl -q -fsS --proto '=https' --tlsv1.2 --max-time 30 --max-filesize 2000000 -o "$2" "$base/$1"
}

mkdir -p "$out" || fallback "couldn't create $out"
stage=$(mktemp -d "$out/.spec-new.XXXXXX") || fallback "couldn't create a temporary directory"
mkdir "$stage/templates" || fallback "couldn't create a temporary directory"

get manifest.txt "$stage/manifest.txt" || fallback "couldn't download the manifest from wr4pped.dev"
[ "$(head -n 1 "$stage/manifest.txt")" = "wr4pped-spec github" ] || fallback "the manifest isn't a wr4pped github spec"

count=0
while read -r hash file; do
  [ -n "$hash" ] || continue
  case "$hash" in *[!0-9a-f]*) fallback "the manifest has a malformed hash" ;; esac
  [ "${#hash}" -eq 64 ] || fallback "the manifest has a malformed hash"
  # Only these names, so a manifest can't write outside the staging directory.
  if ! printf '%s' "$file" | grep -Eq '^(steps\.md|example\.json|templates/[a-z0-9][a-z0-9-]{0,40}\.html)$'; then
    fallback "the manifest lists an unexpected file"
  fi
  count=$((count + 1))
  [ "$count" -le 64 ] || fallback "the manifest lists too many files"
  get "$file" "$stage/$file" || fallback "couldn't download $file from wr4pped.dev"
  [ "$(sha256 "$stage/$file")" = "$hash" ] || fallback "$file didn't match the manifest"
done < <(tail -n +2 "$stage/manifest.txt")

[ -f "$stage/steps.md" ] && [ -f "$stage/example.json" ] || fallback "the download is missing steps.md or example.json"
[ "$(head -n 1 "$stage/steps.md")" = "<!-- wr4pped-spec:github -->" ] || fallback "steps.md isn't a wr4pped github spec"
ls "$stage/templates/"*.html >/dev/null 2>&1 || fallback "the download has no templates"
# SKILL.md hands over to these sections by name, so a steps.md without any of them doesn't fit
# this installed copy of the skill.
for heading in '## Reusing a cached file' '## Step 3:' '## Step 4:' '## Step 5:' '### 5a.' \
  '## Step 6:' '## Step 7:' '## Step 8:' '## Step 9:'; do
  grep -qF -- "$heading" "$stage/steps.md" || fallback "steps.md doesn't have the sections this skill expects"
done

rm -f "$stage/manifest.txt"
rm -rf "$cache.old"
if [ -e "$cache" ]; then mv "$cache" "$cache.old" || fallback "couldn't replace the cached spec"; fi
mv "$stage" "$cache" || { [ -e "$cache.old" ] && mv "$cache.old" "$cache"; fallback "couldn't save the download"; }
stage=
rm -rf "$cache.old"
echo "spec: hosted $cache"
