#!/bin/bash
# Starts a simulator: small (iPhone SE), middle (17 Pro), big (17 Pro Max), pad (iPad Pro 13), old (iPhone SE with iOS 18),
# oldest (iPhone SE with iOS 17, has to be downloaded first). Writes its number to /tmp/phone.<size>.
set -euo pipefail
size=$1
system=""
case $size in
  small) name="iPhone SE (3rd generation)" ;;
  middle) name="iPhone 17 Pro" ;;
  big) name="iPhone 17 Pro Max" ;;
  pad) name="iPad Pro 13-inch (M5)" ;;
  old) name="iPhone SE (3rd generation)"; system=18 ;;
  oldest) name="iPhone SE (3rd generation)"; system=17 ;;
esac
[ "$system" != 17 ] || xcodebuild -downloadPlatform iOS -buildVersion 17.5 | tail -1
runtime=$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
found = [r for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and r["name"].startswith("iOS " + sys.argv[1])]
print(max(found, key=lambda r: [int(x) for x in r["version"].split(".")])["identifier"])' "$system")
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false
type=$(xcrun simctl list devicetypes -j | python3 -c '
import json, sys
print([d["identifier"] for d in json.load(sys.stdin)["devicetypes"] if d["name"].startswith(sys.argv[1])][0])' "$name")
id=$(xcrun simctl create "Dusk $size" "$type" "$runtime")
echo "$id" > "/tmp/phone.$size"
(
  xcrun simctl bootstatus "$id" -b > /dev/null
  # Without this the first keyboard is an advertisement for swiping.
  xcrun simctl spawn "$id" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
  xcrun simctl spawn "$id" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true
  xcrun simctl status_bar "$id" override --time "18:42" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
  touch "/tmp/phone.$size.ready"
) > "/tmp/phone.$size.log" 2>&1 &
echo "$name, $runtime"
