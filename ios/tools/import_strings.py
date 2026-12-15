#!/usr/bin/env python3
"""안드로이드 문자열(app/src/main/res/values*/*.xml)을 iOS Localizable.strings · Localizable.stringsdict 로 옮긴다.

- 키는 안드로이드 이름 그대로 — iOS 화면이 같은 글을 `String(localized: "tab_run")` 처럼 다시 쓴다.
- 언어: values → en(개발 언어 · 안드로이드 기본과 같다), values-ko → ko, values-ja → ja, values-zh → zh-Hans.
- 안드로이드처럼 한 언어에 없는 키는 기본(en) 글로 채운다(iOS 는 키마다 개발 언어로 떨어지지 않으므로 파일에 함께 적는다).
- 서식: %1$d → %1$lld, %d → %lld, %1$s · %s → %1$@ · %@, %1$,d → %1$lld(묶음 쉼표는 iOS 서식에 없다 — 화면이 숫자를 직접 꾸민다).
  서식이 있는 글에서 서식이 아닌 % 는 %% 로 바꾼다. 서식이 없는 글은 그대로(안드로이드도 인자 없이 읽으면 그대로 보인다).
- plurals 는 Localizable.stringsdict 로(첫 정수 인자가 수량). string-array 는 칸마다 `이름.번호`(0 부터) 키로 — 화면은 없는 키가 나올 때까지 읽는다
  (`LArray`).

- iOS 에서만 다르게 쓰는 글은 `ios/tools/strings_ios.json`(언어 → 키 → 글, 안드로이드 서식 그대로)이 덮어쓴다 — 지금은 "베타"라는 말을 빼는 데 쓴다
  (App Store 심사 지침 2.2 — 베타라고 적힌 앱은 받지 않는다). iOS 화면이 쓰는 글에 그 말이 다시 들어오면 이 도구가 멈춘다.
- **iOS 코드가 부르는 글만 넣는다**(App Store 심사 지침 2.5.19 "숨겨진 · 잠든 · 설명 없는 기능" — 2026-12-09 · 12-11 두 번 반려:
  앱 파일 안의 지갑 · 체인 글). 안드로이드에만 있는 화면(지갑 · 거래소 · 체인 기록 · 스댕이 키우기 · 라이트 판 …)의 글은 iOS 묶음에 들어가지 않는다.
  "부른다"는 글자 그대로 적힌 키와 코드가 만들어 부르는 꼴(끼워 넣기 `"shoe_" + 번호` · 서식 `"oldshoe_%@_%02d"` ·
  이어 붙이기 `"iv3_filter_" + x`)을 함께 본다(`swift_templates`). 새 꼴로 키를 만들면 여기서 잡히는지 본다 — `L("…")` 로 글자 그대로 부른 키가
  만든 파일에 없으면 이 도구가 멈춘다.
  **꼴은 넓게 읽힌다** — `"shoe_" + 번호` 는 shoe_ 로 시작하는 모든 글을 쓰는 것으로 보여 iOS 에 없는 화면의 글이 딸려 온다(2026-12-12 에 27개).
  꼴이 실제로 만드는 키를 `TEMPLATE_KEYS` 에 적는다(그림 이름처럼 글 키가 아닌 꼴은 아무것도 맞지 않게). 꼴을 더한 뒤에는 늘어난 키를 본다.
- iOS 에 없는 판 · 화면의 이름으로 시작하는 키(`ABSENT_NAMES` — lite_ · market_ …)를 iOS 화면이 부르면 멈춘다 — 키 이름도 실행 파일에 글자로 남는다. `IOS_RENAME` 으로 옮긴다.
- iOS 앱에는 블록체인 · 신발 거래 기능이 없다. iOS 화면이 부르는 글에 그런 말(`CRYPTO_WORDS` · `MARKET_WORDS`, 네 언어 모두)이 있거나
  키 이름에 그런 낱말(`CRYPTO_NAMES`)이 있으면 이 도구가 멈춘다 — 글은 strings_ios.json 으로 바꾸고 이름은 `IOS_RENAME` 으로 옮긴다.
- **지갑 주소 연결은 iOS 에 있는 기능이다**(내 정보 › SUP 내역 › 지갑 주소 · 설정 › 연결된 계정 — 화면에 보이고 App Store 설명 ·
  심사 메모에 적는다, 연결 보상은 없다). 지갑이라는 말(`WALLET_WORDS`)은 그 화면의 키(`WALLET_KEYS`)에서만 쓴다 — 다른 화면의 글에 들어오면 이 도구가 멈춘다.
- `IOS_RENAME`: 옛 신발 이름 키 `nft_<속성>_<번호>` → `oldshoe_<속성>_<번호>`, SUP 내역 화면의 `…wallet…` 키 → `…sup…`,
  지갑 주소 줄의 `…web3…` 키 → `…address…` · `set_wallet_connect` → `set_wallet_link`(iOS 에 없는 기능 · 다른 SDK 의 이름을 키 이름에 남기지 않는다).

다시 돌리기: python3 ios/tools/import_strings.py (저장소 어디서든). --check 는 파일이 지금 안드로이드 문자열과 같은지만 본다.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RES = ROOT / "app/src/main/res"
OUT = ROOT / "ios/StepUp/Resources"
LANGS = [("values", "en"), ("values-ko", "ko"), ("values-ja", "ja"), ("values-zh", "zh-Hans")]
IOS_ONLY = ROOT / "ios/tools/strings_ios.json"
SWIFT = [ROOT / "ios/StepUp", ROOT / "ios/StepUpLiveActivity"]
# App Store 심사 지침 2.2 — 앱이 스스로 베타 · 시험판이라고 적으면 받지 않는다
BETA_WORDS = re.compile(r"\bbeta\b|베타|ベータ|测试版|内测|公测|封闭测试|公开测试|测试邀请", re.IGNORECASE)
# App Store 심사 지침 2.5.19 — iOS 에 없는 블록체인 기능(발행 · 출금 · 체인)을 말하는 글(네 언어 모두 본다)
CRYPTO_WORDS = re.compile(
    r"web3|rabby|walletconnect|blockchain|on-?chain|\bchain\b|\bnft|\bmint|withdraw|token|crypto|giwa|testnet|mainnet"
    r"|블록체인|체인|민팅|발행|출금|꺼내|토큰|가상자산"
    r"|ブロックチェーン|チェーン|ミント|出金|トークン|暗号資産|仮想通貨"
    r"|区块链|链上|铸造|提现|代币|加密货币|虚拟货币", re.IGNORECASE)
# 지갑 주소 연결(iOS 에 있는 기능)의 낱말 — 그 화면의 키에서만 쓴다
WALLET_WORDS = re.compile(r"wallet|metamask|okx|지갑|ウォレット|钱包", re.IGNORECASE)
WALLET_KEYS = re.compile(r"^(wc_[a-z_]+|wl_address(_[a-z_]+)?|wl_linked_[a-z_]+|set_wallet_[a-z_]+)$")
# 신발을 사고파는 거래소 — iOS 에 없는 기능(안드로이드도 거래는 쉬는 중)
MARKET_WORDS = re.compile(
    r"marketplace|\bmarket\b|\btrad(?:e|es|ed|ing)\b|\bbids?\b|\blistings?\b"
    r"|거래|매물|입찰|시세|取引|マーケット|出品|入札|交易|市场|挂单|出价", re.IGNORECASE)
# iOS 화면이 부르는 키는 이름에도 이 낱말이 없어야 한다(키 이름도 앱 파일에 글자로 남는다)
CRYPTO_NAMES = re.compile(r"(^|_)(nft|web3|chain|onchain|mint|minted|minting|token|tokens|withdraw|withdrawal|giwa|testnet|mainnet|market"
                          r"|dex|vault|sell|trade|trading|escrow|swap|stake|staking|coin|coins|bid|bids|listing|listings|deposit)(_|\.|$)")
# iOS 에서만 다른 이름으로 옮기는 키(정규식 → 바꿀 글) — 옛 신발 이름: 안드로이드 nft_fire_01 → iOS oldshoe_fire_01,
# SUP 내역 화면(안드로이드 "지갑" 화면의 내역 부분)이 쓰는 키, 지갑 주소 줄(안드로이드 `…web3…`)의 키
IOS_RENAME = (
    (re.compile(r"^nft_((?:fire|water|wind|lightning)_\d\d)$"), r"oldshoe_\1"),
    (re.compile(r"^me_path_wallet$"), "me_path_sup"),
    (re.compile(r"^pv3_wallet_(have|earned|spent)$"), r"pv3_sup_\1"),
    (re.compile(r"^set_wallet_linked$"), "set_account_linked"),
    (re.compile(r"^set_web3_wallet$"), "set_wallet_address"),
    (re.compile(r"^set_wallet_connect$"), "set_wallet_link"),
    (re.compile(r"^wl_web3((?:_[a-z_]+)?)$"), r"wl_address\1"),
    # 신발 도감 · 내 신발 목록 · 강화 재료 줄 — 키 이름의 dex(탈중앙 거래소로 읽힌다) · vault · sell 을 화면이 하는 일의 이름으로
    (re.compile(r"^dex_(empty|filter_all|filter_missing|filter_owned|title)$"), r"guide_\1"),
    (re.compile(r"^sv3a_dex_(collected|missing)$"), r"sv3a_guide_\1"),
    (re.compile(r"^vault_filter_all$"), "closet_filter_all"),
    (re.compile(r"^fxp_why_sell_unlocked$"), "fxp_why_well_run"),
    # SUP 내역 줄의 이름(안드로이드 `ledger_…`) — iOS 는 내역 줄이라고만 부른다
    (re.compile(r"^ledger_(bonus_goal|carried_over|earn_course|earn_event|earn_invite|earn_party|earn_walk|other|spend_boost|spend_draw|spend_repair|spend_upgrade)$"), r"supline_\1"),
    # 러닝 기록 칸 이름 · 멈춘 러닝 되살리기 — 안드로이드는 이 글을 LITE 판 화면에서 먼저 써서 이름이 `lite_run_…` 이다.
    # iOS 에는 LITE 판 화면이 없다(이름만 남으면 숨은 판처럼 읽힌다 — `ABSENT_NAMES`)
    (re.compile(r"^lite_run_(km|pace|steps|time)$"), r"run_cell_\1"),
    (re.compile(r"^lite_run_recovery_(body|finish|resume|title)$"), r"run_recovery_\1"),
)
# iOS 코드가 만들어 부르는 꼴 가운데 그대로 읽으면 너무 넓은 것 — 꼴(코드의 글자 그대로) → 실제로 만드는 키(정규식).
# 여기 없는 꼴은 꼴 그대로 본다(신발 번호를 끼워 넣는 "shoe_…" → shoe_ 로 시작하는 모든 키를 쓰는 것으로).
TEMPLATE_KEYS = {
    "_desc": r"set_theme_(system|light|dark)_desc",  # ThemeMode.descKey = titleKey + "_desc"
    # 신발 모델 이름(shoe_1301 …) — 번호만 끼운다. 그대로 읽으면 shoe_ 로 시작하는 다른 화면의 글(iOS 에 없는 ⓘ 설명 · 내구도 알림 …)까지 실린다
    r"shoe_\(modelId)": r"shoe_\d+",
    r"shoe_\($0)": r"shoe_\d+",
    r"shoe_\(model.id)": r"shoe_\d+",  # 그림 이름(도감) — 같은 번호
    "item_": r"(?!)",  # 그림 이름(item_run_booster …)일 뿐 글 키가 아니다 — 그대로 읽으면 iOS 에 없는 "아이템칸"의 글이 실린다
}
# iOS 에 없는 판 · 화면의 이름으로 시작하는 키 — iOS 화면이 그 글을 쓰면 `IOS_RENAME` 으로 화면이 하는 일의 이름으로 옮긴다
ABSENT_NAMES = re.compile(r"^(lite|market|pup_room|territory)_")

# 안드로이드 서식 지정자(java.util.Formatter) — 위치 · 깃발 · 폭 · 정밀도 · 종류
SPEC = re.compile(r"%(?:(\d+)\$)?([-#+ 0,(]*)(\d+)?(\.\d+)?([a-zA-Z%])")
CONV = {"d": "lld", "s": "@", "S": "@", "f": "f", "x": "llx", "X": "llX", "e": "e", "g": "g"}


def unescape_android(text: str) -> str:
    """aapt 규칙: 따옴표로 감싼 곳은 공백 유지, \\n \\t \\' \\" \\@ \\? \\uXXXX, 따옴표 밖 여러 공백은 하나로."""
    out: list[str] = []
    i = 0
    quoted = False
    while i < len(text):
        ch = text[i]
        if ch == "\\" and i + 1 < len(text):
            nxt = text[i + 1]
            if nxt == "n":
                out.append("\n")
            elif nxt == "t":
                out.append("\t")
            elif nxt == "u" and re.fullmatch(r"[0-9a-fA-F]{4}", text[i + 2:i + 6]):
                out.append(chr(int(text[i + 2:i + 6], 16)))
                i += 6
                continue
            else:
                out.append(nxt)
            i += 2
            continue
        if ch == '"':
            quoted = not quoted
            i += 1
            continue
        if not quoted and ch in " \n\t\r":
            if not out or out[-1] != " ":
                out.append(" ")
            i += 1
            continue
        out.append(ch)
        i += 1
    joined = "".join(out)
    # 따옴표 밖 앞뒤 공백은 aapt 도 버린다(\u0020 처럼 이스케이프한 공백은 남는다 — 위에서 이미 글자가 됐으므로 원문으로 판단)
    lead = 0 if text[:1] in (" ", "\n", "\t", "\r") else None
    if lead == 0:
        joined = joined.lstrip(" ")
    if text[-1:] in (" ", "\n", "\t", "\r"):
        joined = joined.rstrip(" ")
    return joined


