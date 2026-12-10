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
- 블록체인 판(안드로이드 WEB3)에만 있는 기능의 글 — NFT 발행 · 꺼내기(출금) · 체인 기록 · 지갑 보상 뽑기 — 은 iOS 코드가 부르지 않으면 넣지 않는다
  (App Store 심사 지침 2.5.19 "숨겨진 · 잠든 · 설명 없는 기능" — 2026-12-09 반려: 앱 파일 안의 쓰지 않는 지갑 · NFT 글).
  iOS 화면이 그런 글을 부르면 이 도구가 멈춘다 — 화면 글을 strings_ios.json 으로 바꾸거나 CRYPTO_OK 에 까닭과 함께 더한다.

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
# App Store 심사 지침 2.5.19 — iOS 에 없는 블록체인 기능(발행 · 출금 · 체인 · 지갑 보상)을 말하는 글(영어 · 한국어 글로 본다)
CRYPTO_WORDS = re.compile(
    r"web3|wallet|metamask|okx|rabby|blockchain|on-?chain|\bchain\b|\bnft|\bmint|withdraw|token|crypto|giwa|testnet|mainnet"
    r"|지갑|블록체인|체인|민팅|발행|출금|꺼내|토큰|가상자산", re.IGNORECASE)
# iOS 화면이 부르는 글 가운데 위 낱말이 있어도 되는 것 — 지갑 주소 연결(스토어 판 기능, 심사 메모 · 설명에 적었다)만
CRYPTO_OK = re.compile(r"^(wc_.*|wl_web3.*|wl_linked_.*|set_web3_wallet|set_wallet_.*|pv3_wallet_linked)$")
# iOS 코드가 키를 이어 붙여 부르는 앞머리 — 이 이름으로 시작하는 키는 빼지 않는다(글자 그대로 찾을 수 없다)
DYNAMIC_PREFIXES = ("achievement_best_", "bg_", "bg_kind_", "run_reason_", "shoe_", "shoe_tier_", "wallet_logo_")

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


def beta_words(merged: dict[str, dict[str, str]]) -> list[str]:
    """iOS 화면이 쓰는 글 가운데 베타라고 적은 것 — 있으면 strings_ios.json 에 그 키의 글을 더한다."""
    used = swift_keys()
    out: list[str] = []
    for lang, strings in merged.items():
        for key in sorted(strings):
            if key.split(".")[0] in used and BETA_WORDS.search(strings[key]):
                out.append(f"{lang} {key}: {strings[key]}")
    return out


def crypto_keys(base: dict[str, str], ko: dict[str, str], used: set[str]) -> tuple[set[str], list[str]]:
    """블록체인 기능 글 — (iOS 가 부르지 않아 뺄 키, iOS 가 부르는데 허락되지 않은 키)."""
    drop: set[str] = set()
    bad: list[str] = []
    for key, text in base.items():
        if not (CRYPTO_WORDS.search(text) or CRYPTO_WORDS.search(ko.get(key, ""))):
            continue
        if key.split(".")[0] in used:
            if not CRYPTO_OK.match(key):
                bad.append(f"{key}: {text}")
        elif not key.startswith(DYNAMIC_PREFIXES):
            drop.add(key)
    return drop, sorted(bad)


def build() -> dict[Path, str]:
    files: dict[Path, str] = {}
    base_strings, base_plurals = read_lang(RES / "values")
    ios_only = read_ios_only(set(base_strings))
    ko_strings, _ = read_lang(RES / "values-ko")
    # 블록체인 글은 iOS 덮어쓰기를 먼저 적용한 글로 본다(바꾼 글은 걸리지 않게)
    drop, bad = crypto_keys({**base_strings, **ios_only.get("en", {})}, {**ko_strings, **ios_only.get("ko", {})}, swift_keys())
    if bad:
        raise SystemExit("iOS 화면이 쓰는 글에 블록체인 판 기능 말이 있다(App Store 심사 2.5.19) — ios/tools/strings_ios.json 에 이 키의 글을 더한다:\n  "
                         + "\n  ".join(bad))
    merged: dict[str, dict[str, str]] = {}
    for folder, lang in LANGS:
        strings, plurals = read_lang(RES / folder)
        lproj = OUT / f"{lang}.lproj"
        merged[lang] = {k: v for k, v in {**base_strings, **strings, **ios_only.get(lang, {})}.items() if k not in drop}
        files[lproj / "Localizable.strings"] = render_strings(lang, merged[lang])
        files[lproj / "Localizable.stringsdict"] = render_stringsdict({**base_plurals, **plurals})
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
