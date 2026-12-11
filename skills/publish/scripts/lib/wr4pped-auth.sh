# wr4pped-auth.sh: the gist-challenge identity proof shared by publish.sh and the unpublish
# skill's unpublish.sh. Source it from bash; don't run it.
#
# w4_start sets up the temp file and the exit trap, then w4_verify <action> <login> proves the
# user's GitHub identity to wr4pped.dev for one action ("publish" or "unpublish") and leaves a
# single-use code for that action in $code. The caller then makes its own request with `post`,
# sets $result and exits. On every exit (including Ctrl-C/TERM once the gist exists) the trap
# deletes the verification gist and prints the last line, "result: <outcome>".
#
# Kept out of SKILL.md on purpose: Claude Code substitutes $0-$9 and $ARGUMENTS in a skill's
# SKILL.md with the skill's arguments, which would rewrite these scripts' positional parameters.
# The challenge secret and the code stay in shell variables: they're never written to a file
# or put on a command line (they reach jq through its environment and curl on stdin), so other
# local users can't read them from the process list. No variable is named `status` or `path`,
# which zsh reserves.

w4_base=https://wr4pped.dev
GH_HOST=github.com; export GH_HOST
nl='
'
hdrs=; gist=; result=; code=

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

# Installs the exit trap and creates the response-headers temp file.
w4_start() {
  trap finish EXIT
  trap 'exit 130' INT HUP TERM
  hdrs=$(mktemp) || { echo "mktemp: couldn't create a temporary file"; result=local_error; exit 0; }
}

lc() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# post <path> <json-body>: sets http, body and retry_after; returns 1 on a network error.
post() {
  resp=$(printf '%s' "$2" | curl -sS --max-time 30 -X POST "$w4_base$1" -H 'Content-Type: application/json' --data-binary @- -D "$hdrs" -w "$nl%{http_code}") || { resp=; return 1; }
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

# w4_verify <action> <login>: challenge -> secret verification gist -> verify. On success sets
# $code to a single-use code for <action>, bound to <login>'s GitHub account; otherwise exits
# with challenge_failed, gist_create_failed, verify_failed, login_mismatch, network_error or
# not_deployed.
w4_verify() {
  w4_action=$1; w4_want=$2

  # 1. Challenge for this action
  creq=$(W4_A=$w4_action jq -nc '{action: env.W4_A}')
  post /api/wraps/challenge "$creq" || neterr challenge
  if [ "$http" = 429 ] && wait_retry_after challenge; then post /api/wraps/challenge "$creq" || neterr challenge; fi
  [ "$http" = 200 ] || fail challenge challenge_failed
  ch=$(printf '%s' "$body" | jq -r '.challenge? // empty' 2>/dev/null)
  secret=$(printf '%s' "$body" | jq -r '.secret? // empty' 2>/dev/null)
  vaction=$(printf '%s' "$body" | jq -r '.action? // empty' 2>/dev/null)
  vfile=$(printf '%s' "$body" | jq -r '.verifyFile? // empty' 2>/dev/null)
  vcontent=$(printf '%s' "$body" | jq -r '.verifyContent? // empty' 2>/dev/null)
  body=
  if [ -n "$ch" ] && [ -z "$vaction" ]; then
    secret=; echo "challenge: HTTP 200 with no action: this wr4pped.dev deployment predates per-action challenges"; result=not_deployed; exit 0
  fi
  if [ -z "$ch" ] || [ -z "$secret" ] || [ "$vaction" != "$w4_action" ] || [ "$vfile" != wr4pped-verify.txt ] || [ "$vcontent" != "wr4pped-verify:$w4_action:$ch" ]; then
    echo "challenge: HTTP 200, but not the expected challenge/secret/action/verifyFile/verifyContent"; result=challenge_failed; exit 0
  fi
  echo "challenge: ok ($w4_action)"

  # 2. Secret verification gist holding only wr4pped-verify.txt
  out=$(printf '%s\n' "$vcontent" | gh gist create --filename "$vfile" --desc "wr4pped.dev $w4_action verification (temporary)" - 2>&1)
  rc=$?
  url=$(printf '%s\n' "$out" | grep -E '^https://gist\.github\.com/' | tail -n 1)
  gist=${url##*/}
  case "$gist" in ''|*[!0-9A-Za-z]*) gist= ;; esac
  if [ "$rc" -ne 0 ] || [ -z "$gist" ]; then
    echo "gist: create failed: $(printf '%s' "$out" | head -c 500)"; result=gist_create_failed; exit 0
  fi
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
  code=$(printf '%s' "$body" | jq -r '.code? // empty' 2>/dev/null)
  got=$(printf '%s' "$body" | jq -r '.login? // empty' 2>/dev/null)
  gaction=$(printf '%s' "$body" | jq -r '.action? // empty' 2>/dev/null)
  body=
  if [ -z "$code" ] || [ -z "$got" ] || [ "$gaction" != "$w4_action" ]; then
    code=; echo "verify: HTTP 200, but no $w4_action code or login"; result=verify_failed; exit 0
  fi
  if [ "$(lc "$got")" != "$(lc "$w4_want")" ]; then
    code=; echo "verify: the server verified gist owner '$got', expected '$w4_want'; not continuing"; result=login_mismatch; exit 0
  fi
  echo "verify: ok (login $got)"
}
