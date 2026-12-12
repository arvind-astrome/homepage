#!/bin/bash
# Repo copy of message-user: loads SECRET.env, then runs MessageUserBody.sh.
# Run  ./MessageUser.sh --help  for all options. (For a single deployable file, run Build.sh.)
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

exec bash "$SCRIPT_DIR/MessageUserBody.sh" "$@"