def has_spec(s: str) -> bool:
    return any(m.group(5) in CONV for m in SPEC.finditer(s))


def convert_format(s: str, formatted: bool = True) -> str:
    if not formatted or not has_spec(s):
        return s
    out: list[str] = []
    pos = 0
    for m in SPEC.finditer(s):
        out.append(s[pos:m.start()].replace("%", "%%"))
        index, flags, width, precision, kind = m.groups()
        if kind == "%":
            out.append("%%")
        elif kind in CONV:
            flags = (flags or "").replace(",", "")
            out.append("%" + (f"{index}$" if index else "") + flags + (width or "") + (precision or "") + CONV[kind])
        else:
            # 서식이 아니다(예: "100% a") — 글자 그대로
            out.append("%%" + m.group(0)[1:])
        pos = m.end()
    out.append(s[pos:].replace("%", "%%"))
    return "".join(out)


def strings_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "\\t")


def plist_escape(s: str) -> str:
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def read_lang(folder: Path) -> tuple[dict[str, str], dict[str, dict[str, str]]]:
    strings: dict[str, str] = {}
    plurals: dict[str, dict[str, str]] = {}
    for xml in sorted(folder.glob("*.xml")):
        root = ET.parse(xml).getroot()
        if root.tag != "resources":
            continue
        for el in root:
            name = el.get("name")
            if not name:
                continue
            formatted = el.get("formatted") != "false"
            if el.tag == "string":
                # <xliff:g> · <b> 같은 안쪽 꼬리표는 글만 남긴다
                strings[name] = convert_format(unescape_android("".join(el.itertext())), formatted)
            elif el.tag == "string-array":
                for i, item in enumerate(el.findall("item")):
                    strings[f"{name}.{i}"] = convert_format(unescape_android("".join(item.itertext())), formatted)
            elif el.tag == "plurals":
                plurals[name] = {
                    item.get("quantity"): convert_format(unescape_android("".join(item.itertext())), formatted)
                    for item in el.findall("item")
                }
    return strings, plurals


