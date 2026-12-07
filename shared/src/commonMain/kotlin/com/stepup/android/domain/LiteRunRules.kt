package com.stepup.android.domain

import java.util.Locale
import java.util.UUID
import kotlin.math.roundToLong

/**
 * 라이트 러닝(2026-12-01)의 폰 쪽 규칙 — 포인트 셈은 서버(lite_record_run)가 한다. 폰은 올릴 러닝의 이름표와 폰이 이미 무효로 본 까닭만 정한다.
 */
object LiteRunLocal {
    /** 폰이 무효로 본 까닭(walk_sessions.uploadError) — 가짜 위치 · 걸음 흉내(테스트 도구) · 튄 구간이 많음. 결과 화면이 까닭 글을 고른다 */
    const val VOID_MOCK = "local:mock"
    const val VOID_SIMULATED = "local:simulated"
    const val VOID_CHECK = "local:check"

    /**
     * 폰이 올리지 않고 바로 받지 못함으로 적을 까닭 — 없으면 null(올린다). 라이트 서버는 가짜 위치 표시를 받지 않으므로 폰이 막는다.
     */
    fun voidCode(mockLocation: Boolean, simulated: Boolean, rewardable: Boolean): String? = when {
        mockLocation -> VOID_MOCK
        simulated -> VOID_SIMULATED
        !rewardable -> VOID_CHECK
        else -> null
    }

    /**
     * 이 러닝의 이름표(lite_record_run client_id) — 같은 계정 · 같은 시작 시각이면 늘 같은 값이라, 답을 잃고 다시 보내도 서버가 한 번만
     * 센다(같은 답을 돌려준다). 서버 칸은 1 ~ 64자 — UUID 글자(36자)로 맞춘다.
     */
    fun clientId(recordingOwner: String, startedAt: Long): String =
        UUID.nameUUIDFromBytes("stepup-lite-run:$recordingOwner:$startedAt".toByteArray(Charsets.UTF_8)).toString()
}

/** 라이트 러닝 화면의 숫자 — 시간 "18:42" · "1:02:03", 페이스 "6'09"" (km 당), 거리 "3.04" */
object LiteRunText {
    fun clock(totalSec: Long): String {
        val s = totalSec.coerceAtLeast(0)
        return if (s >= 3600) String.format(Locale.US, "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        else String.format(Locale.US, "%02d:%02d", s / 60, s % 60)
    }

    /** 페이스(1km 당) — 50m 를 넘게 달려야, 1시간/km 보다 느리면 모른다(null) */
    fun pace(km: Double, elapsedSec: Long): String? {
        if (!km.isFinite() || km < 0.05 || elapsedSec <= 0) return null
        val perKm = (elapsedSec / km).roundToLong()
        if (perKm >= 3600) return null
        return String.format(Locale.US, "%d'%02d\"", perKm / 60, perKm % 60)
    }

    fun km(km: Double): String = String.format(Locale.US, "%.2f", km.coerceAtLeast(0.0))

    /** 목표 거리 "5" · "7.5" */
    fun goal(km: Double): String =
        if (km == Math.floor(km)) String.format(Locale.US, "%d", km.toLong()) else String.format(Locale.US, "%.1f", km)

    /** 출발까지 남은 시간 "2:40" · "14:05" · "1:02:03" — 지났으면 "0:00" */
    fun countdown(leftMs: Long): String {
        val s = ((leftMs.coerceAtLeast(0) + 999) / 1000)
        return if (s >= 3600) String.format(Locale.US, "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        else String.format(Locale.US, "%d:%02d", s / 60, s % 60)
    }
}
