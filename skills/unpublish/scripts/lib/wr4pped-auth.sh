# shellcheck shell=bash
# wr4pped-auth.sh: the gist-challenge identity proof used by the publish skill's publish.sh and
# the unpublish skill's unpublish.sh. Source it from bash; don't run it.
#
# Each of the two skills ships its own copy (scripts/lib/wr4pped-auth.sh), since either can be
# installed without the other. The copies are identical: change both in the same commit, and
# check with `diff skills/publish/scripts/lib/wr4pped-auth.sh skills/unpublish/scripts/lib/wr4pped-auth.sh`.
#
# w4_start sets up the temp files and the exit trap, then w4_verify <action> <login> proves the
# user's GitHub identity to wr4pped.dev for one action ("publish" or "unpublish") and leaves a
# single-use code for that action in $code. The caller then makes its own request with `post`,
# sets $result and exits. On every exit (including Ctrl-C/TERM, also during `gh gist create`)
# the trap deletes the verification gist and prints the last line, "result: <outcome>".
#
# Kept out of SKILL.md on purpose: Claude Code substitutes $0-$9 and $ARGUMENTS in a skill's
# SKILL.md with the skill's arguments, which would rewrite these scripts' positional parameters.
# The challenge secret and the code stay in shell variables: they're never written to a file
# or put on a command line (they reach jq through its environment and curl on stdin), so other
# local users can't read them from the process list. No variable is named `status` or `path`,
# which zsh reserves. Text from wr4pped.dev or gh is printed only through `clean`.

w4_base=https://wr4pped.dev
GH_HOST=github.com; export GH_HOST
nl='
'
hdrs=; gout=; gist=; result=; code=; w4_creating=; w4_desc=; vcontent=

# jq: clean($n) turns a value into one line of plain text of at most $n characters: tabs and
# line breaks become spaces, and other control and invisible formatting characters are removed.
# shellcheck disable=SC2016
w4_jqclean='def clean($n): tostring | explode | map(if . == 9 or . == 10 or . == 13 then 32 else . end)
  | map(. as $c | select(all([0,31], [127,160], [173,173], [1564,1564], [6158,6158], [8203,8207],
      [8232,8238], [8288,8303], [65024,65039], [65279,65279], [65529,65531], [917504,917631],
      [917760,917999]; $c < .[0] or $c > .[1])))
  | implode | .[0:$n];'
# clean <max-chars>: stdin as one line of plain text (see clean($n) above).
clean() { jq -Rrs --argjson n "$1" "$w4_jqclean clean(\$n)" 2>/dev/null; }

# The id of the gist gh's create output ($gout) links to, or nothing.
w4_gist_id() {
  w4_u=$(grep -E '^https://gist\.github\.com/' "$gout" 2>/dev/null | tail -n 1)
  w4_u=${w4_u##*/}
  case "$w4_u" in ''|*[!0-9A-Za-z]*) w4_u= ;; esac
  printf '%s' "$w4_u"
}

# After a run stopped during `gh gist create`, finds the gist it made: from gh's output if it
# got that far, otherwise among the account's newest gists. Only a secret gist with this run's
# description, holding only wr4pped-verify.txt with this run's challenge text, is taken.
w4_find_gist() {
  gist=$(w4_gist_id)
  if [ -n "$gist" ]; then return 0; fi
  for w4_try in 1 2; do
    w4_ids=$(gh api 'gists?per_page=100' 2>/dev/null | W4_D=$w4_desc jq -r '.[]? | select(.public == false and .description == env.W4_D and ((.files // {}) | keys) == ["wr4pped-verify.txt"]) | .id | select(type == "string" and test("^[0-9A-Za-z]+$"))' 2>/dev/null)
    for w4_id in $w4_ids; do
      if gh api "gists/$w4_id" 2>/dev/null | W4_V=$vcontent jq -e '.public == false and ((.files // {}) | keys) == ["wr4pped-verify.txt"] and ((.files["wr4pped-verify.txt"].content // "") | rtrimstr("\n")) == env.W4_V' >/dev/null 2>&1; then
        gist=$w4_id; return 0
      fi
    done
    # A gist can take a moment to be listed: look once more, but only after an interruption.
    if [ "$w4_try" = 2 ] || [ -n "$result" ]; then break; fi
    sleep 2
  done
  # After a gh error there's normally no gist; after an interruption one may still show up.
  if [ -z "$result" ]; then
    echo "cleanup: NOT FOUND: no verification gist from this run found yet; if one was created, find it with: GH_HOST=github.com gh gist list --secret --limit 100 | grep 'wr4pped.dev $w4_action verification'"
  fi
}

finish() {
  # Cleanup runs to the end: a second Ctrl-C or a TERM no longer cuts it short. The trap runs
  # a command rather than ignoring the signal, so it still stops a stuck gh or sleep call.
  trap ':' INT HUP TERM
  if [ -z "$gist" ] && [ -n "$w4_creating" ]; then w4_find_gist; fi
  w4_creating=
  if [ -n "$gist" ]; then
    if derr=$(gh api -X DELETE "gists/$gist" 2>&1); then
      echo "cleanup: deleted verification gist $gist"
    else
      echo "cleanup: FAILED to delete verification gist $gist ($(printf '%s' "$derr" | clean 200)); delete it with: gh api --hostname github.com -X DELETE gists/$gist"
    fi
    gist=
  fi
  if [ -n "$hdrs" ]; then rm -f "$hdrs"; fi
  if [ -n "$gout" ]; then rm -f "$gout"; fi
  echo "result: ${result:-interrupted}"
}