def render_strings(lang: str, strings: dict[str, str]) -> str:
    lines = [f"/* {lang} — ios/tools/import_strings.py 가 app/src/main/res 에서 만든 파일. 손으로 고치지 않는다 */", ""]
    lines += [f'"{strings_escape(k)}" = "{strings_escape(strings[k])}";' for k in sorted(strings)]
    return "\n".join(lines) + "\n"


def render_stringsdict(plurals: dict[str, dict[str, str]]) -> str:
    out = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">',
        "<!-- ios/tools/import_strings.py 가 만든 파일. 손으로 고치지 않는다 -->",
        '<plist version="1.0">',
        "<dict>",
    ]
    for key in sorted(plurals):
        forms = plurals[key]
        out += [
            f"\t<key>{plist_escape(key)}</key>", "\t<dict>",
            "\t\t<key>NSStringLocalizedFormatKey</key>", "\t\t<string>%#@n@</string>",
            "\t\t<key>n</key>", "\t\t<dict>",
            "\t\t\t<key>NSStringFormatSpecTypeKey</key>", "\t\t\t<string>NSStringPluralRuleType</string>",
            "\t\t\t<key>NSStringFormatValueTypeKey</key>", "\t\t\t<string>lld</string>",
        ]
        for q in ("zero", "one", "two", "few", "many", "other"):
            if q in forms:
                out += [f"\t\t\t<key>{q}</key>", f"\t\t\t<string>{plist_escape(forms[q])}</string>"]
        out += ["\t\t</dict>", "\t</dict>"]
    out += ["</dict>", "</plist>"]
    return "\n".join(out) + "\n"


