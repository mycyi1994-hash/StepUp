#!/usr/bin/env bash
# Supabase Swift SDK 를 받아 "Sign in with Web3"(이더리움 · 솔라나 지갑으로 로그인) API 를 지운 사본을 Vendor/supabase-swift 에 만든다.
#
# 까닭: SDK 는 앱 실행 파일 안에 정적으로 묶인다. 2.54.0 부터 들어온 그 API 는 우리가 부르지 않아도
# 형 이름(Web3Credentials · Web3Chain) · 글자("ethereum" · "solana" · "web3")가 실행 파일에 남는다 —
# App Store 심사 2.5.19("숨겨진 기능 — 암호화폐 지갑", 2026-12-09 · 12-11 두 번 반려)가 훑는 바로 그 자리다.
# 판을 2.53.0 으로 내리면 그 뒤의 실시간 · 로그인 고침을 잃으므로, 같은 판(2.55.8)에서 그 API 만 지운다
# (patches/supabase-swift-2.55.8-no-web3.patch — 지우기만 90줄, 다른 코드는 그대로).
#
# project.yml 의 Supabase 는 이 폴더를 본다(path) — xcodegen generate 전에 이 스크립트를 돌린다.
# 판을 올릴 때: TAG · SHA 를 바꾸고 패치를 새 판에서 다시 만든다. 아래 낱말 확인이 덜 지운 것을 잡는다.
#
# usage: bash scripts/ci_supabase.sh      (ios/ 에서나 어디서나)
set -euo pipefail
cd "$(dirname "$0")/.."

TAG="v2.55.8"
SHA="b6940fd0ca8ea5606e05ea47742638c60e0447b8"
PATCH="$PWD/patches/supabase-swift-2.55.8-no-web3.patch"
DEST="Vendor/supabase-swift"

rm -rf "$DEST"
mkdir -p "$(dirname "$DEST")"
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$TAG" https://github.com/supabase/supabase-swift.git "$DEST"

GOT="$(git -C "$DEST" rev-parse HEAD)"
if [ "$GOT" != "$SHA" ]; then
  echo "::error::supabase-swift $TAG 의 커밋이 기대와 다르다($GOT) — 태그가 옮겨졌다. 내용을 확인한 뒤 SHA 를 고친다"
  exit 1
fi

git -C "$DEST" apply --whitespace=nowarn "$PATCH"

# 앱에 묶이는 소스에 그 낱말이 남았으면 멈춘다(패치가 덜 지웠다)
if grep -rIl -i -E "web3|ethereum|solana|wallet|siwe|siws" "$DEST/Sources"; then
  echo "::error::Supabase 소스에 지갑 로그인 낱말이 남았다 — 패치를 다시 만든다"
  exit 1
fi

# 묶음에 필요한 것만 남긴다(Package.swift · Sources · LICENSE, 그리고 Package.swift 가 가리키는 Tests) — 견본 앱 · 문서 · 저장소 기록 · 도구 설정은 지운다
find "$DEST" -mindepth 1 -maxdepth 1 ! -name Package.swift ! -name Sources ! -name Tests ! -name LICENSE -exec rm -rf {} +
echo "Supabase $TAG — Sign in with Web3 API 를 지운 사본: ios/$DEST"
