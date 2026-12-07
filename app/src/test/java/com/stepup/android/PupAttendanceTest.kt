package com.stepup.android

import com.stepup.android.data.remote.PupApi
import com.stepup.android.data.remote.PupCall
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.domain.ItemKind
import com.stepup.android.domain.PupAction
import com.stepup.android.domain.PupFed
import com.stepup.android.domain.PupFeed
import com.stepup.android.domain.PupRewardKind
import com.stepup.android.domain.PupState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 스댕이 키우기 = 출석(서버 0129) — 서버 답을 그대로 읽는다(아래 글은 서버 검사가 실제로 돌려준 값) */
class PupAttendanceTest {

    private val rewards = """[{"at": 1, "got": false, "stage": 1, "reward": null}, {"at": 3, "got": true, "stage": 2, "reward": "ITEM:ENERGY_DRINK"},
        {"at": 7, "got": false, "stage": 3, "reward": "BOX:FREE"}, {"at": 12, "got": false, "stage": 4, "reward": "ITEM:DURABILITY_RESET"},
        {"at": 18, "got": false, "stage": 5, "reward": "BOX:FREE"}, {"at": 24, "got": false, "stage": 6, "reward": "ITEM:RUN_BOOSTER"},
        {"at": 30, "got": false, "stage": 7, "reward": "BOX:GIFT"}]"""

    private fun state(extra: String) = """{"on": true, "day": "2026-11-28", "season": 1, "stages": [1, 3, 7, 12, 18, 24, 30],
        "rewards": $rewards, "seasons_done": 0, "account_new": false, $extra}"""

    @Test fun `처음 — 알 · 밥 주기`() {
        val s = PupState.parse(state(""""grown": false, "stage": 0, "points": 0, "next_at": 1, "goal_met": false, "fed_today": false,
            "snack_ready": false, "snack_today": false"""))!!
        assertTrue(s.on)
        assertEquals(0, s.stage)
        assertEquals(1, s.toNext)
        assertEquals(PupAction.Meal, s.action)
        assertEquals(7, s.lastStage)
        assertEquals(7, s.rewards.size)
        assertNull(s.rewards[0].kind)
        assertEquals(PupRewardKind.Item(ItemKind.ENERGY_DRINK), s.rewards[1].kind)
        assertEquals(PupRewardKind.Box(gift = true), s.rewards[6].kind)
        assertTrue(s.rewards[1].got)
    }

    @Test fun `밥을 줬고 목표 전이면 간식을 기다린다 · 목표를 채우면 간식`() {
        val wait = PupState.parse(state(""""grown": false, "stage": 1, "points": 1, "next_at": 3, "goal_met": false, "fed_today": true,
            "snack_ready": false, "snack_today": false"""))!!
        assertEquals(PupAction.WaitGoal, wait.action)
        assertEquals(2, wait.toNext)
        assertEquals(0f, wait.stageFraction, 0.001f)
        val ready = wait.copy(goalMet = true, snackReady = true)
        assertEquals(PupAction.Snack, ready.action)
        val done = ready.copy(snackReady = false, snackToday = true, points = 2)
        assertEquals(PupAction.DoneToday, done.action)
        assertEquals(0.5f, done.stageFraction, 0.001f)
    }

    @Test fun `다 키우면 내일 새 스댕이`() {
        val s = PupState.parse(state(""""grown": true, "stage": 7, "points": 30, "next_at": null, "goal_met": true, "fed_today": true,
            "snack_ready": false, "snack_today": false"""))!!
        assertEquals(PupAction.Grown, s.action)
        assertNull(s.toNext)
        assertEquals(1f, s.stageFraction, 0.001f)
    }

    @Test fun `꺼졌으면 곧 열려요`() {
        assertEquals(PupAction.Closed, PupState.parse("""{"on": false}""")!!.action)
        assertFalse(PupState.OFF.on)
    }

    @Test fun `밥 주기 답 — 단계가 오르고 받은 보상`() {
        val f = PupFeed.parse(state(""""fed": "MEAL", "grown": false, "stage": 3, "points": 7, "next_at": 12, "goal_met": true,
            "completed": false, "fed_today": true, "new_rewards": [{"stage": 3, "reward": "BOX:FREE"}], "snack_ready": true,
            "snack_today": false, "stage_before": 2"""))!!
        assertEquals(PupFed.Meal, f.fed)
        assertTrue(f.stageUp)
        assertFalse(f.completed)
        assertEquals(listOf(PupRewardKind.Box(gift = false)), f.newRewards.map { it.kind })
        assertEquals(PupAction.Snack, f.state.action)
    }

    @Test fun `줄 것이 없으면 fed 는 null · 까닭`() {
        val f = PupFeed.parse(state(""""fed": null, "reason": "goal", "grown": false, "stage": 1, "points": 1, "next_at": 3,
            "goal_met": false, "fed_today": true, "new_rewards": [], "snack_ready": false, "snack_today": false"""))!!
        assertNull(f.fed)
        assertEquals("goal", f.reason)
        assertFalse(f.stageUp)
    }

    @Test fun `서버에 함수가 없으면 Missing · 로그인 필요 · 깨진 글`() {
        assertEquals(PupCall.Missing, PupApi.callOf(ServerResult.Rejected("PGRST202 Could not find the function public.pup_me"), PupState::parse))
        assertEquals(PupCall.SignIn, PupApi.callOf(ServerResult.SignInRequired("jwt"), PupState::parse))
        assertEquals(PupCall.Failed, PupApi.callOf(ServerResult.Ok("not json"), PupState::parse))
        assertEquals(PupCall.Failed, PupApi.callOf(ServerResult.Retry("timeout"), PupState::parse))
    }

    @Test fun `모르는 보상 글은 없는 것으로`() {
        assertNull(PupRewardKind.of("ITEM:NOPE"))
        assertNull(PupRewardKind.of("SUP:10"))
        assertEquals(PupRewardKind.Item(ItemKind.RUN_BOOSTER), PupRewardKind.of("ITEM:RUN_BOOSTER"))
    }
}
