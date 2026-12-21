#!/usr/bin/env python3
"""Picks (and if needed creates) an iPhone simulator for CI.

Usage:
  python3 Tools/ci_sim.py --kind any|small|large --github-output
"""
import argparse
import json
import os
import subprocess
import sys


def run(args):
    return subprocess.run(args, capture_output=True, text=True)


def list_devices():
    result = run(["xcrun", "simctl", "list", "devices", "available", "-j"])
    data = json.loads(result.stdout or "{}")
    items = []
    for runtime, devices in data.get("devices", {}).items():
        if "iOS" not in runtime:
            continue
        for device in devices:
            if device.get("isAvailable") and "iPhone" in device.get("name", ""):
                items.append({
                    "runtime": runtime,
                    "name": device["name"],
                    "udid": device["udid"],
                    "state": device.get("state", ""),
                })
    return items


def newest_runtime():
    result = run(["xcrun", "simctl", "list", "runtimes", "-j"])
    data = json.loads(result.stdout or "{}")
    best = None
    for runtime in data.get("runtimes", []):
        if not runtime.get("isAvailable") or runtime.get("platform") != "iOS":
            continue
        key = runtime.get("version", "0")
        try:
            key = tuple(int(p) for p in key.split("."))
        except ValueError:
            key = (0,)
        if best is None or key > best[0]:
            best = (key, runtime["identifier"])
    return best[1] if best else None


def create_device(name, preferred_types, runtime):
    result = run(["xcrun", "simctl", "list", "devicetypes", "-j"])
    types = json.loads(result.stdout or "{}").get("devicetypes", [])
    for wanted in preferred_types:
        for device_type in types:
            if wanted.lower() in device_type.get("name", "").lower():
                created = run(["xcrun", "simctl", "create", name, device_type["identifier"], runtime])
                udid = created.stdout.strip()
                if created.returncode == 0 and udid:
                    print("Created simulator %s from %s" % (name, device_type["name"]))
                    return udid
                print("Could not create simulator from %s: %s" % (device_type["name"], created.stderr.strip()))
    return ""


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--kind", default="any", choices=["any", "small", "large"])
    parser.add_argument("--github-output", action="store_true")
    args = parser.parse_args()

    devices = list_devices()
    if not devices:
        print("No iPhone simulators available", file=sys.stderr)
        sys.exit(1)
    runtimes = sorted({device["runtime"] for device in devices})
    newest = runtimes[-1]
    pool = sorted([device for device in devices if device["runtime"] == newest], key=lambda item: item["name"])
    chosen = None

    if args.kind == "small":
        for key in ["SE", "mini", "16e"]:
            for device in pool:
                if key.lower() in device["name"].lower():
                    chosen = device
                    break
            if chosen:
                break
        if chosen is None:
            runtime_id = newest_runtime()
            if runtime_id:
                udid = create_device("MediaPics-Small", ["iPhone SE (3rd generation)", "iPhone 16e", "iPhone 17e", "iPhone 16"], runtime_id)
                if udid:
                    chosen = {"runtime": newest, "name": "MediaPics-Small", "udid": udid, "state": ""}
                else:
                    print("NOTE: could not create a small simulator; using the default iPhone")
    elif args.kind == "large":
        for device in pool:
            if "pro max" in device["name"].lower():
                chosen = device
                break
        if chosen is None:
            runtime_id = newest_runtime()
            if runtime_id:
                udid = create_device("MediaPics-Large", ["iPhone 17 Pro Max", "iPhone 16 Pro Max", "iPhone Air"], runtime_id)
                if udid:
                    chosen = {"runtime": newest, "name": "MediaPics-Large", "udid": udid, "state": ""}
                else:
                    print("NOTE: could not create a large simulator; using the default iPhone")

    if chosen is None:
        for preferred in ["iPhone 17 Pro", "iPhone 17", "iPhone 16 Pro", "iPhone Air", "iPhone 16"]:
            for device in pool:
                if device["name"] == preferred:
                    chosen = device
                    break
            if chosen:
                break
    if chosen is None:
        chosen = pool[0]

    print("Simulator: %s (%s) %s" % (chosen["name"], chosen["runtime"], chosen["udid"]))
    print("iPhones on newest runtime %s: %s" % (newest, ", ".join(device["name"] for device in pool)))
    if args.github_output:
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as handle:
            handle.write("udid=%s\nname=%s\n" % (chosen["udid"], chosen["name"]))
    else:
        print(chosen["udid"])


if __name__ == "__main__":
    main()
