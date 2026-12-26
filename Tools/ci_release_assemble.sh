#!/usr/bin/env bash
# Media Pics v1.0.8 release assembler.
# Assembles the release files from downloaded artifacts and enforces the screenshot range.
# Expects: dist/MediaPics_v1.0.8.ipa, dist/ui/ (ui-test-report), dist/tour/ (ui-evidence-tour),
# dist/evidence/ (every ui-evidence-* artifact for the archive).
set -euo pipefail
test -s dist/MediaPics_v1.0.8.ipa
mkdir -p dist/screenshots
for name in Albums Prompt Album Viewer Scan Settings; do
  test -s "dist/tour/hero/$name.png"
  cp "dist/tour/hero/$name.png" "dist/screenshots/$name.png"
done
cp dist/ui/UI-TEST-REPORT.md dist/UI-TEST-REPORT.md
cp dist/ui/UI-TEST-REPORT.json dist/UI-TEST-SUMMARY.json
cp -R dist/ui/contact-sheets dist/contact-sheets
python3 - <<'PY'
import json
data = json.load(open("dist/ui/UI-TEST-REPORT.json"))
shots = data["screenshots"]
print("Total screenshots: %d across %d shards" % (shots, len(data["shards"])))
for shard in data["shards"]:
    print("  %-10s %4d screenshots, %d issues" % (shard["name"], shard["screenshots"], shard["issues"]))
assert 500 <= shots <= 10000, "screenshot count outside the required range: %d" % shots
PY
(cd dist/evidence && zip -q -r ../UI-Test-Evidence.zip .)
ls -lh dist dist/screenshots
echo "Contact sheets: $(ls dist/contact-sheets | wc -l | tr -d ' ')"
du -sh dist/UI-Test-Evidence.zip
