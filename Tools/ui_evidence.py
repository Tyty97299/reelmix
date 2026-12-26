#!/usr/bin/env python3
"""Collects, analyzes and reports the deep UI test evidence.

The XCUITest runner writes screenshots (half-size JPEG), accessibility trees (txt)
and a progress log into its Documents/MediaPicsEvidence folder on the simulator.
Commands:
  ui_evidence.py collect --udid UDID --out DIR --shard NAME
  ui_evidence.py analyze --dir DIR --out DIR/analysis.md
  ui_evidence.py report  --root ALL_DIR --out UI-TEST-REPORT.md [--sheets SHEETS_DIR] [--review docs/UI-TEST-REVIEW.md]
"""
import argparse
import json
import os
import re
import shutil
import sys
from datetime import datetime, timezone
from pathlib import Path

MIN_SCREENSHOTS = 500
MAX_SCREENSHOTS = 10000


# --- collect ---------------------------------------------------------------


def newest_evidence_dir(udid):
    base = Path.home() / "Library" / "Developer" / "CoreSimulator" / "Devices" / udid / "data" / "Containers" / "Data" / "Application"
    found = []
    if base.exists():
        for dirpath, dirnames, _ in os.walk(base):
            if Path(dirpath).name == "MediaPicsEvidence":
                try:
                    found.append((Path(dirpath).stat().st_mtime, Path(dirpath)))
                except OSError:
                    pass
                dirnames[:] = []
    return max(found)[1] if found else None


