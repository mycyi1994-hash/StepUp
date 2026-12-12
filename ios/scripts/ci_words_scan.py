#!/usr/bin/env python3
"""아카이브한 앱 묶음에 iOS 앱에 없는 기능(블록체인 · 신발 거래소 · 지갑으로 로그인하는 SDK 코드)의 낱말이 남았는지 본다.

App Store 심사 지침 2.5.19 "숨겨진 · 잠든 · 설명 없는 기능" — 2026-12-09 · 12-11 두 번 반려("암호화폐 지갑 기능이 들어 있다").
애플은 올린 빌드의 실행 파일 · 글 · 설정을 훑는다. 화면에서 뺀 것만으로는 모자라고 묶음 안에 글자로 남은 것도 없어야 한다:
우리 코드의 글자, 옮겨 온 안드로이드 문자열, 그리고 **정적으로 묶인 SDK 의 코드**(예: Supabase Auth 의 "Sign in with Web3" —
실행 파일 안에 들어가 "앱의 코드"로 잡힌다).

**지갑 주소 연결은 iOS 앱에 있는 기능이다**(화면에 보이고 App Store 설명 · 심사 메모에 적는다) — `wallet` · `MetaMask` · `OKX` · 「지갑」은 막지 않는다.
막는 것은 앱에 없는 것: 지갑 로그인(web3 · SIWE …) · WalletConnect · 체인 · 발행(mint) · 코인 · NFT · 거래소(dex · trade · sell · market …) · 출금 · 입금.
지갑이라는 말이 그 화면 밖의 글에 들어오는 것은 글 도구(`ios/tools/import_strings.py` 의 `WALLET_KEYS`)가 막는다.
낱말 목록은 `ci_words_survey.py`(넓은 조사)가 실제 묶음에서 0번이라고 본 낱말들이다 — SDK 를 올린 뒤 평범한 뜻으로 걸리면 ALLOW 에 그 줄을 까닭과 함께 적는다
(낱말을 목록에서 빼지 않는다).

보는 것: 묶음 안 모든 파일의 이름, 글 · 설정 파일(.strings · .stringsdict · .plist · .xcprivacy · .json)의 내용,
실행 파일(앱 · 위젯 확장 · 프레임워크)의 읽을 수 있는 글자. 그림 · 소리 · 글꼴은 이름만(압축된 바이트는 우연히 맞는다).
실행 파일은 Mach-O 구역을 읽어 **기계어 구역과 서명은 빼고** 본다(기계어 바이트는 우연히 `okx` · `nft` 같은 세 글자를 만든다) —
글자 · 형 이름 · 기호 이름이 사는 구역(`__cstring` · `__swift5_*` · `__objc_*` · `__const` · `__LINKEDIT` …)은 모두 본다. 걸린 줄 앞에 구역 이름을 적는다.
낱말은 식별자를 낱말로 쪼개어 맞춘다(`Web3Credentials` → web · 3 · credentials, `WalletConnectKit` → wallet · connect · kit) — `keychain` · `token` 같은
평범한 말은 걸리지 않는다. 괜찮은 것은 ALLOW 에 까닭과 함께 적는다.

`--expect 글자` 는 그 글자가 묶음의 실행 파일에서 **보여야 한다**는 뜻이다(여러 번 쓸 수 있다) — 검사가 실행 파일을 제대로 읽는지의 증거다.
우리 코드의 긴 글자(`stepupcrew.com/privacy.html`) · 우리 형 이름 · SDK 의 형 이름(`AuthClient`)이 보이는데 막는 낱말은 없다면, 못 읽어서가 아니라 없어서다.
하나라도 안 보이면 멈춘다(구역을 덜 읽고 "통과"라고 말하지 않게). 읽은 구역 이름도 적는다.

`--sources 폴더` 는 그 폴더의 스위프트 소스에 적힌 글자("…")도 본다(여러 번 쓸 수 있다). 스위프트는 **15바이트 이하의 글자를 기계어 안의 숫자로**
넣어서(작은 글자 최적화) 실행 파일에서는 이어진 글자로 보이지 않는다 — 서버 함수 이름 같은 짧은 글자가 그렇다. 묶음만 보면 짧은 글자를 놓치므로 소스도 함께 본다.
(묶인 SDK 의 소스는 `ci_supabase.sh` 가 따로 본다.)

usage: ci_words_scan.py APP_DIR [--report] [--expect 글자 ...] [--sources 폴더 ...]     (파이썬 표준 라이브러리만)
끝 값: 1 = 낱말이 남았다 · 보여야 할 글자가 안 보인다(--report 면 늘 0), 2 = 쓰는 법
"""
from __future__ import annotations

