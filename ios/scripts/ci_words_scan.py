#!/usr/bin/env python3
"""아카이브한 앱 묶음에 iOS 앱에 없는 기능(지갑 · 블록체인 · 신발 거래소)의 낱말이 남았는지 본다.

App Store 심사 지침 2.5.19 "숨겨진 · 잠든 · 설명 없는 기능" — 2026-12-09 · 12-11 두 번 반려("암호화폐 지갑 기능이 들어 있다").
애플은 올린 빌드의 실행 파일 · 글 · 설정을 훑는다. 화면에서 뺀 것만으로는 모자라고 묶음 안에 글자로 남은 것도 없어야 한다:
우리 코드의 글자, 옮겨 온 안드로이드 문자열, 그리고 **정적으로 묶인 SDK 의 코드**(예: Supabase Auth 의 "Sign in with Web3" —
실행 파일 안에 들어가 "앱의 코드"로 잡힌다).

보는 것: 묶음 안 모든 파일의 이름, 글 · 설정 파일(.strings · .stringsdict · .plist · .xcprivacy · .json)의 내용,
실행 파일(앱 · 위젯 확장 · 프레임워크)의 읽을 수 있는 글자. 그림 · 소리 · 글꼴은 이름만(압축된 바이트는 우연히 맞는다).
낱말은 식별자를 낱말로 쪼개어 맞춘다(`Web3Credentials` → web · 3 · credentials, `okx://wallet` → okx · wallet) — `keychain` · `token` 같은
평범한 말은 걸리지 않는다. 괜찮은 것은 ALLOW 에 까닭과 함께 적는다.

usage: ci_words_scan.py APP_DIR [--report]     (ios/ 에서나 어디서나 — 파이썬 표준 라이브러리만)
끝 값: 1 = 낱말이 남았다(--report 면 늘 0)
"""
from __future__ import annotations

import plistlib
import re
import sys
from pathlib import Path

# 낱말 하나(쪼갠 뒤 소문자로 같을 때)
WORDS = {
    "wallet", "wallets", "metamask", "okx", "rabby", "walletconnect", "blockchain", "onchain", "nft", "nfts",
    "bitcoin", "ethereum", "solana", "siwe", "siws", "testnet", "mainnet", "cryptocurrency", "cryptocurrencies",
    "web3", "marketplace", "withdraw", "withdrawal", "withdrawals", "giwa",
}
# 이어진 낱말(쪼갠 차례 그대로)
PAIRS = {("web", "3"), ("on", "chain"), ("block", "chain"), ("wallet", "connect"), ("crypto", "currency"), ("test", "net"), ("main", "net")}
# 한글 · 일본어 · 중국어는 글자 그대로
CJK = ["지갑", "블록체인", "거래소", "출금", "민팅", "가상자산", "암호화폐", "ウォレット", "ブロックチェーン", "暗号資産", "仮想通貨",
       "钱包", "区块链", "提现", "加密货币", "虚拟货币"]
# 걸려도 되는 것 — (걸린 낱말, 그 줄에 있어야 하는 글(정규식), 까닭)
ALLOW: list[tuple[str, str, str]] = [
]

TEXT_SUFFIXES = {".strings", ".stringsdict", ".plist", ".xcprivacy", ".json"}
# 내용을 보지 않는 파일(압축된 바이트 — 이름만 본다)
MEDIA_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp", ".heic", ".gif", ".pdf", ".ogg", ".mp3", ".m4a", ".caf", ".wav", ".aiff",
                  ".ttf", ".otf", ".ttc", ".car", ".nib", ".mom", ".omo", ".metallib", ".sig", ".lottie"}
