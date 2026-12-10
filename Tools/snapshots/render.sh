#!/bin/zsh
# Renders README screenshots into docs/ using a throwaway demo profile (never your real data).
set -euo pipefail
cd "$(dirname "$0")/../.."
DEMO=$(mktemp -d)
python3 - "$DEMO" <<'PY'
import json, sys, datetime as dt, random
random.seed(7)
out = open(sys.argv[1] + "/sessions.jsonl", "w")
tasks = ["Write the README", "Client proposal", "SQL model refactor", "Reading", "Inbox zero"]
today = dt.datetime.now().replace(hour=9, minute=0, second=0, microsecond=0)
for d in range(6, -1, -1):
    day = today - dt.timedelta(days=d)
    for b in range(random.randint(2, 6)):
        start = day + dt.timedelta(minutes=60 * b)
        mins = random.choice([25, 25, 50])
        out.write(json.dumps({"start": start.strftime("%Y-%m-%dT%H:%M:%SZ"),
                              "end": (start + dt.timedelta(minutes=mins)).strftime("%Y-%m-%dT%H:%M:%SZ"),
                              "minutes": mins, "task": random.choice(tasks), "mode": "Deep Work", "completed": True}) + "\n")
PY
BIN="$DEMO/snapper"
swiftc -swift-version 5 -target "$(uname -m)-apple-macos13.0" $(ls Sources/*.swift | grep -v main.swift) \
  Tools/snapshots/main.swift Tools/snapshots/render.swift -o "$BIN"
mkdir -p docs
FOCUSFORGE_HOME="$DEMO" "$BIN" docs
for f in docs/popover.png docs/mode-editor.png docs/stats.png docs/break.png docs/toast.png; do sips -f vertical "$f" >/dev/null; done
sips -s format jpeg -s formatOptions 80 -Z 1400 docs/break.png --out docs/break.jpg >/dev/null && rm docs/break.png
sips -s format png -z 256 256 Resources/AppIcon.icns --out docs/icon.png >/dev/null
rm -rf "$DEMO"
