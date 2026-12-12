#!/bin/sh
# Send a note to the session board.
#   Note.sh [-l info|done|ask|error] [-s sessionName] message...
# Session name defaults to $NOTE_SESSION, else the git repo (or folder) name.
# Secret (if the server requires one) is read from $NOTE_SECRET.
# Worker URL is read from $NOTE_URL (e.g. https://notes-board.puter.work).
level=${NOTE_LEVEL:-info}
session=${NOTE_SESSION:-}
while getopts "l:s:" opt; do
  case $opt in
    l) level=$OPTARG ;;
    s) session=$OPTARG ;;
    *) echo "usage: Note.sh [-l info|done|ask|error] [-s session] message" >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[ $# -gt 0 ] || { echo "usage: Note.sh [-l level] [-s session] message" >&2; exit 2; }
if [ -z "$session" ]; then
  session=$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)")
fi
url=${NOTE_URL:-}
[ -n "$url" ] || { echo "Note.sh: set NOTE_URL to your worker URL" >&2; exit 0; }
authHeader="X-Note-Client: Note.sh"
[ -n "${NOTE_SECRET:-}" ] && authHeader="Authorization: Bearer $NOTE_SECRET"

python3 -c 'import json,sys; print(json.dumps({"session":sys.argv[1],"level":sys.argv[2],"text":" ".join(sys.argv[3:])}))' \
  "$session" "$level" "$@" \
  | curl -fsS --max-time 5 -X POST -H 'Content-Type: application/json' -H "$authHeader" --data-binary @- "${url%/}/notes" >/dev/null \
  || echo "Note.sh: post to $url failed (wrong NOTE_URL or NOTE_SECRET?)" >&2
exit 0
