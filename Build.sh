#!/bin/bash
# Builds Dist/MessageUser: ONE self-contained script (board + phone + your secrets).
#   ./Build.sh
# Install it anywhere on PATH under any name, e.g.
#   cp Dist/MessageUser ~/.local/bin/message-user
# The output contains real secrets: Dist/ is gitignored, so never commit or share it.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$ROOT_DIR/Dist"
OUT_FILE="$OUT_DIR/MessageUser"

[ -f "$ROOT_DIR/SECRET.env" ] || { echo "Missing $ROOT_DIR/SECRET.env" >&2; exit 1; }
set -a
# shellcheck disable=SC1091
. "$ROOT_DIR/SECRET.env"
set +a
: "${NOTE_SECRET:?NOTE_SECRET missing in SECRET.env}"
: "${MACRODROID_WEBHOOK_URL:?MACRODROID_WEBHOOK_URL missing in SECRET.env}"
noteUrl="${NOTE_URL:-https://notes-board.puter.work}"

mkdir -p "$OUT_DIR"
umask 077 # output holds secrets: owner-only
{
  echo '#!/bin/bash'
  echo '# message-user: phone notification + notes board in one file.'
  echo "# Built by Build.sh on $(date -u +%Y-%m-%dT%H:%M:%SZ). CONTAINS SECRETS: do not commit or share."
  echo 'set -euo pipefail'
  # printf %q quotes each value so any characters are safe in bash.
  printf ': "${NOTE_SECRET:=%q}"\n' "$NOTE_SECRET"
  printf ': "${MACRODROID_WEBHOOK_URL:=%q}"\n' "$MACRODROID_WEBHOOK_URL"
  printf ': "${NOTE_URL:=%q}"\n' "$noteUrl"
  echo
  cat "$ROOT_DIR/MessageUserBody.sh"
} > "$OUT_FILE"
chmod 700 "$OUT_FILE"
bash -n "$OUT_FILE"
echo "Built $OUT_FILE"
echo "Install: cp \"$OUT_FILE\" ~/.local/bin/message-user"
