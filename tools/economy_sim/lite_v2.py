#!/usr/bin/env python3
"""LITE 경제 2판(2026-12-08) 모형 — 포인트는 걸어서만, 광고는 체력 회복 · 2배권만.

서버 0144(lite_* 설정)와 같은 값 · 같은 셈. 값을 바꾸면 여기와 서버 설정을 함께 고친다.
  python3 tools/economy_sim/lite_v2.py           # 표
  python3 tools/economy_sim/lite_v2.py --check   # 지켜야 할 것(아래 INVARIANTS) — 어기면 1

광고 단가는 공개 자료가 게임 위주라 리워드 앱은 낮게 잡았다(docs/lite-economy-v2-2026-12-08.md 2장).
실제 단가가 나오면 AD_* 만 바꿔 다시 돌린다 — 지급 비율이 넘치면 RATE_LV20 을 내린다.
"""
import sys

# ── 서버 설정(0144) ────────────────────────────────────────────────
RATE_LV1 = 1.0          # lite_rate_lv1 — 1,000 걸음마다 P
RATE_LV20 = 2.2         # lite_rate_lv20
MAX_LEVEL = 20          # lite_max_level
STEPS_PER_LEVEL = 10_000  # lite_v2_steps_per_level
BASE_SEC = 600          # lite_stamina_base_sec — 하루 기본 체력(10분)
PLUS_BASE_SEC = 1200    # lite_plus_base_sec — 플러스면 하루 기본 체력
RECOVER_SEC = 600       # lite_recover_sec — 광고 한 편에 체력
RECOVER_PER_DAY = 5     # lite_recover_per_day
DOUBLE_PER_DAY = 3      # lite_double_per_day
SLOT_STEPS = 1600       # lite_slot_steps — 2배권이 더해 주는 몫의 상한(10분 걸음)
DAY_CAP = 60            # lite_day_cap — 하루 포인트 안전 상한
PLUS_PRICE = 4900       # Play 상품 lite_plus_monthly(원, 부가세 포함)
PLAY_FEE = 0.15

# ── 가정(어림) ─────────────────────────────────────────────────────
AD_REWARDED = 8.0       # 보상형 한 편 — 원(보수적으로)
AD_NATIVE = 1.0         # 네이티브 한 번 — 원
NATIVE_PER_OPEN_DAY = 5
SPM = 160               # 분당 걸음(뛰기 · 빨리 걷기)


def rate(level: int) -> float:
    lv = max(1, min(level, MAX_LEVEL))
    return RATE_LV1 + (RATE_LV20 - RATE_LV1) * (lv - 1) / (MAX_LEVEL - 1)


def slot_points(level: int) -> float:
    return SLOT_STEPS * rate(level) / 1000


def run_day(level: int, run_min: float, recovers: int, doubles: int, plus: bool = False) -> dict:
    """하루 — run_min 분 달리고 광고(또는 플러스) recovers · doubles 번"""
    base = PLUS_BASE_SEC if plus else BASE_SEC
    stamina = base + min(recovers, RECOVER_PER_DAY) * RECOVER_SEC
    counted_sec = min(run_min * 60, stamina)
    steps = counted_sec / 60 * SPM
    walk = steps * rate(level) / 1000
    dbl = min(doubles, DOUBLE_PER_DAY) * min(walk, slot_points(level))
    pts = min(walk + dbl, DAY_CAP)
    return {"points": pts, "ads": 0 if plus else min(recovers, RECOVER_PER_DAY) + min(doubles, DOUBLE_PER_DAY)}


def months_to_max(steps_per_month: float) -> float:
    return (MAX_LEVEL - 1) * STEPS_PER_LEVEL / steps_per_month


PROFILES = {
    # 이름: (레벨, 한 달 러닝 날, 러닝 분, 회복 광고, 2배 광고, 앱 연 날)
    "가끔 Lv3": (3, 6, 25, 1, 1, 8),
    "보통 Lv10": (10, 12, 30, 2, 1, 15),
    "열심 Lv20": (20, 20, 40, 3, 2, 25),
    "끝까지 Lv20": (20, 30, 60, 5, 3, 30),
}


