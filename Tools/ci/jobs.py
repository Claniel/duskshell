"""Turns the inputs of the workflow into jobs: one for each phone, or for several that are joined with a plus."""
import json
import os

RUNNER = {"small": "macos-26", "middle": "macos-26", "big": "macos-26", "pad": "macos-26", "old": "macos-15", "oldest": "macos-15"}
what = os.environ["WHAT"].split()
jobs = []
if "test" in what:
    jobs += [{"what": "test", "phone": phone, "runner": RUNNER[phone.split("+")[0]]} for phone in os.environ["PHONES"].split()]
if "ipa" in what:
    jobs.append({"what": "ipa", "runner": "macos-26"})
if not jobs:
    jobs.append({"what": "build", "runner": "macos-26"})
print("jobs=" + json.dumps(jobs))