def read_ios_only(known: set[str]) -> dict[str, dict[str, str]]:
    """iOS 에서만 다르게 쓰는 글 — 모든 언어가 같은 키를 갖고, 키는 안드로이드에 있는 것이어야 한다(낡은 줄이 남지 않게)."""
    if not IOS_ONLY.exists():
        return {}
    table = json.loads(IOS_ONLY.read_text(encoding="utf-8"))
    langs = [lang for _, lang in LANGS]
    problems = [f"언어가 다르다: {sorted(table)} (있어야 할 것 {langs})"] if sorted(table) != sorted(langs) else []
    keys = set().union(*(set(v) for v in table.values())) if table else set()
    for lang in table:
        missing = sorted(keys - set(table[lang]))
        if missing:
            problems.append(f"{lang} 에 없는 키: {', '.join(missing)}")
    unknown = sorted(keys - known)
    if unknown:
        problems.append(f"안드로이드 문자열에 없는 키: {', '.join(unknown)}")
    if problems:
        raise SystemExit(f"{IOS_ONLY.relative_to(ROOT)} — " + " / ".join(problems))
    return {lang: {k: convert_format(v) for k, v in rows.items()} for lang, rows in table.items()}


def swift_keys() -> set[str]:
    """iOS 화면이 글자 그대로 부르는 문자열 키(따옴표 안의 이름)."""
    found: set[str] = set()
    for folder in SWIFT:
        for path in folder.rglob("*.swift"):
            found.update(re.findall(r'"([A-Za-z0-9_.]+)"', path.read_text(encoding="utf-8", errors="ignore")))
    return found


