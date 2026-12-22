#!/usr/bin/env python3
"""매일 숫자(서버 0149 daily_stats_v2 의 JSON) → 플랫폼 하나의 최근 30일 차트 PNG.

    python3 tools/daily_stats_chart.py stats.json android chart.png

사용자 "차트로 볼 순 없나"(2026-12-22) — 텔레그램 글에 그림으로 붙인다(daily-stats.yml).
판 셋을 위아래로: 들어온 사람 · 러닝 · 새로 가입. 날마다 막대 하나, 어제 막대만 진하게(값은 판 오른쪽 위), 점선은 최근 7일 평균.
글꼴은 앱의 Paperlogy(한글 — 러너가 따로 깔 것 없음). 그림은 메신저로만 보내고 저장소 · 로그에 남기지 않는다.
"""
import json
import math
import os
import sys

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
from matplotlib import font_manager  # noqa: E402
from matplotlib.patches import Polygon  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT_DIR = os.path.join(ROOT, "app", "src", "main", "res", "font")
for f in ("paperlogy_4regular.ttf", "paperlogy_6semibold.ttf", "paperlogy_7bold.ttf"):
    font_manager.fontManager.addfont(os.path.join(FONT_DIR, f))
plt.rcParams["font.family"] = "Paperlogy"

SURFACE = "#ffffff"
TEXT = "#191919"
TEXT_2 = "#666666"
GRID = "#e6e6e6"
BAR = "#257de0"        # 어제
BAR_PAST = "#a8c9f0"   # 그 전 날들(같은 파랑을 옅게)
NAME = {"android": "안드로이드", "ios": "iOS"}
PANELS = [("dau", "들어온 사람", "명"), ("runs", "러닝", "번"), ("signups", "새로 가입", "명")]

W_PX, H_PX, DPI = 1080, 1350, 100


def nice_top(v):
    """눈금 둘(절반 · 끝)이 깔끔한 숫자가 되는 가장 작은 축 위 — 값보다 15% 넘게 여유."""
    need = max(v, 1) * 1.15
    cands = sorted(step * mag * 2 for step in (1, 2, 2.5, 5) for mag in (1, 10, 100, 1000, 10000, 100000))
    return next((c for c in cands if c >= need and c >= 4), need)


def bars(ax, values, top):
    """막대 — 폭 24px 이하 · 끝 4px 둥글게 · 바닥은 반듯하게(한 도형이라 이음매가 없다)."""
    ax.figure.canvas.draw()
    bbox = ax.get_window_extent()
    n = len(values)
    lo, hi = ax.get_xlim()
    x_per_px = (hi - lo) / bbox.width
    y_per_px = top / bbox.height
    w = min(24.0, (bbox.width / n) * 0.62) * x_per_px
    for i, v in enumerate(values):
        if v <= 0:
            continue
        x0, x1 = i - w / 2, i + w / 2
        r_px = min(4.0, (v / y_per_px) / 2)
        rx, ry = r_px * x_per_px, r_px * y_per_px
        pts = [(x0, 0)]
        for k in range(9):  # 왼쪽 위 모서리
            t = math.pi - (math.pi / 2) * k / 8
            pts.append((x0 + rx + rx * math.cos(t), v - ry + ry * math.sin(t)))
        for k in range(9):  # 오른쪽 위 모서리
            t = math.pi / 2 - (math.pi / 2) * k / 8
            pts.append((x1 - rx + rx * math.cos(t), v - ry + ry * math.sin(t)))
        pts.append((x1, 0))
        ax.add_patch(Polygon(pts, closed=True, facecolor=BAR if i == n - 1 else BAR_PAST, edgecolor="none", zorder=3))


def chart(data, platform, out):
    series = data[platform]["series"]
    days = [s["d"] for s in series]
    fig = plt.figure(figsize=(W_PX / DPI, H_PX / DPI), dpi=DPI, facecolor=SURFACE)
    y, m, d = data["day"].split("-")
    fig.text(0.07, 0.955, f"{NAME[platform]} 최근 30일", fontsize=30, fontweight="bold", color=TEXT, va="top")
    fig.text(0.07, 0.912, f"진한 막대가 어제({int(m)}월 {int(d)}일), 점선은 최근 7일 평균", fontsize=17, color=TEXT_2, va="top")

    tops = [0.81, 0.545, 0.28]
    for (key, label, unit), y0 in zip(PANELS, tops):
        vals = [int(s[key]) for s in series]
        top = nice_top(max(vals + [1]))
        ax = fig.add_axes([0.07, y0 - 0.19, 0.80, 0.19])
        ax.set_facecolor(SURFACE)
        ax.set_xlim(-0.6, len(vals) - 0.4)
        ax.set_ylim(0, top)
        for sp in ax.spines.values():
            sp.set_visible(False)
        ax.spines["bottom"].set_visible(True)
        ax.spines["bottom"].set_color("#bdbdbd")
        ax.yaxis.tick_right()
        ax.set_yticks([top / 2, top])
        ax.set_yticklabels([f"{top / 2:,.0f}" if top / 2 == int(top / 2) else f"{top / 2:,.1f}", f"{top:,.0f}"])
        ax.tick_params(axis="y", length=0, labelsize=14, labelcolor=TEXT_2, pad=6)
        ax.grid(axis="y", color=GRID, linewidth=1, zorder=0)
        ticks = [i for i in range(len(days)) if (len(days) - 1 - i) % 7 == 0]
        ax.set_xticks(ticks)
        ax.set_xticklabels([f"{int(days[i][5:7])}/{int(days[i][8:10])}" for i in ticks])
        ax.tick_params(axis="x", length=0, labelsize=14, labelcolor=TEXT_2, pad=6)

        bars(ax, vals, top)
        avg = sum(vals[-7:]) / 7.0
        if avg > 0:
            ax.axhline(avg, color=TEXT_2, linewidth=1.5, linestyle=(0, (6, 4)), zorder=4)
            ax.text(-0.4, avg + top * 0.02, f"7일 평균 {avg:,.1f}", fontsize=14, color=TEXT_2, va="bottom", zorder=5,
                    bbox=dict(boxstyle="square,pad=0.15", facecolor=SURFACE, edgecolor="none"))
        last = vals[-1]
        fig.text(0.07, y0 + 0.02, label, fontsize=20, fontweight="semibold", color=TEXT, va="bottom")
        fig.text(0.87, y0 + 0.02, f"어제 {last:,}{unit}", fontsize=17, color=TEXT_2, ha="right", va="bottom")

    fig.savefig(out, dpi=DPI, facecolor=SURFACE)
    plt.close(fig)


if __name__ == "__main__":
    path, platform, out = sys.argv[1], sys.argv[2], sys.argv[3]
    with open(path, encoding="utf-8") as f:
        chart(json.load(f), platform, out)
