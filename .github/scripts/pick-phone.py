"""Picks the biggest iPhone and iPad on the newest iOS this Mac can run and prints them for GITHUB_ENV.

    python3 pick-phone.py devices.json     (from: xcrun simctl list devices available -j)
"""
import json
import re
import sys


def version(key):
    """com.apple.CoreSimulator.SimRuntime.iOS-26-2 -> (26, 2)"""
    return tuple(int(n) for n in re.findall(r"\d+", key.split("iOS")[-1]))


runtimes = json.load(open(sys.argv[1]))["devices"]
newest = sorted((k for k in runtimes if "iOS" in k), key=version, reverse=True)
# A Pro Max on the newest iOS that has one; failing that, any iPhone.
for wanted in ("Pro Max", "iPhone"):
    found = [(key, d) for key in newest for d in runtimes[key]
             if d["name"].startswith("iPhone") and wanted in d["name"]]
    if found:
        key, chosen = found[0]
        print("DEVICE=" + chosen["udid"])
        print("DEVICE_NAME=" + chosen["name"])
        print("DEVICE_OS=iOS " + ".".join(str(n) for n in version(key)))
        break

# The same for an iPad: a 13 inch Pro, failing that any iPad.
for wanted in ("Pro 13-inch", "iPad"):
    found = [d for key in newest for d in runtimes[key]
             if d["name"].startswith("iPad") and wanted in d["name"]]
    if found:
        print("IPAD=" + found[0]["udid"])
        print("IPAD_NAME=" + found[0]["name"])
        break
