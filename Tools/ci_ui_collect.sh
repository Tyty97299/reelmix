#!/usr/bin/env bash
# Copies the UI evidence out of the simulator container and writes the shard status.
# Usage: ci_ui_collect.sh <udid> <shard> <test outcome>
set -u
UDID="$1"
SHARD="$2"
OUTCOME="${3:-unknown}"
OUT="ui-evidence/$SHARD"
python3 Tools/ui_evidence.py collect --udid "$UDID" --out "$OUT" --shard "$SHARD" || echo "Evidence collection did not find a MediaPicsEvidence folder"
mkdir -p "$OUT"
echo "$OUTCOME" > "$OUT/status.txt"
python3 Tools/ui_evidence.py analyze --dir "$OUT" --out "$OUT/analysis.md" || true
ls -la "$OUT" | head -12
echo "Screenshots: $(find "$OUT" -name '*.jpg' | wc -l | tr -d ' ')"
