#!/usr/bin/env python3
"""앱 묶음에 든 글자를 **넓은** 낱말 목록으로 훑어 무엇이 들어 있는지 적는다(막지 않는다 — 늘 0 으로 끝난다).

`ci_words_scan.py` 는 "있으면 안 되는 낱말"만 막는다. 이 조사는 그 목록에 무엇을 더 넣어야 하는지 알려고 본다:
블록체인 · 거래 · 결제 · 숨은 로그인 · 시험 도구처럼 심사(2.5.19 "숨겨진 · 잠든 · 설명 없는 기능")에서 물을 수 있는 낱말을
실행 파일(우리 코드 + 정적으로 묶인 SDK) · 글 · 설정 · 파일 이름 · 스위프트 소스의 글자에서 찾아,
낱말마다 **앞뒤 낱말 묶음**(예: `access token type`)과 그 수 · 보기 한 줄을 적는다. 같은 묶음은 한 번만 적는다.

usage: ci_words_survey.py APP_DIR [--sources 폴더 ...] [--only 무리,무리]     (파이썬 표준 라이브러리만)
"""
from __future__ import annotations

import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ci_words_scan import LABEL, SWIFT_LITERAL, pieces, texts_of  # noqa: E402

GROUPS: dict[str, set[str]] = {
    # 블록체인 · 지갑
    "chain": {
        "chain", "chains", "onchain", "offchain", "sidechain", "blockchain", "mint", "mints", "minted", "minting", "minter",
        "coin", "coins", "stablecoin", "wallet", "wallets", "ledger", "swap", "swaps", "stake", "staking", "staked", "airdrop",
        "airdrops", "defi", "dapp", "dapps", "dex", "erc", "eip", "evm", "eth", "ether", "ethereum", "wei", "gwei", "btc", "bitcoin",
        "solana", "usdt", "usdc", "bnb", "matic", "klay", "kaia", "signer", "signers", "mnemonic", "passphrase", "keystore",
        "secp", "ecdsa", "keccak", "solidity", "gas", "txhash", "txn", "explorer", "faucet", "bridge", "vault", "vaults", "burn",
        "burned", "escrow", "attest", "attestation", "attestations", "eas", "validator", "jsonrpc", "infura", "alchemy", "thirdweb",
        "privy", "dao", "nft", "nfts", "opensea", "uniswap", "binance", "coinbase", "upbit", "bithumb", "metamask", "okx", "okex",
        "rabby", "phantom", "trezor", "walletconnect", "reown", "polygon", "arbitrum", "tron", "aptos", "cosmos", "giwa", "kaikas",
        "klip", "web3", "siwe", "siws", "testnet", "mainnet", "crypto", "cryptocurrency", "token", "tokens", "contract", "contracts",
        "nonce", "seed", "block", "blocks", "tx", "address", "addresses", "signature", "signatures",
    },
    # 거래 · 돈
    "trade": {
        "trade", "trades", "trading", "trader", "sell", "selling", "seller", "sold", "buy", "buyer", "buying", "market", "markets",
        "marketplace", "exchange", "listing", "listings", "listed", "bid", "bids", "auction", "orderbook", "price", "prices", "fee",
        "fees", "payout", "cashout", "withdraw", "withdrawal", "withdrawals", "deposit", "deposits", "transfer", "transfers",
        "payment", "payments", "pay", "purchase", "purchases", "iap", "storekit", "subscription", "subscriptions", "paywall",
        "stripe", "paypal", "billing", "refund", "currency", "fiat", "usd", "krw", "redeem", "import", "export",
    },
    # 숨은 로그인 · 시험 도구 · 스위치 · 사행성
    "hidden": {
        "password", "passwd", "otp", "anonymous", "anonymously", "admin", "debug", "developer", "staging", "sandbox", "qa",
        "backdoor", "bypass", "cheat", "mock", "demo", "tester", "flag", "flags", "toggle", "experiment", "killswitch", "hidden",
        "unlock", "unlocked", "promo", "coupon", "referral", "gamble", "gambling", "bet", "betting", "casino", "lottery", "raffle",
        "jackpot", "roulette", "gacha", "lootbox", "lite", "edition", "pup", "coach", "coaching",
    },
}
CJK = ["지갑", "체인", "민팅", "발행", "출금", "입금", "거래", "판매", "구매", "결제", "코인", "토큰", "환전", "현금", "시세", "매물", "입찰",
       "테스트", "데모", "디버그", "관리자", "ウォレット", "チェーン", "トークン", "钱包", "代币", "上链"]