# Installs the exit trap and creates the temp files (response headers, gh's create output).
w4_start() {
  trap finish EXIT
  trap 'exit 130' INT HUP TERM
  if ! hdrs=$(mktemp) || ! gout=$(mktemp); then echo "mktemp: couldn't create a temporary file"; result=local_error; exit 0; fi
}

lc() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# post <path> <json-body>: sets http, body and retry_after; returns 1 on a network error.
post() {
  resp=$(printf '%s' "$2" | curl -q -sS --proto '=https' --max-time 30 -X POST "$w4_base$1" -H 'Content-Type: application/json' --data-binary @- -D "$hdrs" -w "$nl%{http_code}") || { resp=; return 1; }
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
    printf '%s' "$body" | jq -r --arg s "$1" --arg h "$http" "$w4_jqclean"' "\($s): HTTP \($h), error: \(.error.code // "?" | clean(60)): \(.error.message // "" | clean(300))"'
  elif [ "$http" = 404 ]; then
    echo "$1: HTTP 404 with a non-JSON body: $(printf '%s' "$body" | clean 200)"
    result=not_deployed; exit 0
  else
    echo "$1: HTTP $http, response: $(printf '%s' "$body" | clean 300)"
  fi
  if [ "$http" = 429 ] && [ -n "$retry_after" ]; then echo "retry-after: $(printf '%s' "$retry_after" | clean 40)"; fi
  result=$2; exit 0
}

neterr() { echo "$1: network error (curl's message is above)"; result=network_error; exit 0; }

# w4_verify <action> <login>: challenge -> secret verification gist -> verify. On success sets
# $code to a single-use code for <action>, bound to <login>'s GitHub account; otherwise exits
# with challenge_failed, gist_create_failed, verify_failed, login_mismatch, network_error or
# not_deployed.
w4_verify() {
  w4_action=$1; w4_want=$2

  # 1. Challenge for this action. challenge and secret must be 64 lowercase hex characters.
  creq=$(W4_A=$w4_action jq -nc '{action: env.W4_A}')
  post /api/wraps/challenge "$creq" || neterr challenge
  if [ "$http" = 429 ] && wait_retry_after challenge; then post /api/wraps/challenge "$creq" || neterr challenge; fi
  [ "$http" = 200 ] || fail challenge challenge_failed
  ch=$(printf '%s' "$body" | jq -r '.challenge? | select(type == "string" and test("^[0-9a-f]{64}$"))' 2>/dev/null)
  secret=$(printf '%s' "$body" | jq -r '.secret? | select(type == "string" and test("^[0-9a-f]{64}$"))' 2>/dev/null)
  vaction=$(printf '%s' "$body" | jq -r '.action? // empty' 2>/dev/null)
  vfile=$(printf '%s' "$body" | jq -r '.verifyFile? // empty' 2>/dev/null)
  vcontent=$(printf '%s' "$body" | jq -r '.verifyContent? // empty' 2>/dev/null)
  body=
  if [ -n "$ch" ] && [ -z "$vaction" ]; then
    secret=; echo "challenge: HTTP 200 with no action: this wr4pped.dev deployment predates per-action challenges"; result=not_deployed; exit 0
  fi
  if [ -z "$ch" ] || [ -z "$secret" ] || [ "$vaction" != "$w4_action" ] || [ "$vfile" != wr4pped-verify.txt ] || [ "$vcontent" != "wr4pped-verify:$w4_action:$ch" ]; then
    secret=; echo "challenge: HTTP 200, but not the expected challenge/secret/action/verifyFile/verifyContent"; result=challenge_failed; exit 0
  fi
  echo "challenge: ok ($w4_action)"

  # 2. Secret verification gist holding only wr4pped-verify.txt. gh's output goes to a file, so
  # the exit trap can still find the gist if the run is stopped while gh is creating it.
  w4_desc="wr4pped.dev $w4_action verification (temporary)"
  w4_creating=1
  printf '%s\n' "$vcontent" | gh gist create --filename "$vfile" --desc "$w4_desc" - >"$gout" 2>&1
  rc=$?
  gist=$(w4_gist_id)
  if [ "$rc" -ne 0 ] || [ -z "$gist" ]; then
    gist=
    echo "gist: create failed: $(clean 500 < "$gout")"; result=gist_create_failed; exit 0
  fi
  w4_creating=
  echo "gist: created secret verification gist $gist"

  # 3. Verify (one retry after a 404: a new gist can take a moment to be readable)
  vreq=$(W4_C=$ch W4_S=$secret W4_G=$gist jq -nc '{challenge: env.W4_C, secret: env.W4_S, gistId: env.W4_G}')
  secret=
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
  # code must be 64 lowercase hex characters and login a GitHub login.
  code=$(printf '%s' "$body" | jq -r '.code? | select(type == "string" and test("^[0-9a-f]{64}$"))' 2>/dev/null)
  got=$(printf '%s' "$body" | jq -r '.login? | select(type == "string" and test("^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$"))' 2>/dev/null)
  gaction=$(printf '%s' "$body" | jq -r '.action? // empty' 2>/dev/null)
  body=
  if [ -z "$code" ] || [ -z "$got" ] || [ "$gaction" != "$w4_action" ]; then
    code=; echo "verify: HTTP 200, but no $w4_action code or login in the expected format"; result=verify_failed; exit 0
  fi
  if [ "$(lc "$got")" != "$(lc "$w4_want")" ]; then
    code=; echo "verify: the server verified gist owner '$got', expected '$w4_want'; not continuing"; result=login_mismatch; exit 0
  fi
  echo "verify: ok (login $got)"
}
