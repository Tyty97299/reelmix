#!/usr/bin/env bash
# Boots a simulator and prepares its status bar, photo library, text size and appearance.
# Usage: ci_ui_prepare.sh <udid> <media:yes|no> <content_size or ""> <appearance or "">
set -euo pipefail
UDID="$1"
MEDIA="${2:-yes}"
CONTENT_SIZE="${3:-}"
APPEARANCE="${4:-}"
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
if [ "$MEDIA" = "yes" ]; then
  imported=0
  for attempt in 1 2 3 4 5; do
    if xcrun simctl addmedia "$UDID" .ci-samples/*.png; then imported=1; break; fi
    echo "addmedia failed (attempt $attempt), waiting for the simulator"
    sleep 10
    xcrun simctl bootstatus "$UDID" -b || true
  done
  if [ "$imported" -ne 1 ]; then
    echo "Could not add the sample photos to the simulator"
    exit 1
  fi
  sleep 8
fi
if [ -n "$CONTENT_SIZE" ]; then
  echo "Setting text size to $CONTENT_SIZE"
  xcrun simctl ui "$UDID" content_size "$CONTENT_SIZE"
fi
if [ -n "$APPEARANCE" ]; then
  echo "Setting appearance to $APPEARANCE"
  xcrun simctl ui "$UDID" appearance "$APPEARANCE"
fi

# Later steps call `xcodebuild` through PATH. Install a small wrapper that runs the
# real xcodebuild and retries once when the UI test runner does not start on the
# simulator ("Failed to initialize for UI testing": a simulator infrastructure
# timeout, not a test failure). The workflow itself does not change.
mkdir -p ui-evidence/.bin
cat > ui-evidence/.bin/xcodebuild <<'SHIM'
#!/usr/bin/env bash
# Wrapper around the real xcodebuild for `test-without-building` only.
REAL="/usr/bin/xcodebuild"
if [ ! -x "$REAL" ]; then REAL="/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild"; fi
LOG="/tmp/xcodebuild-shim.log"
case " $* " in
  *" test-without-building "*)
    "$REAL" "$@" 2>&1 | tee "$LOG"
    rc=${PIPESTATUS[0]}
    if [ "$rc" -ne 0 ] && grep -q "Failed to initialize for UI testing" "$LOG"; then
      echo "The UI test runner did not start on the simulator (simulator infrastructure timeout). Rebooting the simulator and running the test once more."
      UDID=""
      for arg in "$@"; do
        case "$arg" in
          platform=iOS\ Simulator,id=*) UDID="${arg##*id=}" ;;
        esac
      done
      if [ -n "$UDID" ]; then
        xcrun simctl shutdown "$UDID" || true
        sleep 5
        xcrun simctl boot "$UDID" || true
        xcrun simctl bootstatus "$UDID" -b || true
      fi
      "$REAL" "$@"
      exit $?
    fi
    exit "$rc"
    ;;
esac
exec "$REAL" "$@"
SHIM
chmod +x ui-evidence/.bin/xcodebuild
if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$PWD/ui-evidence/.bin" >> "$GITHUB_PATH"
fi
