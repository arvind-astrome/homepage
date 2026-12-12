#!/bin/sh
# Deploy Worker.js to Puter with your secret filled in (the committed file keeps a placeholder).
#   NOTE_SECRET=yourSecret ./Deploy.sh [workerName]
# Needs the Puter CLI:  npm install -g @heyputer/cli   then   puter login
set -eu
name=${1:-notes-board}
[ -n "${NOTE_SECRET:-}" ] || { echo "Set NOTE_SECRET first" >&2; exit 2; }
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
python3 -c 'import json,os,re,sys
src = open(sys.argv[1]).read()
line = "const SECRET = " + json.dumps(os.environ["NOTE_SECRET"]) + ";"
out, n = re.subn(r"^const SECRET = .*$", lambda m: line, src, count=1, flags=re.M)
assert n == 1, "SECRET line not found"
open(sys.argv[2], "w").write(out)' \
  "$(dirname "$0")/Worker.js" "$dir/Worker.js"
puter worker deploy "$dir/Worker.js" "$name"
echo "Worker URL should be https://$name.puter.work (can take ~30s to go live)"
