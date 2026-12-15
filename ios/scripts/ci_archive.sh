#!/bin/bash
# Release 아카이브 — ios-release.yml(서명) 과 ios-release-check.yml(서명 없이 예행)이 같은 명령을 쓴다.
# usage: ci_archive.sh ARCHIVE_PATH [xcodebuild 에 더 넘길 것 …]      (ios/ 에서)
set -o pipefail
OUT="$1"; shift
LOG="${RUNNER_TEMP:-/tmp}/archive.log"
xcodebuild archive \
  -project StepUp.xcodeproj -scheme StepUp -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$OUT" \
  -skipPackagePluginValidation -skipMacroValidation \
  "$@" > "$LOG" 2>&1
rc=$?
grep -E "error:|warning: .*[Ss]ign|\*\* ARCHIVE" "$LOG" | awk '!seen[$0]++' | head -80 || true
if [ "$rc" -ne 0 ] || [ ! -d "$OUT" ]; then
  echo "::group::아카이브 로그 끝 80줄"; tail -80 "$LOG"; echo "::endgroup::"
  echo "::error::아카이브 실패"
  exit 1
fi