import plistlib
import re
import struct
import sys
from pathlib import Path

# 낱말 하나(쪼갠 뒤 소문자로 같을 때)
WORDS = {
    # 지갑 로그인 · 체인 · 토큰
    "rabby", "walletconnect", "blockchain", "onchain", "offchain", "sidechain", "nft", "nfts",
    "bitcoin", "ethereum", "solana", "siwe", "siws", "testnet", "mainnet", "cryptocurrency", "cryptocurrencies",
    "web3", "giwa", "chain", "chains", "mint", "mints", "minted", "minting", "minter", "coin", "coins", "stablecoin",
    "stake", "staking", "staked", "airdrop", "airdrops", "defi", "dapps", "ether", "gwei", "usdt", "usdc", "matic", "klay", "kaia",
    "mnemonic", "keystore", "secp", "keccak", "solidity", "txhash", "faucet", "jsonrpc", "infura", "alchemy", "thirdweb", "privy",
    "opensea", "uniswap", "binance", "coinbase", "upbit", "bithumb", "okex", "trezor", "reown", "arbitrum", "aptos", "kaikas", "klip",
    # 거래소 · 돈으로 바꾸기
    "marketplace", "withdraw", "withdrawal", "withdrawals", "dex", "vault", "vaults", "escrow", "ledger", "ledgers",
    "trade", "trades", "trading", "trader", "sell", "seller", "sold", "market", "markets", "listing", "listings",
    "auction", "orderbook", "payout", "cashout", "deposit", "deposits", "fiat", "paywall",
    # 숨은 문
    "backdoor", "killswitch",
}
# 이어진 낱말(쪼갠 차례 그대로)
PAIRS = {("web", "3"), ("on", "chain"), ("off", "chain"), ("block", "chain"), ("wallet", "connect"), ("crypto", "currency"),
         ("test", "net"), ("main", "net"), ("erc", "20"), ("erc", "721"), ("erc", "1155"), ("seed", "phrase")}
# 한글 · 일본어 · 중국어는 글자 그대로
CJK = ["블록체인", "거래", "출금", "입금", "민팅", "발행", "가상자산", "암호화폐", "체인", "코인", "토큰", "환전", "현금", "시세", "매물",
       "입찰", "판매", "결제", "테스트", "데모", "디버그", "관리자",
       "ブロックチェーン", "暗号資産", "仮想通貨", "チェーン", "トークン", "コイン",
       "区块链", "提现", "加密货币", "虚拟货币", "代币", "上链"]
