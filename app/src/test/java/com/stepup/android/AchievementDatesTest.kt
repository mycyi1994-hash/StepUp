package com.stepup.android

import com.stepup.android.domain.AchievementBook
import com.stepup.android.domain.AchievementCategory
import com.stepup.android.domain.AchievementMetrics
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 업적 2판(2026-12-11) — 딴 날 · 카테고리 줄 · 가장 가까운 다음 업적 · 최근 메달 */
class AchievementDatesTest {

    private val book = AchievementBook.build(AchievementMetrics(km = 102.4, sessions = 31, supEarned = 48.2))

    @Test fun `처음 세는 때는 이미 연 업적을 날짜 모름으로 적는다`() {
        val stamps = AchievementBook.stamp(book, dates = null, today = 20_000)
        assertEquals(AchievementBook.UNKNOWN_DAY, stamps["DISTANCE:4"])
        assertNull(stamps["DISTANCE:5"])
        assertTrue(stamps.values.all { it == AchievementBook.UNKNOWN_DAY })
    }

    @Test fun `그 뒤로 새로 연 업적만 오늘 날짜로`() {
        val before = AchievementBook.stamp(book, dates = null, today = 1)
        val more = AchievementBook.build(AchievementMetrics(km = 260.0, sessions = 31, supEarned = 48.2))
        val stamps = AchievementBook.stamp(more, before, today = 20_000)
        assertEquals(mapOf("DISTANCE:5" to 20_000L), stamps)
    }

    @Test fun `날짜 글자는 되읽힌다 — 적은 적이 없으면 null`() {
        val dates = mapOf("DISTANCE:4" to 20_000L, "STEPS:0" to 0L)
        assertEquals(dates, AchievementBook.decodeDates(AchievementBook.encodeDates(dates)))
        assertNull(AchievementBook.decodeDates(null))
        assertEquals(emptyMap<String, Long>(), AchievementBook.decodeDates(""))
    }

    @Test fun `카테고리 줄 — 딴 마지막 단계와 다음 단계`() {
        val distance = AchievementBook.tracks(book).first { it.category == AchievementCategory.DISTANCE }
        assertEquals(4, distance.reached?.tier)
        assertEquals(5, distance.next?.tier)
        assertEquals(5, distance.unlockedCount)
        assertEquals(102.4 / 250.0, distance.progress.toDouble(), 0.001)
    }

    @Test fun `가장 가까운 다음 업적은 진행률이 가장 높은 것`() {
        // 적립 48.2 / 50 이 가장 가깝다
        val closest = AchievementBook.closest(AchievementBook.tracks(book))
        assertEquals(AchievementCategory.SUP, closest?.category)
        assertEquals(0, closest?.tier)
    }

    @Test fun `전체 목록은 진행률 높은 순 — 다 딴 카테고리는 맨 뒤`() {
        val ordered = AchievementBook.byProgress(AchievementBook.tracks(book))
        assertEquals(AchievementCategory.SUP, ordered.first().category)
        val done = AchievementBook.build(AchievementMetrics(crews = 4))
        assertEquals(AchievementCategory.CREW, AchievementBook.byProgress(AchievementBook.tracks(done)).last().category)
    }

    @Test fun `최근 메달은 날짜가 큰 것부터`() {
        val dates = mapOf("DISTANCE:4" to 20_010L, "SESSIONS:3" to 20_005L, "DISTANCE:3" to 0L)
        val recent = AchievementBook.recent(book, dates, 3)
        assertEquals(listOf("DISTANCE:4", "SESSIONS:3"), recent.take(2).map { AchievementBook.key(it) })
        assertEquals(3, recent.size)
    }
}
