"""Turns the inputs of the workflow into jobs: one for each phone, or for several that are joined with a plus.
`big@15` asks for a Mac with macOS 15, which has other simulators (iOS 18 and 26.2) and is sometimes free earlier."""
import json
import os

what = os.environ["WHAT"].split()
jobs = []
if "test" in what:
    for entry in os.environ["PHONES"].split():
        phones, _, system = entry.partition("@")
        system = system or ("15" if phones.startswith("old") else "26")
        jobs.append({"what": "test", "phone": phones, "runner": f"macos-{system}"})
if "ipa" in what:
    jobs.append({"what": "ipa", "runner": "macos-26"})
if not jobs:
    jobs.append({"what": "build", "runner": "macos-26"})
print("jobs=" + json.dumps(jobs))