# 걸려도 되는 것 — (걸린 낱말, 그 줄에 있어야 하는 글(정규식), 까닭). 서버가 정한 이름은 앱이 바꿀 수 없다 — 글자 통째로 같을 때만 허락한다.
# 앱 묶음의 줄은 앞에 `{구역} ` 이 붙고 소스의 글자는 그대로다.
ALLOW: list[tuple[str, str, str]] = [
    ("chain", r"(?:^|\} )chain_check_in$", "서버 함수 이름 — 하루 한 번 앱을 열었다고 알린다(심사 메모에 적는다). 화면도 지갑도 없다"),
    ("chain", r"(?:^|\} )chain_state$", "서버가 주는 신발 줄의 칸 이름 — 앱은 그 신발이 앱 안에 있는지(APP)만 본다"),
    ("chain", r"chainOnQueue:chainedFulfill:chainedReject:", "구글 SDK 의 약속 라이브러리(FBLPromises) 메서드 이름 — 이어 부르기"),
    ("mint", r"(?:^|\} )mint_number$", "서버가 주는 신발 줄의 칸 이름 — 화면의 일련번호(No. 0042)"),
    ("mint", r"(?:^|\} )MINT$", "서버가 주는 신발 출처 값 — 포인트가 없는 예전 신발을 가린다"),
    ("ledger", r"(?:^|\} )sup_ledger$", "서버 표 이름 — SUP 내역(모은 것 · 쓴 것)을 읽는다"),
    ("sell", r"(?:^|\} )SELL_UNLOCKED$", "서버가 주는 강화 재료 경고 값 — 화면 글은 「많이 달린 신발이에요」"),
]

TEXT_SUFFIXES = {".strings", ".stringsdict", ".plist", ".xcprivacy", ".json"}
# 내용을 보지 않는 파일(압축된 바이트 — 이름만 본다)
MEDIA_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp", ".heic", ".gif", ".pdf", ".ogg", ".mp3", ".m4a", ".caf", ".wav", ".aiff",
                  ".ttf", ".otf", ".ttc", ".car", ".nib", ".mom", ".omo", ".metallib", ".sig", ".lottie"}
