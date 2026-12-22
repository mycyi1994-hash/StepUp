#!/usr/bin/env python3
"""매일 숫자(서버 0149 public.daily_stats_v2 의 JSON) → 플랫폼 하나의 메신저 글.

    python3 tools/daily_stats_message.py stats.json android html   # 텔레그램(parse_mode=HTML)
    python3 tools/daily_stats_message.py stats.json ios plain        # 디스코드 · 미리보기

사용자 "iOS 랑 안드로이드 따로 · 지금 문구 자체가 보기 힘듦"(2026-12-22) — 한 줄에 하나, 이름 다음에 숫자.
체인 기록(두 앱이 함께 쓰는 서버 일)은 안드로이드 글 맨 아래에만 둔다.
이 글은 공개 저장소의 Actions 로그에 찍지 않는다 — 워크플로는 메신저로만 보낸다.
"""
import html
import json
import sys

DOW = ["일", "월", "화", "수", "목", "금", "토"]
TITLE = {"android": "🤖 안드로이드", "ios": "🍎 iOS"}


def num(v):
    if isinstance(v, float) and not v.is_integer():
        return f"{v:,.1f}"
    return f"{int(round(v)):,}"


def change(now, before):
    if not before:
        return ""
    pct = round(100.0 * (now - before) / before)
    return f"{'+' if pct >= 0 else ''}{pct}%"


def rate(back, base):
    if not base:
        return "해당 없음"
    return f"{back} / {base}명 ({round(100.0 * back / base)}%)"


def message(data, platform, fmt="html"):
    s = data[platform]
    b = (lambda t: f"<b>{html.escape(str(t))}</b>") if fmt == "html" else (lambda t: str(t))
    y, m, d = data["day"].split("-")
    lines = [f"{b(TITLE[platform])}  {int(m)}월 {int(d)}일 ({DOW[int(data['dow'])]})", ""]

    def row(name, value, note=""):
        lines.append(f"{name}  {b(value)}" + (f"  ({note})" if note else ""))

    lines.append(b("이용자"))
    c = change(s["dau"], s["dau_prev"])
    row("어제 들어온 사람", f"{num(s['dau'])}명", f"전날보다 {c}" if c else "")
    row("지난주 같은 요일", f"{num(s['dau_week_ago'])}명")
    c = change(s["wau"], s["wau_prev"])
    row("최근 7일", f"{num(s['wau'])}명", f"그 전 7일보다 {c}" if c else "")
    row("최근 30일", f"{num(s['mau'])}명")
    row("새로 가입", f"{num(s['signups'])}명", f"초대 코드 {num(s['code_in'])}명" if s["code_in"] else "")
    row("전체 가입", f"{num(s['users_total'])}명")
    lines.append("")

    lines.append(b("다시 온 사람") + "  (어제 기준)")
    row("가입 다음 날", rate(s["d1_back"], s["d1_base"]))
    row("가입 7일 뒤", rate(s["d7_back"], s["d7_base"]))
    lines.append("")

    lines.append(b("러닝"))
    row("러닝", f"{num(s['run_n'])}번", f"{num(s['runners'])}명" if s["runners"] else "")
    row("거리", f"{num(float(s['km']))} km")
    if s["runners"]:
        row("1인 평균", f"{round(s['minutes'] / s['runners'])}분")
    row("크루 러닝", f"{num(s['crew_runners'])}명")
    if s["run_void"] or s["run_flagged"]:
        row("무효", f"{num(s['run_void'])}번", f"확인 필요 {num(s['run_flagged'])}번" if s["run_flagged"] else "")
    lines.append("")

    lines.append(b("SUP"))
    row("적립", num(float(s["sup_in"])))
    row("사용", num(float(s["sup_out"])))
    lines.append("")

    lines.append(b("커뮤니티"))
    row("새 글", f"{num(s['posts'])}개", f"번개 {num(s['flash_posts'])}개" if s["flash_posts"] else "")
    lines.append("")

    lines.append(b("앱 판") + "  (최근 30일 들어온 사람)")
    vers = s["versions"] or []
    if not vers:
        lines.append("없음")
    for v in vers:
        name = "예전 판" if v["v"] == "old" else f"{v['v']}판"
        row(name, f"{num(v['n'])}명")

    if platform == "android":
        sysd = data["system"]
        lines += ["", b("체인 기록") + "  (두 앱 함께)"]
        row("어제 보낸 기록", f"{num(sysd['chain_jobs'])}건")
        row("지금 대기", f"{num(sysd['chain_queue'])}건")
        row("최근 7일 실패", f"{num(sysd['chain_failed_7d'])}건")

    return "\n".join(lines)


if __name__ == "__main__":
    path, platform = sys.argv[1], sys.argv[2]
    fmt = sys.argv[3] if len(sys.argv) > 3 else "html"
    with open(path, encoding="utf-8") as f:
        print(message(json.load(f), platform, fmt))
