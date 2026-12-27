#!/bin/bash
# test.sh "<phones>" "<tests>": runs the tests on one phone after the other and collects the pictures.
set -uo pipefail
mkdir -p out
result=0
only=()
for one in $2; do only+=("-only-testing:$one"); done
run=$(ls build/Build/Products/*.xctestrun | head -1)
for size in $1; do
  [ -e "/tmp/phone.$size" ] || Tools/ci/phones.sh "$size"
  for _ in $(seq 400); do [ -e "/tmp/phone.$size.ready" ] && break; sleep 1; done
  id=$(cat "/tmp/phone.$size")
  echo "== $size"
  export TEST_RUNNER_DUSK_PHONE=$id TEST_RUNNER_DUSK_SIZE=$size
  xcodebuild test-without-building -xctestrun "$run" -destination "id=$id" -resultBundlePath "out/$size.xcresult" \
    ${only[@]+"${only[@]}"} > "out/$size.log" 2>&1 || result=1
  awk '/^Test Case.*(passed|failed)/ {print; show=0; next} /error: -/ {show=70} /^    t = / {show=0} show>0 {print; show--}' \
    "out/$size.log" | cut -c1-240 | head -300
  grep -h "^rows:" "out/$size.log"
  xcrun xcresulttool export attachments --path "out/$size.xcresult" --output-path "out/$size" > /dev/null 2>&1
  python3 - "$size" <<'P'
import json, pathlib, sys
folder = pathlib.Path("out") / sys.argv[1]
manifest = folder / "manifest.json"
if manifest.exists():
    for test in json.loads(manifest.read_text()):
        for a in test.get("attachments", []):
            old = folder / a["exportedFileName"]
            name = a.get("suggestedHumanReadableName", old.name)
            name = name.split("_")[0] + old.suffix if name.count("_") else name
            if not old.exists(): continue
            if old.suffix == ".png" and (name[:1].isdigit() or name.startswith("store")): old.rename(folder / name.replace("/", "-"))
            else: old.unlink()
    manifest.unlink()
P
  xcrun simctl shutdown "$id" || true
done
rm -rf out/*.xcresult
# If the app has crashed, its report says where.
cp ~/Library/Logs/DiagnosticReports/Dusk* out/ 2>/dev/null
cp /tmp/control.log out/ 2>/dev/null
sudo cp /tmp/sshd.log out/sshd.log 2>/dev/null; sudo chown "$(whoami)" out/sshd.log 2>/dev/null
# The password is only good for this run, still it does not belong into a log.
sed -i '' "s/${TEST_RUNNER_DUSK_PASSWORD:-nothing}/(password)/g" out/*.log
exit $result