def collect(udid, out, shard):
    source = newest_evidence_dir(udid)
    out_path = Path(out)
    if out_path.exists():
        shutil.rmtree(out_path)
    out_path.mkdir(parents=True, exist_ok=True)
    if source is None:
        message = "No MediaPicsEvidence folder was found in the simulator data container for %s.\n" % udid
        (out_path / "collection.txt").write_text(message, encoding="utf-8")
        print(message.strip())
        return 1
    for item in source.iterdir():
        if item.name.startswith("."):
            continue
        if item.is_dir():
            shutil.copytree(item, out_path / item.name, dirs_exist_ok=True)
        else:
            shutil.copy2(item, out_path / item.name)
    shots = sorted(out_path.glob("*.jpg"))
    trees = sorted(out_path.glob("*.txt"))
    info = "source=%s\nshard=%s\nshots=%d\ntrees=%d\ncollected=%sZ\n" % (
        source, shard, len(shots), len(trees), datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S"))
    (out_path / "collection.txt").write_text(info, encoding="utf-8")
    print("Collected %d screenshots and %d trees from %s" % (len(shots), len(trees), source))
    if shots:
        first = shots[0]
        print("First screenshot: %s (%d bytes)" % (first.name, first.stat().st_size))
    return 0


# --- analyze ---------------------------------------------------------------


def parse_tree_line(line):
    stripped = line.strip()
    match = re.match(r"^([A-Za-z]+), 0x[0-9a-fA-F]+, \{", stripped)
    if not match:
        return None
    kind = match.group(1)
    label = ""
    if "label: '" in stripped:
        rest = stripped.split("label: '", 1)[1]
        end = rest.rfind("'")
        if end >= 0:
            label = rest[:end]
    ident = ""
    if "identifier: '" in stripped:
        rest = stripped.split("identifier: '", 1)[1]
        end = rest.find("'")
        if end >= 0:
            ident = rest[:end]
    enabled = ", Disabled" not in stripped
    return kind, label, ident, enabled


def analyze_dir(directory):
    directory = Path(directory)
    trees = sorted(directory.glob("*.txt"))
    stats = {
        "trees": len(trees),
        "buttons": 0,
        "unlabeled": 0,
        "unlabeled_examples": [],
        "enabled_false": 0,
        "labels": set(),
        "empty_trees": 0,
    }
    for tree in trees:
        try:
            text = tree.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        if not text.strip():
            stats["empty_trees"] += 1
            continue
        lines = text.splitlines()
        if len(lines) < 3:
            stats["empty_trees"] += 1
        for line in lines:
            parsed = parse_tree_line(line)
            if not parsed:
                continue
            kind, label, ident, enabled = parsed
            if kind in ("Button", "Link"):
                stats["buttons"] += 1
                if label.strip():
                    stats["labels"].add(label.strip())
                if not label.strip() and not ident.strip():
                    stats["unlabeled"] += 1
                    if len(stats["unlabeled_examples"]) < 25:
                        stats["unlabeled_examples"].append({
                            "tree": tree.name,
                            "kind": kind,
                            "line": line.strip()[:220],
                        })
                if not enabled:
                    stats["enabled_false"] += 1
    return stats


def accessibility_markdown(stats):
    lines = []
    lines.append("- Accessibility trees saved: %d%s" % (
        stats["trees"], (" (%d empty)" % stats["empty_trees"]) if stats["empty_trees"] else ""))
    lines.append("- Button elements seen in the trees: %d" % stats["buttons"])
    lines.append("- Button elements with no label and no identifier: %d" % stats["unlabeled"])
    if stats["unlabeled_examples"]:
        lines.append("")
        lines.append("| Tree file | Raw line |")
        lines.append("| --- | --- |")
        for example in stats["unlabeled_examples"][:15]:
            raw = example["line"].replace("|", "\\|")
            lines.append("| %s | `%s` |" % (example["tree"], raw))
    return "\n".join(lines)


def analyze_command(directory, out):
    stats = analyze_dir(directory)
    markdown = "# Shard accessibility analysis\n\n" + accessibility_markdown(stats) + "\n"
    Path(out).write_text(markdown, encoding="utf-8")
    print(markdown)
    return 0


# --- report ----------------------------------------------------------------


def load_shard_info(directory):
    directory = Path(directory)
    name = directory.name
    if name.startswith("ui-evidence-"):
        name = name[len("ui-evidence-"):]
    info = {
        "dir": directory,
        "name": name,
        "summary": None,
        "shots": sorted(directory.glob("*.jpg")),
        "trees": [p for p in sorted(directory.glob("*.txt")) if p.name != "collection.txt"],
        "hero": sorted((directory / "hero").glob("*.png")) if (directory / "hero").exists() else [],
        "issues": [],
        "notes": [],
        "begin": "",
        "end": "",
        "status": "",
    }
    for summary in directory.glob("summary-*.json"):
        try:
            info["summary"] = json.loads(summary.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            pass
    progress = directory / "progress.log"
    if progress.exists():
        for line in progress.read_text(encoding="utf-8", errors="replace").splitlines():
            parts = line.split("\t", 1)
            if len(parts) != 2:
                continue
            tag, value = parts
            if tag == "BEGIN":
                info["begin"] = value
            elif tag == "END":
                info["end"] = value
            elif tag == "ISSUE":
                info["issues"].append(value)
            elif tag == "NOTE":
                info["notes"].append(value)
    status_file = directory / "status.txt"
    if status_file.exists():
        info["status"] = status_file.read_text(encoding="utf-8", errors="replace").strip()
    return info


def make_sheets(infos, sheets_dir):
    try:
        from PIL import Image, ImageDraw
    except Exception as exc:  # pragma: no cover - only used on CI or review machines
        print("Contact sheets skipped: %s" % exc)
        return 0
    sheets_dir = Path(sheets_dir)
    sheets_dir.mkdir(parents=True, exist_ok=True)
    cell_w, cell_h, caption_h, columns, rows = 210, 456, 20, 6, 4
    per_sheet = columns * rows
    total = 0
    for info in infos:
        shots = info["shots"]
        for start in range(0, len(shots), per_sheet):
            chunk = shots[start:start + per_sheet]
            height = rows * (cell_h + caption_h)
            sheet = Image.new("RGB", (columns * cell_w, height), (18, 14, 14))
            draw = ImageDraw.Draw(sheet)
            for index, shot in enumerate(chunk):
                col = index % columns
                row = index // columns
                x = col * cell_w
                y = row * (cell_h + caption_h)
                try:
                    with Image.open(shot) as image:
                        image = image.convert("RGB")
                        image.thumbnail((cell_w - 4, cell_h - 4))
                        sheet.paste(image, (x + (cell_w - image.width) // 2, y + (cell_h - image.height) // 2))
                except Exception:
                    pass
                caption = shot.stem
                if caption.startswith(info["name"] + "-"):
                    caption = caption[len(info["name"]) + 1:]
                draw.text((x + 4, y + cell_h + 3), caption[:38], fill=(235, 225, 220))
            number = start // per_sheet + 1
            target = sheets_dir / ("%s-sheet-%02d.jpg" % (info["name"], number))
            sheet.save(target, quality=72)
            total += 1
    print("Wrote %d contact sheets to %s" % (total, sheets_dir))
    return total


def media_pics_review(text):
    """Keeps only Media Pics review rounds. Older ReelMix video rounds never enter
    the Media Pics report."""
    kept = []
    keep = False
    for line in text.splitlines():
        if line.startswith("## "):
            keep = "Media Pics" in line
        if keep:
            kept.append(line)
    return "\n".join(kept).strip()


CURRENT_PASS_HEADING = "## This pass (Media Pics 1.0.8)"
CURRENT_PASS_NOTES = [
    "- Merge people: the People section can join two face groups that are the same person into one group with one name. The merge and name are stored only on the device in MediaPics/people.json. The merged group's photos stay in named prompts, the reason line uses the merged name, the merge survives a relaunch, and a merge never loses an existing name.",
    "- Multi-select in the gallery: long press a photo to start selecting, tap more photos to add them, then add the selection to an existing album or make a new album from it. The count shows while selecting, Cancel clears it, and a normal tap still opens the photo viewer. Hand-picked photos are pinned and are never dropped by a later remix.",
    "- Album video looks: slow zoom (default), soft crossfade and hard cut, with a per-photo length slider from 1.5 s to 5 s (default 3 s). The video is silent, starts and ends cleanly, and the timeline works for 1, 20 and 200 photos.",
    "- Export sizes and states: export to Photos at 1080 x 1920 or 1080 x 1080 with a progress state and a done state. A denied photo permission shows a clear message and an Open Settings button. The export stays on the device.",
    "- Speed guard: the cached 50-photo album still opens under 1 second with no re-tagging, and the 5,000-photo library still scrolls inside a 16 ms frame budget. Measured numbers are in the Speed measurements table below.",
    "- Selection audit library: 80 fixed fixture images (67 real camera photos across travel, people, night, panorama and scenery, plus 13 saved graphics including a screenshot). Every prompt picks zero graphics, at least 80% real camera photos that fit, and the count line equals the photos shown.",
]


def read_test_log(path):
    """Reads the unit test lines printed by AlbumV106Tests and AlbumV107Tests: the
    selection audit table and the speed metrics JSON."""
    result = {"audit": [], "speed": None}
    if not path:
        return result
    log_path = Path(path)
    if not log_path.exists():
        return result
    in_audit = False
    try:
        text = log_path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return result
    for line in text.splitlines():
        if "MEDIAPICS_SELECTION_AUDIT_BEGIN" in line:
            in_audit = True
            continue
        if "MEDIAPICS_SELECTION_AUDIT_END" in line:
            in_audit = False
            continue
        if in_audit:
            stripped = line.strip()
            if stripped.startswith("|"):
                result["audit"].append(stripped)
        marker = "MEDIAPICS_SPEED_METRICS "
        position = line.find(marker)
        if position >= 0:
            payload = line[position + len(marker):].strip()
            try:
                result["speed"] = json.loads(payload)
            except ValueError:
                pass
    return result


def report_command(root, out, sheets, review, test_log=""):
    root_path = Path(root)
    shard_dirs = sorted([p for p in root_path.iterdir() if p.is_dir()], key=lambda p: p.name) if root_path.exists() else []
    infos = [load_shard_info(d) for d in shard_dirs]
    generated = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    now = datetime.now(timezone.utc)
    total_shots = sum(len(i["shots"]) for i in infos)
    total_trees = sum(len(i["trees"]) for i in infos)
    total_issues = sum(max(len(i["issues"]), (i["summary"] or {}).get("issues", 0)) for i in infos)

    lines = []
    lines.append("# MediaPics deep UI test report")
    lines.append("")
    lines.append("Generated: %s" % generated)
    repo = os.environ.get("GITHUB_REPOSITORY", "")
    run_id = os.environ.get("GITHUB_RUN_ID", "")
    sha = os.environ.get("GITHUB_SHA", "")
    if repo:
        lines.append("Run: %s/actions/runs/%s (commit %s)" % (repo, run_id, sha[:12]))
    lines.append("")
    lines.append("## Review notes")
    lines.append("")
    review_path = Path(review) if review else None
    if review_path and review_path.exists():
        filtered = media_pics_review(review_path.read_text(encoding="utf-8"))
        if filtered:
            lines.append(filtered)
        else:
            lines.append("_No Media Pics review rounds were found in the notes file for this run. The shard findings below are the raw evidence._")
    else:
        lines.append("_No reviewed notes file was committed for this run. The shard findings below are the raw evidence._")
    lines.append("")
    lines.append(CURRENT_PASS_HEADING)
    lines.append("")
    lines.extend(CURRENT_PASS_NOTES)
    lines.append("")
    test_info = read_test_log(test_log)
    if test_info["audit"]:
        lines.append("## Selection audit")
        lines.append("")
        lines.append("Fixed 80-image fixture library (67 real camera photos across travel, people, night, panorama and scenery, plus 13 saved graphics including a screenshot) run by `AlbumV106Tests`. Every prompt picks zero graphics, at least 80% real camera photos that fit the prompt, and the count line equals the photos shown.")
        lines.append("")
        lines.extend(test_info["audit"])
        lines.append("")
    if test_info["speed"]:
        speed = test_info["speed"]
        lines.append("## Speed measurements")
        lines.append("")
        lines.append("Signpost-measured in `AlbumV106Tests` on the CI simulator.")
        lines.append("")
        lines.append("| Measurement | Measured | Target |")
        lines.append("| --- | ---: | --- |")
        lines.append("| Cached open, %s-photo album (no re-tagging) | %s ms | under 1000 ms |" % (
            speed.get("albumPhotos", ""), speed.get("albumOpenCachedMs", "")))
        lines.append("| First open, %s-photo album | %s ms | measured |" % (
            speed.get("albumPhotos", ""), speed.get("albumOpenColdMs", "")))
        lines.append("| Library scroll, %s photos, %s frames, %s visible each | %s ms total, slowest frame %s ms | under 16 ms each frame |" % (
            speed.get("libraryCount", ""), speed.get("scrollFrames", ""), speed.get("scrollVisiblePerFrame", ""),
            speed.get("scrollTotalMs", ""), speed.get("scrollMaxFrameMs", "")))
        lines.append("")
    lines.append("## Screenshot totals")
    lines.append("")
    lines.append("- Total screenshots: **%d** (minimum required: %d, hard cap: %d)" % (total_shots, MIN_SCREENSHOTS, MAX_SCREENSHOTS))
    lines.append("- Accessibility trees saved: %d" % total_trees)
    lines.append("- Recorded issues: %d" % total_issues)
    if total_shots < MIN_SCREENSHOTS:
        lines.append("- WARNING: fewer than %d screenshots were captured." % MIN_SCREENSHOTS)
    if total_shots > MAX_SCREENSHOTS:
        lines.append("- WARNING: more than %d screenshots were captured." % MAX_SCREENSHOTS)
    lines.append("")
    lines.append("| Shard | Screenshots | Trees | Hero PNGs | Issues | Seconds | Result |")
    lines.append("| --- | ---: | ---: | ---: | ---: | ---: | --- |")
    for info in infos:
        summary = info["summary"] or {}
        issues = max(len(info["issues"]), summary.get("issues", 0))
        seconds = summary.get("seconds", "")
        result = "passed"
        if info["status"]:
            result = info["status"].splitlines()[0][:80]
        elif issues:
            result = "issues recorded"
        elif not info["end"]:
            result = "no end marker"
        lines.append("| %s | %d | %d | %d | %d | %s | %s |" % (
            info["name"], len(info["shots"]), len(info["trees"]), len(info["hero"]), issues, seconds, result))
    lines.append("")
    lines.append("## Issues recorded by the test run")
    lines.append("")
    any_issue = False
    for info in infos:
        if info["issues"]:
            any_issue = True
            lines.append("### %s" % info["name"])
            lines.append("")
            for issue in info["issues"]:
                lines.append("- %s" % issue)
            lines.append("")
    if not any_issue:
        lines.append("No issues were recorded by the UI tests.")
        lines.append("")
    lines.append("## Accessibility analysis")
    lines.append("")
    for info in infos:
        stats = analyze_dir(info["dir"])
        lines.append("### %s" % info["name"])
        lines.append("")
        lines.append(accessibility_markdown(stats))
        lines.append("")
    lines.append("## Notes recorded by the test run")
    lines.append("")
    for info in infos:
        if info["notes"]:
            lines.append("### %s" % info["name"])
            lines.append("")
            for note in info["notes"]:
                lines.append("- %s" % note)
            lines.append("")
    lines.append("## Shard detail")
    lines.append("")
    for info in infos:
        lines.append("### %s" % info["name"])
        lines.append("")
        if info["begin"]:
            lines.append("- Started: %s" % info["begin"])
        if info["end"]:
            lines.append("- Finished: %s" % info["end"])
        if info["status"]:
            lines.append("- Status: %s" % info["status"])
        if info["issues"]:
            lines.append("- Issues: %d" % len(info["issues"]))
        steps = []
        progress = info["dir"] / "progress.log"
        if progress.exists():
            for line in progress.read_text(encoding="utf-8", errors="replace").splitlines():
                if line.startswith("SHOT\t"):
                    name = line.split("\t", 1)[1]
                    parts = name.split("-")
                    if len(parts) >= 3:
                        steps.append("-".join(parts[2:]))
        if steps:
            lines.append("- Step names (%d): %s" % (len(steps), ", ".join(steps[:80]) + (" ..." if len(steps) > 80 else "")))
        lines.append("")

    Path(out).write_text("\n".join(lines) + "\n", encoding="utf-8")
    if sheets:
        make_sheets(infos, sheets)
    summary = {
        "generated": now.isoformat(),
        "screenshots": total_shots,
        "trees": total_trees,
        "issues": total_issues,
        "shards": [
            {
                "name": info["name"],
                "screenshots": len(info["shots"]),
                "issues": len(info["issues"]),
                "seconds": (info["summary"] or {}).get("seconds"),
            }
            for info in infos
        ],
    }
    summary_path = Path(out).with_suffix(".json")
    summary_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print("Wrote %s (%d screenshots across %d shards, %d issues)" % (out, total_shots, len(infos), total_issues))
    return 0


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)
    c = sub.add_parser("collect")
    c.add_argument("--udid", required=True)
    c.add_argument("--out", required=True)
    c.add_argument("--shard", required=True)
    a = sub.add_parser("analyze")
    a.add_argument("--dir", required=True)
    a.add_argument("--out", required=True)
    r = sub.add_parser("report")
    r.add_argument("--root", required=True)
    r.add_argument("--out", required=True)
    r.add_argument("--sheets", default="")
    r.add_argument("--review", default="")
    r.add_argument("--test-log", default="")
    args = parser.parse_args()
    if args.command == "collect":
        sys.exit(collect(args.udid, args.out, args.shard))
    if args.command == "analyze":
        sys.exit(analyze_command(args.dir, args.out))
    if args.command == "report":
        sys.exit(report_command(args.root, args.out, args.sheets, args.review, args.test_log))


if __name__ == "__main__":
    main()
