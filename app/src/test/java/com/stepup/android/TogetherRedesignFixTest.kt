package com.stepup.android

import com.stepup.android.data.remote.PartyRoomRow
import com.stepup.android.data.remote.PartyStateRow
import com.stepup.android.data.remote.serverJson
import com.stepup.android.data.repo.PartyPhase
import com.stepup.android.data.repo.PartyProblem
import com.stepup.android.data.repo.PartyState
import com.stepup.android.data.repo.openRefusal
import com.stepup.android.data.repo.pollRefusal
import com.stepup.android.data.repo.readyTimedOut
import com.stepup.android.data.repo.toDomain
import com.stepup.android.ui.screens.walk.LobbyTerminal
import com.stepup.android.ui.screens.walk.lobbyTerminal
import java.time.Instant
import kotlinx.serialization.decodeFromString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 함께 뛰기 리디자인 점검(2026-12-01, 서버 0132) — 방금 빠진 표시(gone) · need_two · 출발한 바로 연 번개 · 준비 마감 화면 ·
 * 서버 시계로 남은 시간 · 오늘 출발하는 방만 "오늘 이미 함".
 */
class TogetherRedesignFixTest {

    @Test fun `방 상태 - 방금 빠졌다는 표시와 need_two 를 읽는다`() {
        val gone = serverJson.decodeFromString<PartyStateRow>(
            """{"id":7,"status":"FINISHED","server_now":"2026-12-01T08:00:00+00:00","members":[],"gone":"ready_timeout"}""",
        )
        assertEquals("ready_timeout", gone.gone)
        assertTrue(readyTimedOut(gone.gone!!))
        assertEquals(PartyProblem.LEFT_BEHIND, pollRefusal("room_started"))
        val wait = serverJson.decodeFromString<PartyStateRow>(
            """{"id":7,"status":"LOBBY","server_now":"2026-12-01T08:00:00+00:00","members":[],"need_two":true}""",
        )
        assertNull(wait.gone)
        assertTrue(wait.needTwo)
        // 예전 서버 — 칸이 없다
        val old = serverJson.decodeFromString<PartyStateRow>("""{"id":7,"status":"LOBBY","server_now":"2026-12-01T08:00:00+00:00"}""")
        assertNull(old.gone)
        assertFalse(old.needTwo)
    }

    @Test fun `출발한 바로 연 번개에 들어가면 출발함 - 내보냄이 아니다`() {
        assertEquals(PartyProblem.STARTED, openRefusal("room_started"))
        assertEquals(PartyProblem.FLASH_CLOSED, openRefusal("flash_lobby_closed"))
    }

    @Test fun `크루 랜선 방의 준비 마감은 진행자가 내보낸 것과 다른 화면`() {
        val out = PartyState(phase = PartyPhase.LOBBY, crewId = "c1", problem = PartyProblem.REMOVED)
        assertEquals(LobbyTerminal.REMOVED, lobbyTerminal(out))
        assertEquals(LobbyTerminal.READY_TIMEOUT, lobbyTerminal(out.copy(readyTimeout = true)))
    }

    @Test fun `출발까지 남은 시간은 서버 시계로 잰다`() {
        // 폰 시계가 서버보다 20초 늦다(서버 − 폰 = +20초)
        val party = PartyState(planAtLocal = 1_000_000L, clockOffsetMs = 20_000L)
        assertEquals(1_000_000L - (900_000L + 20_000L), party.msToPlan(900_000L))
        assertEquals(920_000L, party.serverNow(900_000L))
        assertEquals(-1L, PartyState().msToPlan(900_000L))
        // 번개 글의 시각을 넘겨도 같은 시계
        assertEquals(500_000L - 920_000L, party.msToPlan(900_000L, 500_000L))
    }

    @Test fun `오늘 크루 러닝을 했어도 다른 날 출발하는 방은 막지 않는다`() {
        val now = Instant.parse("2026-12-01T03:00:00Z").toEpochMilli() // 한국 12:00
        val tonight = Instant.parse("2026-12-01T12:00:00Z").toString() // 한국 21:00 — 오늘
        val saturday = Instant.parse("2026-12-05T00:00:00Z").toString() // 한국 토요일 09:00
        val lateNight = Instant.parse("2026-12-01T15:30:00Z").toString() // 한국 다음 날 00:30
        assertTrue(PartyRoomRow(id = 1L, planAt = tonight).toDomain().startsToday(now))
        assertFalse(PartyRoomRow(id = 2L, planAt = saturday).toDomain().startsToday(now))
        assertFalse(PartyRoomRow(id = 3L, planAt = lateNight).toDomain().startsToday(now))
        // 정한 시각이 없는 방은 지금 출발하는 방 — 오늘이다
        assertTrue(PartyRoomRow(id = 4L).toDomain().startsToday(now))
    }
}