def month(level, run_days, run_min, rec, dbl, open_days, plus=False):
    d = run_day(level, run_min, rec, dbl, plus)
    pts = d["points"] * run_days
    rewarded = 0 if plus else d["ads"] * run_days * AD_REWARDED
    native = 0 if plus else open_days * NATIVE_PER_OPEN_DAY * AD_NATIVE
    sub = PLUS_PRICE * (1 - PLAY_FEE) if plus else 0
    rev = rewarded + native + sub
    return {"points": pts, "rewarded": rewarded, "native": native, "sub": sub, "rev": rev,
            "keep": rev - pts, "ratio": pts / rev if rev else float("inf")}


def per_ad_ratio(level: int) -> float:
    """광고 한 편이 늘리는 포인트(가장 많을 때) ÷ 광고 한 편 수익"""
    return slot_points(level) / AD_REWARDED


INVARIANTS = []


def check(name, ok, detail):
    INVARIANTS.append((name, ok, detail))


def main():
    print("레벨별 — 1,000걸음 P · 10분 몫 P · 광고 한 편 지급 비율")
    for lv in (1, 5, 10, 15, 20):
        print(f"  Lv{lv:>2}  {rate(lv):.2f}P  {slot_points(lv):.2f}P  {per_ad_ratio(lv) * 100:.0f}%")
    print(f"만렙까지 걸음 {(MAX_LEVEL - 1) * STEPS_PER_LEVEL:,} — 한 달 5.4만 걸음이면 {months_to_max(54_000):.1f}달")
    print()
    print(f"{'한 달':<12}{'포인트':>8}{'보상형':>8}{'네이티브':>8}{'수익':>8}{'남김':>8}{'비율':>7}")
    rows = {}
    for name, p in PROFILES.items():
        m = month(*p)
        rows[name] = m
        print(f"{name:<12}{m['points']:>8.0f}{m['rewarded']:>8.0f}{m['native']:>8.0f}{m['rev']:>8.0f}{m['keep']:>8.0f}{m['ratio'] * 100:>6.0f}%")
    plus = month(20, 30, 60, 5, 3, 30, plus=True)
    print(f"{'플러스 최대':<12}{plus['points']:>8.0f}{'-':>8}{'-':>8}{plus['rev']:>8.0f}{plus['keep']:>8.0f}{plus['ratio'] * 100:>6.0f}%")

    # 지켜야 할 것
    check("광고 한 편이 늘리는 포인트 ≤ 광고 수익의 45%(만렙)", per_ad_ratio(MAX_LEVEL) <= 0.45,
          f"{per_ad_ratio(MAX_LEVEL) * 100:.0f}%")
    check("보통 사용자 지급 ≤ 수익의 40%", rows["보통 Lv10"]["ratio"] <= 0.40, f"{rows['보통 Lv10']['ratio'] * 100:.0f}%")
    check("어떤 사용자도 우리가 손해 보지 않음", all(r["keep"] > 0 for r in rows.values()),
          ", ".join(f"{k} {v['keep']:.0f}원" for k, v in rows.items()))
    check("만렙을 끝까지 써도 한 달 1,200P 안", rows["끝까지 Lv20"]["points"] <= 1200,
          f"{rows['끝까지 Lv20']['points']:.0f}P")
    check("만렙을 끝까지 쓰면 한 달 800P 넘음(천 원 언저리)", rows["끝까지 Lv20"]["points"] >= 800,
          f"{rows['끝까지 Lv20']['points']:.0f}P")
    check("플러스 구독자 최대 지급 < 구독 순수익의 40%", plus["points"] < plus["sub"] * 0.4,
          f"{plus['points']:.0f}P / {plus['sub']:.0f}원")
    check("보통(한 달 5.4만 걸음)이면 만렙까지 3 ~ 5달", 3 <= months_to_max(54_000) <= 5,
          f"{months_to_max(54_000):.1f}달")
    check("하루 상한이 만렙 하루 최대보다 큼(상한은 안전판일 뿐)",
          DAY_CAP >= run_day(20, 60, 5, 3)["points"], f"{run_day(20, 60, 5, 3)['points']:.1f}P ≤ {DAY_CAP}")
    print()
    bad = 0
    for name, ok, detail in INVARIANTS:
        print(("OK   " if ok else "FAIL ") + name + " — " + detail)
        bad += 0 if ok else 1
    if "--check" in sys.argv and bad:
        sys.exit(1)


if __name__ == "__main__":
    main()
