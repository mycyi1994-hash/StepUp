package com.stepup.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.exp

/** 능력치 대격변(서버 0130) — my_sneakers_v5 · run_luck 읽기와 포인트 미리보기의 굽이(서버 economy.v5_curve 와 같은 식) */
class StatV5Test {
    private val body = """
        {"rule":"V5","worn_rate":0.13,"shoes":[{"id":7,"luck":39.8,"luck_base":10,"luck_max":52,"points_luck":4,
         "comfort_pct":20.52,"comfort_base_pct":5.14,"efficiency_mult":1.3956,"durability_mult":1.05,"energy_mult":1.02,
         "damaged":true,"b":0.217,"tau_points":15.4}],"luck_state":{"pity":2,"shards":3,"carry":1.5,"afterglow":false}}
    """.trimIndent()

    @Test fun `5판 상태를 읽는다`() {
        val s = StatV5State.parse(body)!!
        assertTrue(s.on)
        val shoe = s.shoe(7)!!
        assertEquals(39.8, shoe.luck, 1e-9)
        assertTrue(shoe.damaged)
        assertEquals(2, s.luck!!.pity)
    }

    @Test fun `꺼져 있으면 신발 값을 주지 않는다`() {
        val s = StatV5State.parse(body.replace("\"V5\"", "\"V4\""))!!
        assertFalse(s.on)
        assertNull(s.shoe(7))
    }

    @Test fun `굽이는 서버와 같은 식이고 한 곳에 몰수록 덜 는다`() {
        val shoe = StatV5State.parse(body)!!.shoes.getValue(7)
        assertEquals(0.0, shoe.curve(0), 0.0)
        assertEquals(1 - exp(-10 / 15.4), shoe.curve(10), 1e-9)
        // 같은 포인트면 배수는 그대로, 늘리면 커지고 한 곳에 몰수록 덜 는다
        assertEquals(shoe.efficiencyMult, shoe.efficiencyMultAt(4, 4), 1e-9)
        val first = shoe.efficiencyMultAt(0, 10) - shoe.efficiencyMultAt(0, 0)
        val next = shoe.efficiencyMultAt(0, 20) - shoe.efficiencyMultAt(0, 10)
        assertTrue(first > next)
        assertTrue(shoe.luckAt(100) <= 52.0)
    }

    @Test fun `러닝 결과 — 빈 결과는 비었다`() {
        assertTrue(RunLuckResult.parse("{}")!!.isEmpty)
        val r = RunLuckResult.parse("""{"comfort":11.5,"extra":13.1,"reward_flat_sup":1.6,"finds":[{"tier":"S","loot":"SHARD1"}],"boxes":1}""")!!
        assertFalse(r.isEmpty)
        assertEquals(1.6, r.rewardSup, 1e-9)
        assertEquals(1, r.finds.size)
    }

    @Test fun `0131 — 성장 결과 · 확률 표 · 크루 미리보기 · 병`() {
        val r = RunLuckResult.parse("""{"xp":1697,"xp_mult":3,"levels":1,"bottle":0,"limit_points":1,"extra":0}""")!!
        assertFalse(r.isEmpty)
        assertEquals(1697L, r.xp)
        assertEquals(3, r.xpMult)
        val o = LuckOdds.parse("""{"luck":35,"start":0.08,"find":0.16,"reward":0.04,"tiers":[0.63,0.29,0.08],
            "loot":{"S":{"XP300":1.0},"L":{"XP3100":0.6,"BOX":0.1}},"damage_mult":0.82,"find_daily_cap":6,
            "effects":[{"kind":"CRIT","chance":0.128,"size":6},{"kind":"LIMIT","chance":0.67,"size":1,"count":1,"cap":16}]}""")!!
        assertEquals(2, o.effects.size)
        assertEquals(16, o.effects[1].cap)
        assertEquals("XP300", o.loot.getValue("S").first().first)
        assertNull(CrewLuckPreview.parse("""{"on":false}"""))
        assertEquals(3, CrewLuckPreview.parse("""{"on":true,"people":3,"luck_sum":60,"buff_pct":5.2,"flat_max":4.1}""")!!.people)
        val st = StatV5State.parse("""{"rule":"V5","bottle_xp":5000,"shoes":[{"id":1,"points_bonus":2,"limit_need":2500000,"limit_count":1}]}""")!!
        assertEquals(5000L, st.bottleXp)
        assertEquals(2, st.shoe(1)!!.pointsBonus)
        assertEquals(2_500_000L, st.shoe(1)!!.limitNeed)
    }
}
