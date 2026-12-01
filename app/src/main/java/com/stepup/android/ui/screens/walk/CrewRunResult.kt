package com.stepup.android.ui.screens.walk

import androidx.compose.runtime.Immutable

/*
 * 크루 러닝 결과의 보상 줄 — 결과 3판(RunV3Result, 2026-12-01 after-14)이 "내 신발 · 함께 달린 N명 · 크루 Lv" 줄과
 * 꼭 필요할 때만 한 문장으로 그린다. 서버가 정산하기 전에는 줄이 없다.
 */

/** 결과 보상 칸의 금액 줄 — 왼쪽 이름, 오른쪽 값("내 신발" | "38.40") */
@Immutable
internal data class CrewRewardRow(val label: String, val value: String, val tag: String? = null)

/** 결과 보상 칸에 둘 것 — 금액 줄들과 꼭 필요할 때만 한 문장(더 늘어날 수 있음 · 크루 체력이 바닥남) */
@Immutable
internal data class CrewRewardBreakdown(val rows: List<CrewRewardRow> = emptyList(), val sentence: String? = null)
