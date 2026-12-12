# The single implementation of message-user. Not run directly:
#   - MessageUser.sh / Note.sh (repo wrappers) load SECRET.env, then run this file
#   - Build.sh prepends a header with the secrets and writes Dist/MessageUser
set -euo pipefail

NOTE_URL="${NOTE_URL:-https://notes-board.puter.work}"

usage() {
  cat <<'HELP'
message-user - tell me what a Claude session is doing.
Sends a note to the notes board and (unless --no-phone) a phone notification.

USAGE
  message-user [options] "message"

OPTIONS
  -t, --op-task NUMBER        OpenProject task number this work belongs to.
                              Accepts 1234, OP-1234 or #1234 (0 means no task).
                              The board groups sessions into one section per task.
  -l, --level LEVEL           How serious / urgent the message is. Default: info
      --seriousness LEVEL     (alias of --level)
                                info   progress update, nothing needed from me
                                done   a task or milestone finished
                                ask    blocked: I need to decide or answer
                                error  something failed
  -c, --claude-session ID     Claude session id. Gives that session its own card
                              on the board, with an "open in Claude" link.
  -s, --session NAME          Card title on the board.
  -H, --host NAME             Machine name.
  -b, --branch NAME           Git branch.
  -d, --cwd PATH              Working directory (recorded as given; it does not have
                              to exist here, e.g. when reporting for another host).
      --no-phone              Board only: skip the phone notification.
      --dry-run               Print what would be sent, send nothing.
  -h, --help                  Show this help.
  Options also take the form --option=value.

AUTO-DETECTED WHEN OMITTED
  host      output of `hostname`
  branch    current git branch of --cwd (short commit id if HEAD is detached;
            left empty outside a git repository or if --cwd is not on this machine)
  cwd       the directory you ran the command from
  session   $NOTE_SESSION, else the git repository name, else the folder name
  Everything else (op-task, claude-session) is simply left out when not given.

ENVIRONMENT (defaults; command-line options win)
  NOTE_LEVEL                  default for --level
  NOTE_SESSION                default for --session
  CLAUDE_SESSION_ID           default for --claude-session
  NOTE_URL                    notes board worker URL
  NOTE_SECRET                 secret for the worker
  MACRODROID_WEBHOOK_URL      phone webhook
  Values already in the environment win over the ones baked into a built copy.

EXAMPLES
  message-user "Starting the auth refactor"
  message-user -t 1234 -l done "Migration finished, tests green"
  message-user --op-task OP-1234 --level ask \
               --claude-session session_01AbC "Drop the legacy token endpoint?"
  message-user --dry-run -t 1234 "see what would be sent"

EXIT STATUS
  0  sent (a failed board post only prints a warning; the phone still goes out)
  1  the phone notification failed
  2  bad usage (unknown option, invalid value, empty message)
HELP
}

die() { echo "message-user: $*" >&2; exit 2; }

opTask=""; level="${NOTE_LEVEL:-info}"; claudeSession="${CLAUDE_SESSION_ID:-}"
session="${NOTE_SESSION:-}"; host=""; branch=""; cwd=""; noPhone=0; dryRun=0

setOption() { # option value
  case "$1" in
    -t|--op-task)                  opTask="$2" ;;
    -l|--level|--seriousness)      level="$2" ;;
    -c|--claude-session)           claudeSession="$2" ;;
    -s|--session)                  session="$2" ;;
    -H|--host)                     host="$2" ;;
    -b|--branch)                   branch="$2" ;;
    -d|--cwd)                      cwd="$2" ;;
    *) die "unknown option: $1 (try --help)" ;;
  esac
}

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)  usage; exit 0 ;;
    --no-phone) noPhone=1; shift ;;
    --dry-run)  dryRun=1; shift ;;
    --)         shift; break ;;
    --*=*)      setOption "${1%%=*}" "${1#*=}"; shift ;;
    -t|--op-task|-l|--level|--seriousness|-c|--claude-session|-s|--session|-H|--host|-b|--branch|-d|--cwd)
      [ $# -ge 2 ] || die "option $1 needs a value"
      setOption "$1" "$2"; shift 2 ;;
    -*)         die "unknown option: $1 (try --help)" ;;
    *)          break ;;
  esac
done

[ $# -ge 1 ] || { usage >&2; exit 2; }
message="$*"
[ -n "${message//[[:space:]]/}" ] || die "the message is empty"

# ---- validate ----
case "$level" in
  info|done|ask|error) ;;
  *) die "invalid level '$level' (use: info, done, ask, error)" ;;
esac
if [ -n "$opTask" ]; then
  opTask="${opTask#\#}"; opTask="${opTask#[Oo][Pp]-}"; opTask="${opTask#[Oo][Pp]}"; opTask="${opTask#\#}"
  [[ "$opTask" =~ ^[0-9]{1,12}$ ]] || die "invalid --op-task (expected a number like 1234, OP-1234 or #1234)"
  [[ "$opTask" =~ ^0+$ ]] && opTask=""  # 0 means "no task"
fi
if [ -n "$claudeSession" ] && ! [[ "$claudeSession" =~ ^[A-Za-z0-9._-]{1,100}$ ]]; then
  die "invalid --claude-session (letters, digits, '.', '_' and '-' only, max 100)"
fi

# ---- auto-detect what was not given ----
[ -n "$cwd" ] || cwd="$PWD"
[ -n "$host" ] || host="$(hostname 2>/dev/null || echo unknown)"
if [ -z "$branch" ] && [ -d "$cwd" ]; then
  branch="$(git -C "$cwd" symbolic-ref --short -q HEAD 2>/dev/null \
    || git -C "$cwd" rev-parse --short HEAD 2>/dev/null || true)"
fi
if [ -z "$session" ]; then
  repoRoot=""
  [ -d "$cwd" ] && repoRoot="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null || true)"
  session="$(basename "${repoRoot:-$cwd}")"
fi

buildPayload() {
  python3 -c 'import json,sys
keys = ["session","level","text","opTask","host","branch","cwd","claudeSession"]
print(json.dumps(dict(zip(keys, sys.argv[1:]))))' \
    "$session" "$level" "$message" "$opTask" "$host" "$branch" "$cwd" "$claudeSession"
}

if [ "$dryRun" = 1 ]; then
  echo "Would post to ${NOTE_URL%/}/notes:"
  buildPayload | python3 -c 'import json,sys; print(json.dumps(json.load(sys.stdin), indent=2))'
  if [ "$noPhone" = 1 ]; then echo "Phone: skipped (--no-phone)"; else echo "Phone: would send the message (level=$level)"; fi
  exit 0
fi

# 1) Board (best-effort: a failure only warns).
if [ -z "${NOTE_SECRET:-}" ]; then
  echo "message-user: NOTE_SECRET is not set, skipping the board" >&2
else
  buildPayload \
    | curl -fsS --max-time 5 -X POST -H 'Content-Type: application/json' \
        -H "Authorization: Bearer $NOTE_SECRET" --data-binary @- "${NOTE_URL%/}/notes" >/dev/null \
    || echo "message-user: board post failed (wrong NOTE_URL or NOTE_SECRET?)" >&2
fi

# 2) Phone, via MacroDroid. "level" is passed so the macro can ring only for ask/error.
[ "$noPhone" = 1 ] && exit 0
if [ -z "${MACRODROID_WEBHOOK_URL:-}" ]; then
  echo "message-user: MACRODROID_WEBHOOK_URL is not set" >&2
  exit 1
fi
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
