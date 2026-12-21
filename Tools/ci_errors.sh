#!/usr/bin/env bash
# Prints the important lines of an xcodebuild log as GitHub ::error annotations.
# Usage: ci_errors.sh <log> <title> [grep -E pattern]
set +e
LOG="$1"
TITLE="${2:-Xcode}"
PATTERN="${3:-(error:|BUILD FAILED|TEST BUILD FAILED|Testing failed|cannot be found|does not contain)}"
if [ ! -f "$LOG" ]; then
  echo "No log file at $LOG"
  exit 0
fi
LINES=$(grep -E "$PATTERN" "$LOG" | head -30 | sed 's/%/%25/g')
if [ -z "$LINES" ]; then
  LINES=$(tail -n 30 "$LOG" | sed 's/%/%25/g')
fi
printf '%s\n' "$LINES" | while IFS= read -r line; do
  echo "::error title=${TITLE}::${line}"
done

# When a test fails, the xcresult bundle holds the assertion text that xcodebuild
# leaves out of the plain log. Print those failure messages as annotations too.
for RESULT in build-test/Logs/Test/*.xcresult build-ui/Logs/Test/*.xcresult; do
  [ -d "$RESULT" ] || continue
  xcrun xcresulttool get test-results tests --path "$RESULT" 2>/dev/null | python3 -c '
import json, sys
def walk(nodes):
    if isinstance(nodes, dict):
        nodes = nodes.get("children", []) or []
    if not isinstance(nodes, list):
        return
    for node in nodes:
        if not isinstance(node, dict):
            continue
        if node.get("nodeType") == "Failure Message" and node.get("name"):
            print("::error title=Failing test::" + " ".join(str(node["name"]).split())[:600])
        walk(node.get("children", []))
try:
    data = json.load(sys.stdin)
except Exception:
    data = {}
if isinstance(data, dict):
    walk(data.get("testNodes", data.get("children", [])))
' 2>/dev/null | head -30 || true
done
exit 0
