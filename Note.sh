#!/bin/bash
# Board only (no phone). Same options as MessageUser.sh; see --help.
exec "$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)/MessageUser.sh" --no-phone "$@"
