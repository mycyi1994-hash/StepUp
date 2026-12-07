#!/bin/bash
# 서명 재료(asc_signing.py 가 만든 폴더)를 이 러너에 놓는다 — 임시 키체인 + 프로필.
# ios-release.yml 과 ios-release-check.yml(예행)이 같은 스크립트를 쓴다.
# usage: ci_keychain.sh SIGN_DIR      env: RUNNER_TEMP
set -euo pipefail
SIGN="$1"
KC="$RUNNER_TEMP/signing.keychain-db"
P12PASS=$(cat "$SIGN/p12.pass"); echo "::add-mask::$P12PASS"
KCPASS=$(openssl rand -hex 16); echo "::add-mask::$KCPASS"

security create-keychain -p "$KCPASS" "$KC"
security set-keychain-settings -lut 21600 "$KC"
security unlock-keychain -p "$KCPASS" "$KC"
security import "$SIGN/cert.p12" -P "$P12PASS" -A -t cert -f pkcs12 -k "$KC"
# 애플 중간 인증서(러너에 이미 있다 — 없을 때를 위한 덤이라 못 받아도 넘어간다). 어느 것이 발급했든 이어지게 지금 쓰이는 것 모두
WWDR=0
for g in G2 G3 G4 G5 G6; do
  if curl -sSfL --retry 2 --max-time 30 "https://www.apple.com/certificateauthority/AppleWWDRCA$g.cer" -o "$SIGN/wwdr-$g.cer" 2> /dev/null; then
    if security import "$SIGN/wwdr-$g.cer" -k "$KC" > /dev/null 2>&1; then WWDR=$((WWDR + 1)); fi
  fi
done
echo "애플 중간 인증서 ${WWDR}개 넣음"
# codesign 이 묻지 않고 키를 쓰게 한다
security set-key-partition-list -S apple-tool:,apple: -s -k "$KCPASS" "$KC" > /dev/null
# 이 키체인을 찾는 목록에 둔다(GitHub 문서의 차례 그대로 — 시스템 키체인은 따로 늘 찾는다)
security list-keychains -d user -s "$KC"
FOUND=$(security find-identity -p codesigning "$KC" | grep -E "identities found" | tr -s ' \n' ' ' || true)
echo "키체인의 서명 인증서:${FOUND:- 없음}"
case "$FOUND" in
  *" 0 valid identities found"*) echo "::warning::유효한 서명 인증서가 없다고 나옵니다(중간 인증서가 없거나 자체 서명) — 아카이브가 서명에서 멈출 수 있습니다" ;;
esac

# 프로필은 두 곳에(Xcode 16 부터 새 자리 · 그 전 자리도 읽는다) — 파일 이름은 프로필 UUID
shopt -s nullglob
PROFILES=("$SIGN"/*.mobileprovision)
for dir in "$HOME/Library/MobileDevice/Provisioning Profiles" "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"; do
  mkdir -p "$dir"
  for f in ${PROFILES[@]+"${PROFILES[@]}"}; do cp "$f" "$dir/"; done
done
echo "프로필 ${#PROFILES[@]}개 놓음"
