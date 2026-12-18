"""Picks the biggest iPhone on the newest iOS this Mac can run and prints it for GITHUB_ENV.

    python3 pick-phone.py devices.json     (from: xcrun simctl list devices available -j)
"""
import json
import re
import sys


def version(key):
    """com.apple.CoreSimulator.SimRuntime.iOS-26-2 -> (26, 2)"""
    return tuple(int(n) for n in re.findall(r"\d+", key.split("iOS")[-1]))


runtimes = json.load(open(sys.argv[1]))["devices"]
for key in sorted((k for k in runtimes if "iOS" in k), key=version, reverse=True):
    phones = [d for d in runtimes[key] if d["name"].startswith("iPhone")]
    if not phones:
        continue
    big = [d for d in phones if "Pro Max" in d["name"]]
    chosen = (big or phones)[0]
    print("DEVICE=" + chosen["udid"])
    print("DEVICE_NAME=" + chosen["name"])
    print("DEVICE_OS=iOS " + ".".join(str(n) for n in version(key)))
    break