def ios_key(key: str) -> str:
    """iOS 파일에 적는 키 이름(대부분 안드로이드 이름 그대로)."""
    for pattern, to in IOS_RENAME:
        if pattern.match(key):
            return pattern.sub(to, key)
    return key


LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
INTERPOLATION = re.compile(r"\\\((?:[^()]|\([^()]*\))*\)")
FORMAT = re.compile(r"%(?:\d+\$)?[-0 ]*(\d*)(?:ll|l)?([@dsf])")


def swift_templates() -> list[re.Pattern[str]]:
    """iOS 코드가 만들어 부르는 키의 꼴 — 끼워 넣기(스위프트의 역슬래시 괄호) · 서식(`"oldshoe_%@_%02d"`) · 이어 붙이기(`"iv3_filter_" + x`, `x + "_desc"`)."""
    hole = "\x00"
    found: dict[str, str] = {}
    for folder in SWIFT:
        for path in folder.rglob("*.swift"):
            for m in LITERAL.finditer(path.read_text(encoding="utf-8", errors="ignore")):
                raw = m.group(1)
                if raw in TEMPLATE_KEYS:
                    found[raw] = TEMPLATE_KEYS[raw]
                    continue
                digits: list[str] = []

                def spec(f: re.Match[str]) -> str:
                    digits.append(rf"\d{{{int(f.group(1))}}}" if f.group(2) == "d" and f.group(1) else (r"\d+" if f.group(2) == "d" else ".+"))
                    return "\x01"

                core = FORMAT.sub(spec, INTERPOLATION.sub(hole, raw))
                if (hole in core or "\x01" in core) and re.fullmatch(r"[A-Za-z0-9_.\x00\x01]+", core) and re.search(r"[a-z]_|_[a-z]", core):
                    parts = iter(digits)
                    found[raw] = "".join(".+" if ch == hole else next(parts) if ch == "\x01" else re.escape(ch) for ch in core)
                elif re.fullmatch(r"[a-z][a-z0-9_]*_", raw):
                    found[raw] = re.escape(raw) + ".+"
                elif re.fullmatch(r"_[a-z0-9_]+", raw):
                    found[raw] = ".+" + re.escape(raw)
    return [re.compile(f"^(?:{rx})$") for rx in sorted(set(found.values()))]


