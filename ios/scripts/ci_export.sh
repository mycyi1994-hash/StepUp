#!/bin/bash
# 아카이브에서 App Store 용 .ipa 를 내보낸다 — ios-release.yml 과 ios-release-check.yml(예행 — 서명 없는 아카이브로 선택지 읽기까지)이 같이 쓴다.
# usage: ci_export.sh ARCHIVE SIGNING_JSON APP_BUNDLE_ID TEAM_ID      (ios/ 에서)      env: RUNNER_TEMP
# $RUNNER_TEMP/ExportOptions.plist 를 쓰고 $RUNNER_TEMP/export 에 내보낸다. 끝 값은 xcodebuild 의 것.
set -uo pipefail
ARCHIVE="$1"; SIGNING="$2"; APP="$3"; TEAM="$4"
name_of() { python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$SIGNING" "$1"; }
P_APP=$(name_of "$APP") || exit 1
P_EXT=$(name_of "$APP.liveactivity") || exit 1
cat > "$RUNNER_TEMP/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key><dict>
    <key>$APP</key><string>$P_APP</string>
    <key>$APP.liveactivity</key><string>$P_EXT</string>
  </dict>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
plutil -lint "$RUNNER_TEMP/ExportOptions.plist" > /dev/null || { echo "::error::ExportOptions.plist 가 깨졌다"; exit 1; }
LOG="$RUNNER_TEMP/export.log"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$RUNNER_TEMP/ExportOptions.plist" \
  -exportPath "$RUNNER_TEMP/export" > "$LOG" 2>&1
rc=$?
tail -40 "$LOG"
exit "$rc"