EXAMPLE = 110


def survey(app: Path, sources: list[Path], only: set[str]) -> None:
    lookup = {w: g for g, ws in GROUPS.items() if not only or g in only for w in ws}
    counts: dict[str, Counter] = {}
    example: dict[tuple[str, tuple[str, str, str]], str] = {}
    cjk: dict[str, Counter] = {w: Counter() for w in CJK}

    def feed(where: str, text: str) -> None:
        words = pieces(text)
        for i, word in enumerate(words):
            if word not in lookup:
                continue
            around = (words[i - 1] if i else "", word, words[i + 1] if i + 1 < len(words) else "")
            counts.setdefault(word, Counter())[around] += 1
            example.setdefault((word, around), f"{where} | {text[:EXAMPLE]}")
        for w in CJK:
            if w in text:
                cjk[w][f"{where} | {text[:EXAMPLE]}"] += 1

    for path in sorted(p for p in app.rglob("*") if p.is_file()):
        rel = str(path.relative_to(app))
        feed("(파일 이름)", rel)
        lines, _ = texts_of(path)
        for line in lines:
            label = LABEL.match(line)
            where = f"{rel} {label.group().strip()}" if label else rel
            feed(where, LABEL.sub("", line))
    for folder in sources:
        for path in sorted(folder.rglob("*.swift")):
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                code = line.split("//")[0] if "://" not in line else line
                for m in SWIFT_LITERAL.finditer(code):
                    feed(f"(소스 글자) {path}:{number}", m.group(1))

    for group in GROUPS:
        if only and group not in only:
            continue
        rows = sorted((w for w in counts if lookup[w] == group), key=lambda w: (-sum(counts[w].values()), w))
        print(f"\n##### 무리 {group} — 낱말 {len(rows)}개")
        for word in rows:
            around = counts[word]
            print(f"\n=== {word}: {sum(around.values())}번 · 묶음 {len(around)}개")
            for key, n in sorted(around.items(), key=lambda kv: (-kv[1], kv[0]))[:120]:
                print(f"  {n:5d}  {' '.join(k for k in key if k):40s}  {example[(word, key)]}")
            if len(around) > 120:
                print(f"  … 묶음 {len(around) - 120}개 더")
    print("\n##### 한글 · 일본어 · 중국어")
    for w in CJK:
        if cjk[w]:
            print(f"\n=== {w}: {sum(cjk[w].values())}번 · 줄 {len(cjk[w])}개")
            for line, n in sorted(cjk[w].items())[:60]:
                print(f"  {n:5d}  {line}")


def main() -> int:
    argv = sys.argv[1:]
    sources: list[Path] = []
    only: set[str] = set()
    args: list[str] = []
    i = 0
    while i < len(argv):
        if argv[i] == "--sources" and i + 1 < len(argv):
            sources.append(Path(argv[i + 1]))
            i += 2
            continue
        if argv[i] == "--only" and i + 1 < len(argv):
            only = set(argv[i + 1].split(","))
            i += 2
            continue
        args.append(argv[i])
        i += 1
    if len(args) != 1 or not Path(args[0]).is_dir() or any(not d.is_dir() for d in sources):
        print(__doc__)
        return 0
    survey(Path(args[0]), sources, only)
    return 0


if __name__ == "__main__":
    sys.exit(main())
