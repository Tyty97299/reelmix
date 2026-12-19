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
exit 0
