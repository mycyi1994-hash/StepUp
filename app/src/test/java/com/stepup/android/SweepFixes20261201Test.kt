package com.stepup.android

import androidx.compose.ui.unit.dp
import com.stepup.android.domain.Faction
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.ServerStats
import com.stepup.android.domain.ShoeRules
import com.stepup.android.domain.ShoeV5
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.StatPoints
import com.stepup.android.domain.StatV5Live
import com.stepup.android.domain.StatV5State
import com.stepup.android.domain.wearPoints
import com.stepup.android.ui.screens.gacha.boxCardHeight
import com.stepup.android.ui.screens.gacha.drawStageHeight
import com.stepup.android.ui.screens.items.PointsEntry
import com.stepup.android.ui.screens.items.lifeMinutes
import com.stepup.android.ui.screens.items.pointsEntryOf
import com.stepup.android.ui.screens.walk.clampOrCenter
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * 2026-12-01 러닝 탭 · 신발/아이템 탭 점검에서 고친 것 — 큰 글씨에서 범위가 뒤집혀 멈추던 높이 · 트랙 이름표 자리,
 * 5판 행운 포인트를 뺀 남은 포인트, 5판 신발은 효율 포인트로 빨리 닳지 않는다(서버 0131 wear_mult = 1).
 */
class SweepFixes20261201Test {

    @Test fun `뽑기 무대 높이 — 글씨가 아주 커도 멈추지 않고 최소 높이로`() {
        assertEquals(500.dp, drawStageHeight(500.dp, 1f))
        assertEquals(420.dp, drawStageHeight(100.dp, 1f))
        assertEquals(640.dp, drawStageHeight(900.dp, 1f))
        // × 1.53 넘으면 아래 끝(420 × 2 = 840)이 위 끝(640)을 넘는다 — 예전엔 IllegalArgumentException
        assertEquals(840.dp, drawStageHeight(300.dp, 2f))
        assertEquals(840.dp, drawStageHeight(2_000.dp, 2f))
        // 작은 글씨는 1배로 본다
        assertEquals(420.dp, drawStageHeight(100.dp, 0.85f))
    }

    @Test fun `상자 카드 높이 — 글씨가 아주 커도 멈추지 않고 최소 높이로`() {
        assertEquals(380.dp, boxCardHeight(380.dp, 1f))
        assertEquals(300.dp, boxCardHeight(120.dp, 1f))
        assertEquals(460.dp, boxCardHeight(800.dp, 1f))
        assertEquals(600.dp, boxCardHeight(200.dp, 2f))
        assertEquals(600.dp, boxCardHeight(900.dp, 2f))
    }

    @Test fun `트랙 이름표 자리 — 범위가 뒤집히면 가운데`() {
        assertEquals(50f, clampOrCenter(50f, 10f, 90f), 0f)
        assertEquals(10f, clampOrCenter(-5f, 10f, 90f), 0f)
        assertEquals(90f, clampOrCenter(120f, 10f, 90f), 0f)
        // 이름표가 트랙보다 넓다(아래 끝 > 위 끝) — 예전엔 coerceIn 이 멈췄다
        assertEquals(150f, clampOrCenter(0f, 200f, 100f), 0f)
    }

    @Test fun `남은 포인트 — 5판 행운에 나눈 포인트도 뺀다`() {
        val shoe = shoe(total = 8, efficiency = 2, comfort = 1)
        assertEquals(PointsEntry.Free(5), pointsEntryOf(shoe))
        assertEquals(PointsEntry.Free(2), pointsEntryOf(shoe, luckPoints = 3))
        // 남은 것을 모두 행운에 — 알림 · 포인트 칸이 켜지지 않는다
        assertEquals(PointsEntry.Done, pointsEntryOf(shoe, luckPoints = 5))
        assertEquals(PointsEntry.Respec, pointsEntryOf(shoe(total = 8, efficiency = 2, respec = true), luckPoints = 6))
    }

    @Test fun `5판 신발은 효율 포인트로 빨리 닳지 않는다 — 서버 wear_mult 1`() {
        val shoe = shoe(total = 40, efficiency = 40, level = 10)
        val rules = ShoeRules.FALLBACK
        val plain = shoe(total = 40, level = 10)
        StatV5Live.set(null)
        try {
            assertEquals(40, shoe.wearPoints)
            val v4Minutes = lifeMinutes(shoe, 150, rules)
            StatV5Live.set(StatV5State(rule = "V5", shoes = mapOf(shoe.id to v5(shoe.id))))
            assertEquals(0, shoe.wearPoints)
            assertEquals(lifeMinutes(plain, 150, rules), lifeMinutes(shoe, 150, rules), 1e-9)
            // 꺼진 5판(V4 규칙)이면 예전 셈 그대로
            StatV5Live.set(StatV5State(rule = "V4", shoes = mapOf(shoe.id to v5(shoe.id))))
            assertEquals(40, shoe.wearPoints)
            assertEquals(v4Minutes, lifeMinutes(shoe, 150, rules), 1e-9)
        } finally {
            StatV5Live.set(null)
        }
    }

    private fun v5(id: Long) = ShoeV5(
        id = id, luck = 20.0, luckBase = 10, luckMax = 40.0, pointsLuck = 0, comfortPct = 1.0, comfortBasePct = 1.0,
        efficiencyMult = 1.0, durabilityMult = 1.0, energyMult = 1.0, damaged = false, b = 0.5, tauPoints = 10.0,
    )

    private fun shoe(
        total: Int,
        efficiency: Int = 0,
        comfort: Int = 0,
        durability: Int = 0,
        respec: Boolean = false,
        level: Int = 3,
    ): Sneaker {
        val rarity = Rarity.COMMON
        val base = 155
        val max = ShoeRules.FALLBACK.durabilityWithPoints(base, rarity.id, durability)
        return Sneaker(
            id = 7, faction = Faction.WIND, rarity = rarity, variant = 0, level = level, mintNumber = 7,
            luck = 1.0, comfort = 1.0, durability = 100, equipped = false, acquiredAt = 0L,
            server = ServerStats(
                origin = "PAID_DRAW",
                efficiencyBps = ShoeRules.FALLBACK.efficiencyWithPoints(4_000, rarity.id, efficiency),
                comfortBps = ShoeRules.FALLBACK.comfortWithPoints(2_857, rarity.id, comfort),
                durabilityPts = 100.0,
                maxLevel = 20, status = "OWNED", chainState = "APP", canWithdraw = false, upgradeCost = 0.0,
                repairCostPerPoint = 0.0, genesisNo = 0,
                durabilityNow = max, durabilityMax = max, durabilityBase = base,
                efficiencyBaseBps = 4_000, comfortBaseBps = 2_857,
                points = StatPoints(total, total - efficiency - comfort - durability, efficiency, comfort, durability, respec),
                repairCostPerUnit = 0.0105,
            ),
        )
    }
}
