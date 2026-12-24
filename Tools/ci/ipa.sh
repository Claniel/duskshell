#!/bin/bash
# The app for a real iPhone, without a signature. A sideloading tool signs it with the Apple account of whoever installs it.
set -euo pipefail
xcodebuild build -project Dusk.xcodeproj -scheme Dusk -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath build -skipPackagePluginValidation -skipMacroValidation COMPILER_INDEX_STORE_ENABLE=NO \
  CODE_SIGNING_ALLOWED=NO > build.log 2>&1 || { grep -E "error:|\*\* " build.log | sort -u | head -60; exit 1; }
app=$(ls -d build/Build/Products/Release-iphoneos/*.app)
rm -rf out/Payload && mkdir -p out/Payload
cp -R "$app" out/Payload/
(cd out && zip -qry Duskshell-unsigned.ipa Payload && rm -rf Payload)
ls -la out "$app"
plutil -p "$app/Info.plist" | grep -E "Version|Minimum|Display|DTXcode|DTPlatform"