def beta_words(merged: dict[str, dict[str, str]]) -> list[str]:
    """iOS 화면이 쓰는 글 가운데 베타라고 적은 것 — 있으면 strings_ios.json 에 그 키의 글을 더한다."""
    used = swift_keys()
    out: list[str] = []
    for lang, strings in merged.items():
        for key in sorted(strings):
            if key.split(".")[0] in used and BETA_WORDS.search(strings[key]):
                out.append(f"{lang} {key}: {strings[key]}")
    return out


def called(key: str, used: set[str], templates: list[re.Pattern[str]]) -> bool:
    """iOS 코드가 부르는 키인가 — 글자 그대로(배열은 `이름.번호` 의 이름) 또는 만들어 부르는 꼴."""
    return key.split(".")[0] in used or any(t.match(key) for t in templates)


def hidden_words(texts: dict[str, list[str]], keep: set[str]) -> list[str]:
    """iOS 가 부르는 글 가운데 iOS 에 없는 기능(블록체인 · 거래소)을 말하는 것, 지갑 주소 연결 화면 밖에서 지갑을 말하는 것. texts: 키 → 네 언어의 글."""
    bad: list[str] = []
    for key in sorted(keep):
        rows = texts[key]
        hit = next((row for row in rows if CRYPTO_WORDS.search(row) or MARKET_WORDS.search(row)), None)
        if hit is None and not WALLET_KEYS.match(key):
            hit = next((row for row in rows if WALLET_WORDS.search(row)), None)
        if hit is not None:
            bad.append(f"{key}: {hit}")
        elif CRYPTO_NAMES.search(key) or ABSENT_NAMES.match(key):
            bad.append(f"{key}: 키 이름(IOS_RENAME 으로 옮긴다)")
    return bad


def swift_calls() -> set[str]:
    """`L("키")` · `L("키", …)` 처럼 글자 그대로 부른 키 — 만든 파일에 꼭 있어야 한다."""
    found: set[str] = set()
    for folder in SWIFT:
        for path in folder.rglob("*.swift"):
            found.update(re.findall(r'\bL\(\s*"([A-Za-z0-9_.]+)"\s*[,)]', path.read_text(encoding="utf-8", errors="ignore")))
    return found


