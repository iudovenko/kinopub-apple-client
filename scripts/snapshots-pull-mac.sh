#!/bin/sh
# Mac snapshot references are recorded inside the sandboxed test runner's container, which nothing else may read.
# ScreenSnapshot attaches each recorded PNG to the result bundle as snapref__<Suite>__<device>__<file>; this copies
# them into SnapshotReferences/<Suite>/<device>/<file> (docs/specs/snapshot-testing.md).
# Usage: scripts/snapshots-pull-mac.sh build/snap-mac.xcresult
set -eu
RESULT="$1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"
xcrun xcresulttool export attachments --path "$RESULT" --output-path "$OUT" >/dev/null
python3 -I - "$OUT" "$ROOT/SnapshotReferences" <<'PY'
import json, os, re, shutil, sys
out, dst = sys.argv[1], sys.argv[2]
for test in json.load(open(os.path.join(out, "manifest.json"))):
    for a in test["attachments"]:
        name = a.get("suggestedHumanReadableName", "")
        if not name.startswith("snapref__"):
            continue
        _, suite, device, rest = name.split("__", 3)
        file = re.sub(r"_\d+_[0-9A-Fa-f-]{36}\.png$", ".png", rest)   # Xcode turns a.b.png into a.b_<n>_<UUID>.png
        target = os.path.join(dst, suite, device, file)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(os.path.join(out, a["exportedFileName"]), target)
        print(os.path.relpath(target, os.path.dirname(dst)))
PY
rm -rf "$OUT"
