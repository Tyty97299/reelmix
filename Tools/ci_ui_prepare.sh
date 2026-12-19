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
  xcrun simctl addmedia "$UDID" .ci-samples/*.png
  sleep 3
fi
if [ -n "$CONTENT_SIZE" ]; then
  echo "Setting text size to $CONTENT_SIZE"
  xcrun simctl ui "$UDID" content_size "$CONTENT_SIZE"
fi
if [ -n "$APPEARANCE" ]; then
  echo "Setting appearance to $APPEARANCE"
  xcrun simctl ui "$UDID" appearance "$APPEARANCE"
fi
