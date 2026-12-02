package com.stepup.android

import com.stepup.android.data.remote.LiteCall
import com.stepup.android.data.repo.LiteDeletion
import com.stepup.android.data.repo.LiteRepository
import com.stepup.android.data.repo.PartyPhase
import com.stepup.android.domain.RunEdition
import com.stepup.android.domain.lite.Edition
import com.stepup.android.domain.lite.EditionGate
import com.stepup.android.domain.lite.LiteFlashRefusal
import com.stepup.android.domain.lite.LiteMe
import com.stepup.android.domain.lite.LiteVoidReason
import com.stepup.android.service.WalkSessionState
import com.stepup.android.ui.lite.LiteSwitch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/** 라이트 점검 고침(2026-12-01) — 판에 따른 프로 뒤 일 · 판 바꾸기 막기 · 프로 화면의 라이트 러닝 · 서버 까닭 글 · 라이트 계정만 지우기 */
class LiteAuditFixTest {

    @Test
    fun `프로 경제 동기화는 프로 판에서만 — 라이트 판이면 부르지 않는다`() = runBlocking {
        var synced = 0
        assertFalse(EditionGate.ifPro({ Edition.LITE }) { synced++ })
        assertEquals(0, synced)
        assertTrue(EditionGate.ifPro({ Edition.PRO }) { synced++ })
        assertEquals(1, synced)
        // 판을 읽지 못하면 지금까지의 앱(프로)으로 본다
        assertTrue(EditionGate.proWork { throw IllegalStateException("prefs") })
        assertFalse(EditionGate.proWork { Edition.LITE })
    }

    @Test
    fun `판 바꾸기는 달리는 중 · 함께 뛰기 출발 뒤에만 막는다 — 출발 전 대기실은 나온 뒤 바꾼다`() {
        assertTrue(LiteSwitch.blocked(runActive = true, partyPhase = PartyPhase.IDLE))
        assertTrue(LiteSwitch.blocked(runActive = false, partyPhase = PartyPhase.COUNTDOWN))
        assertTrue(LiteSwitch.blocked(runActive = false, partyPhase = PartyPhase.RUNNING))
        assertFalse(LiteSwitch.blocked(runActive = false, partyPhase = PartyPhase.LOBBY))
        assertFalse(LiteSwitch.blocked(runActive = false, partyPhase = PartyPhase.IDLE))
        assertFalse(LiteSwitch.blocked(runActive = false, partyPhase = PartyPhase.FINISHED))
    }

    @Test
    fun `프로 러닝 화면은 라이트 러닝 · 라이트 결과를 빈 상태로 본다`() {
        val liteRunning = WalkSessionState(isActive = true, steps = 1200, edition = RunEdition.LITE)
        assertSame(WalkSessionState.PRO_IDLE, liteRunning.proView())
        val liteResult = WalkSessionState(lastRewardPoints = 0.0, lastStartedAt = 1L, lastEdition = RunEdition.LITE)
        assertSame(WalkSessionState.PRO_IDLE, liteResult.proView())
        assertNull(liteResult.proView().lastRewardPoints)
        val proRunning = WalkSessionState(isActive = true, steps = 900)
        assertSame(proRunning, proRunning.proView())
        val proResult = WalkSessionState(lastRewardPoints = 3.2, lastStartedAt = 2L)
        assertSame(proResult, proResult.proView())
    }

