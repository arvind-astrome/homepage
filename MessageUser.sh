#!/bin/bash
# Send a message to me: a phone notification (MacroDroid webhook) AND a note on the board.
#   MessageUser.sh [-l info|done|ask|error] [-s sessionName] "Your message here"
# Reads SECRET.env next to this script (NOTE_SECRET, MACRODROID_WEBHOOK_URL).
# The board post is best-effort and never blocks the phone message.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# Values already in the environment win over SECRET.env (handy for testing).
declare -A preset=()
for name in NOTE_SECRET NOTE_URL MACRODROID_WEBHOOK_URL; do
  if [ -n "${!name+x}" ]; then preset[$name]="${!name}"; fi
done
if [ -f "$SCRIPT_DIR/SECRET.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$SCRIPT_DIR/SECRET.env"
  set +a
fi
for name in "${!preset[@]}"; do export "$name=${preset[$name]}"; done
export NOTE_URL="${NOTE_URL:-https://notes-board.puter.work}"

level="info"
session=""
while getopts "l:s:" opt; do
  case $opt in
    l) level=$OPTARG ;;
    s) session=$OPTARG ;;
    *) echo "Usage: $0 [-l level] [-s session] \"message\"" >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))

if [ $# -lt 1 ] || [ -z "$1" ]; then
  echo "Usage: $0 [-l level] [-s session] \"message\"" >&2
  exit 1
fi
message="$1"

# 1) Board (Note.sh always exits 0 and prints its own warning on failure).
noteArgs=(-l "$level")
[ -n "$session" ] && noteArgs+=(-s "$session")
"$SCRIPT_DIR/Note.sh" "${noteArgs[@]}" "$message" || true

# 2) Phone, via MacroDroid.
if [ -z "${MACRODROID_WEBHOOK_URL:-}" ]; then
  echo "MACRODROID_WEBHOOK_URL is not set (add it to $SCRIPT_DIR/SECRET.env)" >&2
  exit 1
fi
# "level" is passed along too, so the macro can ring only for ask/error if you want.
response=$(curl -sS -m 20 -G --data-urlencode "message=$message" --data-urlencode "level=$level" \
  -w $'\n%{http_code}' "$MACRODROID_WEBHOOK_URL")
code="${response##*$'\n'}"
body="${response%$'\n'*}"

if [ "$code" = "200" ]; then
  echo "Sent: $message"
else
  echo "Failed (HTTP $code): $body" >&2
  exit 1
fi