# 우리 것이 아닌 서명 자료(인증서 · 해시 — 우연히 맞는 바이트)
SKIP_PARTS = {"_CodeSignature", "SC_Info"}
SKIP_NAMES = {"embedded.mobileprovision", "CodeResources"}
RUN = re.compile(rb"[\x20-\x7e]{5,}")
TOKEN = re.compile(r"[A-Za-z0-9]+")
PIECE = re.compile(r"[A-Z]+(?=[A-Z][a-z])|[A-Z]?[a-z]+|[A-Z]+|[0-9]+")
MACHO_MAGIC = {b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca"}


def pieces(text: str) -> list[str]:
    """식별자를 낱말로 — 밑줄 · 기호에서 끊고, 낙타 꼴 · 숫자에서 한 번 더."""
    out: list[str] = []
    for token in TOKEN.findall(text):
        out.extend(p.lower() for p in PIECE.findall(token))
    return out


def hits_in(text: str) -> list[str]:
    """그 글에서 걸린 낱말들."""
    found: list[str] = []
    # 통째로도 본다(소문자로 붙여 쓴 `web3` 는 쪼개면 web · 3)
    words = pieces(text)
    for i, word in enumerate(words):
        if word in WORDS:
            found.append(word)
        if i + 1 < len(words) and (word, words[i + 1]) in PAIRS:
            found.append(word + words[i + 1])
    found.extend(w for w in CJK if w in text)
    return sorted(set(found))


def allowed(word: str, line: str) -> bool:
    return any(w == word and re.search(rx, line) for w, rx, _ in ALLOW)


def flatten(value) -> list[str]:
    if isinstance(value, str):
        return [value]
    if isinstance(value, dict):
        return [s for k, v in value.items() for s in [str(k), *flatten(v)]]
    if isinstance(value, (list, tuple)):
        return [s for v in value for s in flatten(v)]
    return []


def texts_of(path: Path) -> list[str]:
    """그 파일에서 볼 글들 — 설정 파일은 풀어서, 실행 파일 · 그 밖은 읽을 수 있는 글자 줄로. 그림 · 소리는 보지 않는다."""
    suffix = path.suffix.lower()
    if suffix in MEDIA_SUFFIXES or path.name in SKIP_NAMES or SKIP_PARTS & set(path.parts):
        return []
    raw = path.read_bytes()
    if suffix in TEXT_SUFFIXES - {".json"}:
        try:
            return flatten(plistlib.loads(raw))
        except Exception:
            pass
    macho = raw[:4] in MACHO_MAGIC
    out: list[str] = []
    for m in RUN.finditer(raw):
        run = m.group().decode("ascii")
        # 띄어쓰기 없는 긴 줄은 그림을 글자로 적은 것(base64) — 실행 파일의 긴 이름(맹글링)은 본다
        if not macho and len(run) > 160 and " " not in run:
            continue
        out.append(run)
    # 한글 · 일본어 · 중국어(UTF-8 그대로 들어 있다)
    for word in CJK:
        needle = word.encode("utf-8")
        at = raw.find(needle)
        if at >= 0:
            out.append(raw[max(0, at - 30):at + len(needle) + 30].decode("utf-8", errors="ignore"))
    return out


def scan(app: Path) -> list[tuple[str, str, str]]:
    """(파일, 낱말, 걸린 줄) — 허락된 것은 뺀다."""
    found: list[tuple[str, str, str]] = []
    for path in sorted(p for p in app.rglob("*") if p.is_file()):
        rel = str(path.relative_to(app))
        for word in hits_in(rel):
            if not allowed(word, rel):
                found.append((rel, word, "(파일 이름)"))
        seen: set[tuple[str, str]] = set()
        for line in texts_of(path):
            for word in hits_in(line):
                shown = line if len(line) <= 140 else line[:140] + "…"
                if (word, shown) in seen or allowed(word, line):
                    continue
                seen.add((word, shown))
                found.append((rel, word, shown))
    return found


def self_test() -> None:
    assert hits_in("Web3Credentials") == ["web3"]
    assert hits_in("signInWithWeb3") == ["web3"]
    assert hits_in("grant_type=web3") == ["web3"]
    assert hits_in("okx://wallet/dapp/url?dappUrl=") == ["okx", "wallet"]
    assert hits_in("https://link.metamask.io/dapp/") == ["metamask"]
    assert hits_in("wallet_logo_okx.webp") == ["okx", "wallet"]
    assert hits_in("NFTName nft_fire_01") == ["nft"]
    assert hits_in("지갑 주소 연결") == ["지갑"]
    assert hits_in("on-chain record / onChain / on_chain") == ["onchain"]
    # 평범한 말은 걸리지 않는다
    for plain in ("keychain access group", "refresh_token accessToken", "CryptoKit SHA256", "chain_check_in", "mint_number",
                  "together", "jokx07bU0", "CommonCrypto", "blockquote", "CFNetwork", "infinite", "comment_text"):
        assert hits_in(plain) == [], (plain, hits_in(plain))


def main() -> int:
    self_test()
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    report = "--report" in sys.argv
    if len(args) != 1 or not Path(args[0]).is_dir():
        print(__doc__)
        return 2
    app = Path(args[0])
    found = scan(app)
    files = sum(1 for p in app.rglob("*") if p.is_file())
    if not found:
        print(f"낱말 검사 통과 — 파일 {files}개에 지갑 · 블록체인 · 거래소 낱말 없음")
        return 0
    by_file: dict[str, list[tuple[str, str]]] = {}
    for rel, word, line in found:
        by_file.setdefault(rel, []).append((word, line))
    for rel, rows in by_file.items():
        print(f"{rel}: {len(rows)}곳")
        for word, line in rows[:60]:
            print(f"    [{word}] {line}")
        if len(rows) > 60:
            print(f"    … {len(rows) - 60}곳 더")
    words = sorted({w for _, w, _ in found})
    print(f"{'::warning' if report else '::error'}::앱 묶음에 iOS 앱에 없는 기능의 낱말이 남았다({', '.join(words)}) — {len(by_file)}개 파일")
    return 0 if report else 1


if __name__ == "__main__":
    sys.exit(main())