    @Test
    fun `서버 0135 의 무효 까닭은 모두 아는 글 — 모르는 글은 일반 글로`() {
        val sql = migration("0135_lite.sql")
        val sentences = Regex("v_reason := '([^']+)'").findAll(sql).map { it.groupValues[1] }.toSet()
        assertTrue("0135 에서 까닭 글을 찾지 못했다", sentences.size >= 8)
        val unknown = sentences.filter { LiteVoidReason.of(it) == null }
        assertTrue("앱이 모르는 서버 까닭: $unknown", unknown.isEmpty())
        // 앱이 아는 글이 서버에서 사라졌으면 함께 고친다(옛 글을 들고 있지 않게)
        val stale = LiteVoidReason.serverSentences - sentences
        assertTrue("서버에 없는 까닭 글: $stale", stale.isEmpty())
        assertEquals(LiteVoidReason.Kind.SPEED, LiteVoidReason.of(" 속도가 너무 빠른 구간이 있었어요 "))
        assertEquals(LiteVoidReason.Kind.OVERLAP, LiteVoidReason.of("같은 시간에 올린 다른 러닝이 있어요"))
        assertNull(LiteVoidReason.of("run_invalid"))
        assertNull(LiteVoidReason.of(""))
        assertNull(LiteVoidReason.of(null))
    }

    @Test
    fun `번개 거절 글은 종류로만 — 서버 글을 그대로 보이지 않는다`() {
        assertEquals(LiteFlashRefusal.FULL, LiteFlashRefusal.of("정원이 찼습니다 (10명)"))
        assertEquals(LiteFlashRefusal.PAST, LiteFlashRefusal.of("이미 지난 모임입니다"))
        assertEquals(LiteFlashRefusal.GONE, LiteFlashRefusal.of("번개러닝 글을 찾을 수 없습니다"))
        assertEquals(LiteFlashRefusal.TOO_OFTEN, LiteFlashRefusal.of("글을 너무 자주 쓰고 있습니다. 잠시 뒤에 다시 써 주세요"))
        assertEquals(LiteFlashRefusal.OTHER, LiteFlashRefusal.of("request_used"))
        assertEquals(LiteFlashRefusal.OTHER, LiteFlashRefusal.of(null))
    }

    @Test
    fun `라이트 계정만 지우면 이 폰의 라이트 값 · 러닝 줄도 지우고 다음에 새로 가입한다`() = runBlocking {
        var joins = 0
        var deletes = 0
        val forgotten = mutableListOf<String>()
        var answer: LiteCall<Unit> = LiteCall.Failed
        val repo = LiteRepository(
            join = { joins++; LiteCall.Ok(LiteMe(joined = true, points = 40)) },
            fetchMe = { LiteCall.Ok(LiteMe(joined = true, points = 40)) },
            fetchRuns = { _, _ -> LiteCall.Ok(emptyList()) },
            fetchRun = { LiteCall.Failed },
            owner = { "account:u1" },
            delete = { deletes++; answer },
            forgetLocalRuns = { forgotten += it },
        )
        assertEquals(40L, repo.ensureJoined()?.points)
        // 못 지웠으면 이 폰의 값은 그대로
        assertEquals(LiteDeletion.Failed, repo.deleteAccount())
        assertEquals(40L, repo.me.value?.points)
        assertTrue(forgotten.isEmpty())
        answer = LiteCall.Ok(Unit)
        assertEquals(LiteDeletion.Deleted, repo.deleteAccount())
        assertNull(repo.me.value)
        assertEquals(listOf("account:u1"), forgotten)
        assertEquals(2, deletes)
        // 다음에 읽으면 lite_join 부터(새 라이트 계정)
        repo.refresh()
        assertEquals(2, joins)
    }

    @Test
    fun `로그인 전이면 지우기를 보내지 않는다`() = runBlocking {
        var deletes = 0
        val repo = LiteRepository(
            join = { LiteCall.Failed },
            fetchMe = { LiteCall.Failed },
            fetchRuns = { _, _ -> LiteCall.Failed },
            fetchRun = { LiteCall.Failed },
            owner = { "guest" },
            delete = { deletes++; LiteCall.Ok(Unit) },
        )
        assertEquals(LiteDeletion.SignIn, repo.deleteAccount())
        assertEquals(0, deletes)
    }

    private fun migration(name: String): String {
        val dir = listOf(java.io.File("../supabase/migrations"), java.io.File("supabase/migrations")).first { it.isDirectory }
        return java.io.File(dir, name).readText()
    }
}