# 우리 것이 아닌 서명 자료(인증서 · 해시 — 우연히 맞는 바이트)
SKIP_PARTS = {"_CodeSignature", "SC_Info"}
SKIP_NAMES = {"embedded.mobileprovision", "CodeResources"}
RUN = re.compile(rb"[\x20-\x7e]{5,}")
EMBEDDED = re.compile(rb'"data:[^"]{0,64};base64,[^"]*"')
TOKEN = re.compile(r"[A-Za-z0-9]+")
LABEL = re.compile(r"^\{[^}]*\} ")
PIECE = re.compile(r"[A-Z]+(?=[A-Z][a-z])|[A-Z]?[a-z]+|[A-Z]+|[0-9]+")
MACHO_MAGIC = {b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf", b"\xbe\xba\xfe\xca"}
# 글자가 아닌 구역(기계어 · 되감기 표) — 이름으로, 그리고 구역 깃발(순수 기계어 · 기계어 섞임)로 뺀다
CODE_SECTIONS = {"__text", "__stubs", "__stub_helper", "__auth_stubs", "__objc_stubs", "__unwind_info", "__eh_frame", "__gcc_except_tab"}
LC_SEGMENT_64, LC_CODE_SIGNATURE = 0x19, 0x1D


def macho_slices(raw: bytes) -> list[bytes]:
    """여러 CPU 를 묶은 파일이면 조각마다, 아니면 통째로."""
    magic = raw[:4]
    if magic not in (b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf"):
        return [raw]
    wide = magic == b"\xca\xfe\xba\xbf"
    (count,) = struct.unpack(">I", raw[4:8])
    out, at = [], 8
    for _ in range(count):
        if wide:
            _, _, offset, size, _, _ = struct.unpack(">iiQQII", raw[at:at + 32])
            at += 32
        else:
            _, _, offset, size, _ = struct.unpack(">iiIII", raw[at:at + 20])
            at += 20
        out.append(raw[offset:offset + size])
    return out


def macho_regions(one: bytes) -> list[tuple[str, bytes]]:
    """64비트 Mach-O 한 조각에서 볼 곳 — (구역 이름, 바이트). 기계어 · 0 으로 채우는 구역 · 서명은 뺀다. 모양이 다르면 ValueError."""
    if one[:4] != b"\xcf\xfa\xed\xfe":
        raise ValueError("64비트 Mach-O 가 아니다")
    (commands,) = struct.unpack("<I", one[16:20])
    regions: list[tuple[str, bytes]] = []
    linkedit: tuple[int, int] | None = None
    signature: int | None = None
    at = 32
    for _ in range(commands):
        cmd, size = struct.unpack("<II", one[at:at + 8])
        if size < 8:
            raise ValueError("명령 크기가 이상하다")
        if cmd == LC_SEGMENT_64:
            segment = one[at + 8:at + 24].rstrip(b"\0").decode("ascii", "replace")
            fileoff, filesize = struct.unpack("<QQ", one[at + 40:at + 56])
            (sections,) = struct.unpack("<I", one[at + 64:at + 68])
            if segment == "__LINKEDIT":
                linkedit = (fileoff, fileoff + filesize)
            p = at + 72
            for _ in range(sections):
                name = one[p:p + 16].rstrip(b"\0").decode("ascii", "replace")
                (length,) = struct.unpack("<Q", one[p + 40:p + 48])
                (offset,) = struct.unpack("<I", one[p + 48:p + 52])
                (flags,) = struct.unpack("<I", one[p + 64:p + 68])
                p += 80
                zero_fill = flags & 0xFF in (0x1, 0xC, 0x12)
                code = name in CODE_SECTIONS or flags & 0x80000400
                if offset and length and not zero_fill and not code:
                    regions.append((f"{segment},{name}", one[offset:offset + length]))
        elif cmd == LC_CODE_SIGNATURE:
            (signature,) = struct.unpack("<I", one[at + 8:at + 12])
        at += size
    if linkedit:
        start, end = linkedit
        if signature and start <= signature <= end:
            end = signature
        regions.append(("__LINKEDIT", one[start:end]))
    if not regions:
        raise ValueError("볼 구역이 없다")
    return regions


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


def texts_of(path: Path) -> tuple[list[str], bool]:
    """(그 파일에서 볼 글들, 구역을 읽은 실행 파일인가) — 설정 파일은 풀어서, 실행 파일 · 그 밖은 읽을 수 있는 글자 줄로. 그림 · 소리는 보지 않는다."""
    suffix = path.suffix.lower()
    if suffix in MEDIA_SUFFIXES or path.name in SKIP_NAMES or SKIP_PARTS & set(path.parts):
        return [], False
    raw = path.read_bytes()
    if suffix == ".json":
        # 로티에 박아 넣은 그림(data:…;base64,…)은 글자가 아니다 — 압축된 바이트가 우연히 짧은 낱말을 만든다
        raw = EMBEDDED.sub(b'""', raw)
    if suffix in TEXT_SUFFIXES - {".json"}:
        try:
            return flatten(plistlib.loads(raw)), False
        except Exception:
            pass
    macho = raw[:4] in MACHO_MAGIC
    out: list[str] = []
    regions: list[tuple[str, bytes]] = [("", raw)]
    if macho:
        try:
            regions = [r for one in macho_slices(raw) for r in macho_regions(one)]
        except (ValueError, struct.error, IndexError):
            regions = [("통째로", raw)]  # 모양을 못 읽으면 통째로 본다(덜 보는 쪽으로 틀리지 않는다)
    for label, data in regions:
        for m in RUN.finditer(data):
            run = m.group().decode("ascii")
            # 띄어쓰기 없는 긴 줄은 그림을 글자로 적은 것(base64) — 실행 파일의 긴 이름(맹글링)은 본다
            if not macho and len(run) > 160 and " " not in run:
                continue
            out.append(f"{{{label}}} {run}" if label else run)
    # 한글 · 일본어 · 중국어(UTF-8 그대로 들어 있다)
    for word in CJK:
        needle = word.encode("utf-8")
        at = raw.find(needle)
        if at >= 0:
            out.append(raw[max(0, at - 30):at + len(needle) + 30].decode("utf-8", errors="ignore"))
    return out, macho


def scan(app: Path, expect: list[str] | None = None) -> tuple[list[tuple[str, str, str]], dict[str, str], list[str]]:
    """((파일, 낱말, 걸린 줄) — 허락된 것은 뺀다, 보여야 할 글자 → 그것이 보인 곳, 읽은 실행 파일 요약)."""
    found: list[tuple[str, str, str]] = []
    shown_in: dict[str, str] = {}
    binaries: list[str] = []
    for path in sorted(p for p in app.rglob("*") if p.is_file()):
        rel = str(path.relative_to(app))
        for word in hits_in(rel):
            if not allowed(word, rel):
                found.append((rel, word, "(파일 이름)"))
        seen: set[tuple[str, str]] = set()
        lines, macho = texts_of(path)
        if macho:
            # 실행 파일 — 글자가 나온 구역 이름과 글자 줄 수를 적고, 보여야 할 글자를 찾는다
            labels = sorted({LABEL.match(line).group().strip()[1:-1] for line in lines if LABEL.match(line)})
            binaries.append(f"{rel}: 글자 줄 {len(lines):,}개 · 구역 {len(labels)}개({' '.join(labels)})")
            for want in expect or []:
                if want not in shown_in:
                    hit = next((line for line in lines if want in line), None)
                    if hit:
                        shown_in[want] = f"{rel} {LABEL.match(hit).group().strip() if LABEL.match(hit) else ''}"
        for line in lines:
            for word in hits_in(LABEL.sub("", line)):
                shown = line if len(line) <= 140 else line[:140] + "…"
                if (word, shown) in seen or allowed(word, line):
                    continue
                seen.add((word, shown))
                found.append((rel, word, shown))
    return found, shown_in, binaries


SWIFT_LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"')


def scan_sources(folders: list[Path]) -> tuple[list[tuple[str, str, str]], int]:
    """(스위프트 소스의 글자("…")에서 걸린 (파일:줄, 낱말, 글자), 본 글자 수). 줄 주석 안의 따옴표는 보지 않는다."""
    found: list[tuple[str, str, str]] = []
    count = 0
    for folder in folders:
        for path in sorted(folder.rglob("*.swift")):
            block = False  # 여러 줄 글자(""" … """) 안인가
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                if line.count('"""') % 2:
                    block = not block
                    continue
                if block:
                    count += 1
                    found.extend((f"{path}:{number}", word, line.strip()[:140]) for word in hits_in(line) if not allowed(word, line))
                    continue
                for m in SWIFT_LITERAL.finditer(line):
                    # 문자열 밖에 // 가 먼저 나왔으면 주석이다(URL 의 // 는 문자열 안이라 지워진 뒤 본다)
                    if "//" in SWIFT_LITERAL.sub('""', line[:m.start()]):
                        break
                    count += 1
                    for word in hits_in(m.group(1)):
                        if not allowed(word, m.group(1)):
                            found.append((f"{path}:{number}", word, m.group(1)[:140]))
    return found, count


def self_test() -> None:
    assert hits_in("Web3Credentials") == ["web3"]
    assert hits_in("signInWithWeb3") == ["web3"]
    assert hits_in("grant_type=web3") == ["web3"]
    assert hits_in("NFTName nft_fire_01") == ["nft"]
    assert hits_in("on-chain record / onChain / on_chain") == ["chain", "onchain"]
    assert hits_in("$s4Auth15Web3CredentialsV5chainAA0C5ChainVvg") == ["chain", "web3"]
    assert hits_in("WalletConnectKit wallet_connect WALLETCONNECT") == ["walletconnect"]
    assert hits_in("Sign in with Ethereum / Solana (SIWE)") == ["ethereum", "siwe", "solana"]
    assert hits_in("신발 거래소 · 출금 · 블록체인") == ["거래", "블록체인", "체인", "출금"]
    # 지갑 주소 연결(앱에 있는 기능)의 글은 걸리지 않는다
    for ours in ("okx://wallet/dapp/url?dappUrl=", "https://link.metamask.io/dapp/", "wallet_logo_okx.webp", "지갑 주소 연결", "OKX Wallet",
                 "WalletAddressSheet", "wallet-address-check", "Connect a wallet", "ウォレットアドレス", "钱包地址"):
        assert hits_in(ours) == [], (ours, hits_in(ours))
    # 평범한 말은 걸리지 않는다
    for plain in ("keychain access group", "refresh_token accessToken", "CryptoKit SHA256", "serial_number",
                  "together", "jokx07bU0", "CommonCrypto", "blockquote", "CFNetwork", "infinite", "comment_text",
                  "marketing", "selling", "index", "codex", "listed", "mistake", "coincide", "chained", "ethernet"):
        assert hits_in(plain) == [], (plain, hits_in(plain))
    # 예전에 들어 있던 이름들은 걸린다
    assert hits_in("SneakerDexView dex_filter_owned") == ["dex"]
    assert hits_in("vault_filter_all SPEND_MINT ESCROW_LOCK TRADE_BUY") == ["escrow", "mint", "trade", "vault"]
    assert hits_in("LedgerEntry SupCoin mintNumber") == ["coin", "ledger", "mint"]
    assert hits_in("ERC-20 / erc721 / seed phrase / killswitch") == ["erc20", "erc721", "killswitch", "seedphrase"]
    assert hits_in("부스트 구매 · 테스트용 걸음 · 코인 · 판매") == ["코인", "테스트", "판매"]
    # 서버가 정한 이름은 글자 통째로 같을 때만 허락한다
    for word, ok in (("chain", "chain_check_in"), ("chain", "{__TEXT,__cstring} chain_state"), ("mint", "mint_number"), ("mint", "MINT"),
                     ("ledger", "sup_ledger"), ("sell", "SELL_UNLOCKED"), ("chain", "{__TEXT,__objc_methname} chainOnQueue:chainedFulfill:chainedReject:")):
        assert word in hits_in(LABEL.sub("", ok)) and allowed(word, ok), (word, ok)
    for word, no in (("chain", "chain_check_in_v2"), ("chain", "my_chain_state"), ("mint", "mint_number_of"), ("mint", "SPEND_MINT"),
                     ("ledger", "sup_ledger_rows"), ("sell", "SELL_UNLOCKED_AT"), ("chain", "chainId")):
        assert word in hits_in(no) and not allowed(word, no), (word, no)


def main() -> int:
    self_test()
    argv = sys.argv[1:]
    expect: list[str] = []
    sources: list[Path] = []
    args: list[str] = []
    i = 0
    while i < len(argv):
        if argv[i] == "--expect" and i + 1 < len(argv):
            expect.append(argv[i + 1])
            i += 2
            continue
        if argv[i] == "--sources" and i + 1 < len(argv):
            sources.append(Path(argv[i + 1]))
            i += 2
            continue
        if not argv[i].startswith("--"):
            args.append(argv[i])
        i += 1
    report = "--report" in argv
    if len(args) != 1 or not Path(args[0]).is_dir() or any(not d.is_dir() for d in sources):
        print(__doc__)
        return 2
    app = Path(args[0])
    found, shown_in, binaries = scan(app, expect)
    if sources:
        in_sources, literals = scan_sources(sources)
        found.extend(in_sources)
        print(f"소스의 글자 {literals:,}개({' · '.join(str(d) for d in sources)}): 걸린 것 {len(in_sources)}개")
    files = sum(1 for p in app.rglob("*") if p.is_file())
    for line in binaries:
        print(f"실행 파일 {line}")
    for want in expect:
        print(f"보여야 할 글자 {want}: {shown_in.get(want, '안 보인다')}")
    missing = [w for w in expect if w not in shown_in]
    if missing:
        print(f"::error::검사가 실행 파일을 제대로 읽지 못했다 — 보여야 할 글자가 안 보인다({', '.join(missing)}). 통과로 치지 않는다")
        return 0 if report else 1
    if not found:
        print(f"낱말 검사 통과 — 파일 {files}개에 블록체인 · 거래소 · 지갑 로그인 낱말 없음(허락한 서버 이름 {len(ALLOW)}개는 ALLOW 에 까닭과 함께)")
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