def build() -> dict[Path, str]:
    files: dict[Path, str] = {}
    base_strings, base_plurals = read_lang(RES / "values")
    # iOS 계정 전용 주소 확인과 원장 표시. 네 언어 모두 있어야 하고 사용하지 않는 키는 거부한다.
    ios_only = read_ios_only(set(base_strings) | {"wc_profile_scope", "supline_transfer", "supline_reversal",
                                                    "access_gift_title", "access_gift_body"})
    # 언어마다: 기본(en) 글 위에 그 언어 글, 그 위에 iOS 에서만 다른 글 — 키는 iOS 이름으로
    full: dict[str, dict[str, str]] = {}
    plurals_of: dict[str, dict[str, dict[str, str]]] = {}
    for folder, lang in LANGS:
        strings, plurals = read_lang(RES / folder)
        rows = {**base_strings, **strings, **ios_only.get(lang, {})}
        full[lang] = {ios_key(k): v for k, v in rows.items()}
        if len(full[lang]) != len(rows):
            raise SystemExit("IOS_RENAME 이 두 키를 같은 이름으로 옮긴다")
        plurals_of[lang] = {**base_plurals, **plurals}
    # iOS 코드가 부르는 글만 남긴다. 낱말은 iOS 덮어쓰기를 적용한 네 언어의 글로 본다(바꾼 글은 걸리지 않게)
    used, templates = swift_keys(), swift_templates()
    texts = {key: [full[lang].get(key, "") for _, lang in LANGS] for key in full["en"]}
    keep = {key for key in texts if called(key, used, templates)}
    plural_keep = {key for key in base_plurals if called(key, used, templates)}
    for key in sorted(plural_keep):
        texts[key] = [form for _, lang in LANGS for form in plurals_of[lang][key].values()]
    bad = hidden_words(texts, keep | plural_keep)
    if bad:
        raise SystemExit("iOS 화면이 쓰는 글에 iOS 에 없는 기능(블록체인 · 거래소) 말이나 지갑 주소 연결 화면 밖의 지갑 말이 있다(App Store 심사 2.5.19) — "
                         "ios/tools/strings_ios.json 에 이 키의 글을 더한다:\n  " + "\n  ".join(bad))
    missing = sorted(swift_calls() - keep - plural_keep)
    if missing:
        raise SystemExit("iOS 코드가 부르는데 안드로이드 문자열에 없는 키(이름을 바꿨으면 IOS_RENAME 에 더한다): " + ", ".join(missing))
    stale = sorted(ios_key(k) for rows in ios_only.values() for k in rows if ios_key(k) not in keep)
    if stale:
        raise SystemExit(f"{IOS_ONLY.relative_to(ROOT)} — iOS 코드가 부르지 않는 키의 글(지운다): " + ", ".join(sorted(set(stale))))
    merged: dict[str, dict[str, str]] = {}
    for _, lang in LANGS:
        lproj = OUT / f"{lang}.lproj"
        merged[lang] = {k: v for k, v in full[lang].items() if k in keep}
        files[lproj / "Localizable.strings"] = render_strings(lang, merged[lang])
        files[lproj / "Localizable.stringsdict"] = render_stringsdict({k: v for k, v in plurals_of[lang].items() if k in plural_keep})
    beta = beta_words(merged)
    if beta:
        raise SystemExit("iOS 화면이 쓰는 글에 '베타'가 있다(App Store 심사 2.2) — ios/tools/strings_ios.json 에 이 키의 글을 더한다:\n  "
                         + "\n  ".join(beta))
    return files


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="파일이 지금 안드로이드 문자열과 같은지만 본다")
    args = ap.parse_args()
    files = build()
    stale = [p for p, text in files.items() if not p.exists() or p.read_text(encoding="utf-8") != text]
    if args.check:
        for p in stale:
            print(f"다시 만들어야 함: {p.relative_to(ROOT)} — python3 ios/tools/import_strings.py")
        return 1 if stale else 0
    for p, text in files.items():
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding="utf-8")
    counts = {p.parent.name: text.count("\n") - 2 for p, text in files.items() if p.suffix == ".strings"}
    print("옮김:", ", ".join(f"{k} {v}" for k, v in counts.items()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
