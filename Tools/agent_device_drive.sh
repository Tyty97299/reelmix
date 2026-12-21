#!/usr/bin/env bash
# Drives MediaPics with Callstack's agent-device CLI on a booted iOS simulator.
#
# Usage:
#   agent_device_drive.sh prepare <udid>
#   agent_device_drive.sh drive <udid>
#
# Every command's exit status is written to ui-evidence/agent/commands.txt.
# The script always exits 0: the agent-device pass is supplementary evidence and
# the XCUITest shards are the source of truth. When the CLI screenshot fails,
# `xcrun simctl io screenshot` takes the picture instead so the evidence still
# shows what the screen looked like.
set -uo pipefail

MODE="${1:-drive}"
UDID="${2:-}"
BUNDLE="com.tyty97299.reelmix"
OUT="ui-evidence/agent"
LOG="$OUT/agent.log"
CMDS="$OUT/commands.txt"
CLI="${AGENT_DEVICE_BIN:-agent-device}"
SHOTS=0
LAST_TXT="$OUT/steps/last.txt"

mkdir -p "$OUT/steps"
touch "$LOG" "$CMDS"

log() { echo "[agent-device $(date +%H:%M:%S)] $*" | tee -a "$LOG"; }

ad() { "$CLI" --platform ios --udid "$UDID" "$@"; }

attempt() {
  local label="$1"
  shift
  echo "\$ $CLI --platform ios --udid $UDID $*" >> "$LOG"
  if ad "$@" >> "$LOG" 2>&1; then
    echo "OK   $label" >> "$CMDS"
    return 0
  fi
  echo "FAIL $label :: $CLI $*" >> "$CMDS"
  return 1
}

refresh() {
  ad snapshot -i > "$LAST_TXT" 2>> "$LOG" || true
}

has() {
  grep -qi -- "$1" "$LAST_TXT" 2>/dev/null
}

shot() {
  local name="$1"
  SHOTS=$((SHOTS + 1))
  local slug stem path
  slug=$(echo "$name" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9' '-' | tr -s '-' | sed 's/^-//; s/-$//')
  stem=$(printf "%03d-%s" "$SHOTS" "$slug")
  path="$OUT/steps/$stem.png"
  if ! ad screenshot --out "$path" >> "$LOG" 2>&1 || [ ! -s "$path" ]; then
    echo "CLI screenshot failed for $stem; using simctl fallback" >> "$LOG"
    echo "FALLBACK screenshot $stem" >> "$CMDS"
    xcrun simctl io "$UDID" screenshot "$path" >> "$LOG" 2>&1 || true
  fi
  ad snapshot -i > "$OUT/steps/$stem.txt" 2>> "$LOG" || true
  if [ -s "$OUT/steps/$stem.txt" ]; then
    cp "$OUT/steps/$stem.txt" "$LAST_TXT"
  fi
}

prepare() {
  log "Preparing the agent-device iOS runner for simulator $UDID"
  "$CLI" --version >> "$LOG" 2>&1 || true
  "$CLI" --help >> "$LOG" 2>&1 || true
  # Two short tries only: the cloud runner daemon has timed out at 10 minutes before.
  local ok=0
  if "$CLI" prepare ios-runner --platform ios --timeout 90000 >> "$LOG" 2>&1; then
    ok=1
  elif "$CLI" --platform ios prepare ios-runner --timeout 90000 >> "$LOG" 2>&1; then
    ok=1
  fi
  if [ "$ok" = "1" ]; then
    echo "OK   prepare ios-runner" >> "$CMDS"
    log "agent-device ios-runner prepared"
  else
    echo "FAIL prepare ios-runner :: see $LOG" >> "$CMDS"
    log "agent-device ios-runner prepare failed; the drive step will try the direct runner path"
  fi
  ad doctor >> "$LOG" 2>&1 || "$CLI" doctor >> "$LOG" 2>&1 || true
  exit 0
}

drive() {
  log "Driving $BUNDLE on $UDID with $CLI"
  "$CLI" --version >> "$LOG" 2>&1 || true
  # Install the app this job built so agent-device and the simctl fallback can open it.
  local app="build-agent/Build/Products/Debug-iphonesimulator/MediaPics.app"
  if [ -d "$app" ]; then
    xcrun simctl install "$UDID" "$app" >> "$LOG" 2>&1 || true
  fi
  if attempt "open app" open "$BUNDLE" --relaunch; then
    log "Opened the app with agent-device"
  else
    log "agent-device open failed; launching with simctl so screenshots can still be taken"
    xcrun simctl launch "$UDID" "$BUNDLE" >> "$LOG" 2>&1 || true
  fi
  sleep 5
  shot "home-first-run"

  if attempt "press Allow Full Access" press 'label="Allow Full Access"'; then
    sleep 2
    shot "permission-alert"
    ad alert get >> "$LOG" 2>&1 || true
    # iOS 26 names the button "Allow Full Access"; --label picks it exactly.
    attempt "alert accept Full Access" alert accept --label "Allow Full Access" || true
    sleep 2
    shot "after-allow"
  else
    log "Allow Full Access was not pressed; the flow continues with the current screen"
  fi

  # The snapshot tiers are slow on a loaded runner, so the wait is short and takes few shots.
  local waited=0 ready=0
  while [ "$waited" -lt 18 ]; do
    refresh
    if has "All photos tagged" || has "0 of 0 photos tagged"; then
      ready=1
      break
    fi
    if [ "$waited" -eq 0 ]; then
      shot "waiting-for-tagging"
    fi
    sleep 5
    waited=$((waited + 1))
  done
  log "Library ready: $ready (waited about $((waited * 5)) s)"
  shot "gallery"

  attempt "quantity chip 30-50 photos" press 'label="30-50 photos"' || true
  sleep 1
  shot "quantity-30-50"
  attempt "orientation chip Portrait" press 'label="Portrait"' || true
  sleep 1
  shot "orientation-portrait"
  attempt "orientation chip Any" press 'label="Any"' || true
  sleep 1
  shot "orientation-any"

  local tab
  for tab in Settings; do
    attempt "tab $tab" press "label=\"$tab\"" || true
    sleep 2
    shot "tab-$(echo "$tab" | tr '[:upper:]' '[:lower:]')"
  done
  attempt "press Photo tags" press 'label="Photo tags"' || true
  sleep 2
  shot "photo-tags"
  attempt "press Done" press 'label="Done"' || true
  sleep 1
  attempt "tab Albums" press 'label="Albums"' || true
  sleep 2
  shot "gallery-again"
  attempt "press AI album" press 'label="AI album"' || true
  sleep 3
  shot "after-ai-album"
}

finish() {
  local failed okc fallbacks
  failed=$(grep -c '^FAIL' "$CMDS" 2>/dev/null || true)
  okc=$(grep -c '^OK' "$CMDS" 2>/dev/null || true)
  fallbacks=$(grep -c '^FALLBACK' "$CMDS" 2>/dev/null || true)
  failed=${failed:-0}
  okc=${okc:-0}
  fallbacks=${fallbacks:-0}
  cat > "$OUT/status.txt" <<EOF
agent-device: ${SHOTS} screenshots, ${okc} commands ok, ${failed} commands failed, ${fallbacks} simctl fallbacks. See commands.txt and agent.log.
EOF
  cat > "$OUT/summary-agent.json" <<EOF
{"shard": "agent", "screenshots": ${SHOTS}, "issues": ${failed}, "seconds": 0, "issueList": [], "notes": []}
EOF
  log "Done: $SHOTS screenshots, $okc commands ok, $failed failed, $fallbacks fallbacks"
  exit 0
}

case "$MODE" in
  prepare)
    prepare
    ;;
  drive)
    drive
    finish
    ;;
  *)
    echo "Usage: $0 prepare|drive <udid>" >&2
    exit 0
    ;;
esac
