package com.stepup.android.domain.lite

/**
 * 서버가 라이트 러닝을 무효로 본 까닭(lite_record_run · lite_run 의 reason — 서버 0135, 한국어 한 문장)을 화면 글의 종류로 옮긴다
 * (2026-12-01 라이트 점검 — 서버 글을 그대로 보이면 영어 · 일본어 · 중국어 화면에도 한국어가 떴다). 프로 [com.stepup.android.domain.RunVerdictReason]
 * 과 같은 방식: 아는 글만 종류로, 모르는 글은 null(화면은 "기록을 확인할 수 없는 러닝이에요"). 까닭을 지어내지 않는다.
 * 서버 글을 바꾸면 여기도 — LiteReasonTest 가 0135 의 글을 모두 아는지 맞대어 본다.
 */
object LiteVoidReason {

    enum class Kind {
        /** 시각이 맞지 않는다 — 끝이 시작보다 앞 · 기기 시계 · 경로 시각 · 달린 시간이 러닝 시간보다 길다 */
        CLOCK,

        /** 너무 긴 러닝(6시간 넘게) */
        TOO_LONG,

        /** 라이트에 들어오기(가입) 전에 시작한 러닝 */
        BEFORE_SIGNUP,

        /** 달린 시간에 비해 걸음이 너무 많다 */
        STEPS,

        /** 평균 속도 · 빠른 구간이 사람 범위를 넘었다 */
        SPEED,

        /** 같은 시간에 이미 받은 다른 러닝이 있다 */
        OVERLAP,
    }

    /** 서버 글(supabase/migrations/0135_lite.sql lite_record_run 의 v_reason) → 종류 */
    private val KNOWN: Map<String, Kind> = mapOf(
        "끝난 시각이 시작한 시각보다 앞서 있어요" to Kind.CLOCK,
        "기기 시계가 맞지 않아 기록을 확인하지 못했어요" to Kind.CLOCK,
        "6시간이 넘는 러닝은 포인트를 받지 못해요" to Kind.TOO_LONG,
        "가입하기 전에 시작한 러닝이에요" to Kind.BEFORE_SIGNUP,
        "달린 시간이 러닝 시간보다 길게 적혀 있어요" to Kind.CLOCK,
        "달린 시간에 비해 걸음이 너무 많아요" to Kind.STEPS,
        "평균 속도가 사람이 달리는 범위를 넘었어요" to Kind.SPEED,
        "속도가 너무 빠른 구간이 있었어요" to Kind.SPEED,
        "경로의 시각이 러닝 시간과 맞지 않아요" to Kind.CLOCK,
        "같은 시간에 올린 다른 러닝이 있어요" to Kind.OVERLAP,
    )

    /** 아는 서버 글 — 검사가 0135 의 글과 맞대어 본다 */
    val serverSentences: Set<String> get() = KNOWN.keys

    /** 서버 까닭 → 종류. 비었거나 모르는 글이면 null */
    fun of(reason: String?): Kind? = reason?.trim()?.takeIf { it.isNotEmpty() }?.let { KNOWN[it] }
}

/**
 * 라이트 번개를 열거나 들어갈 때 서버가 받지 않은 까닭(join_flash · post_create · lite_flash_open 의 거절 글 — 한국어)을 화면 글의 종류로.
 * 서버 글을 그대로 보이지 않는다 — 모르는 거절은 [OTHER](화면은 일반 글).
 */
enum class LiteFlashRefusal {
    /** 정원이 찼다 */
    FULL,

    /** 모이는 시각이 지났다 */
    PAST,

    /** 글이 없어졌다(취소 · 지움) */
    GONE,

    /** 너무 자주 열었다(글쓰기 횟수) */
    TOO_OFTEN,

    OTHER;

    companion object {
        fun of(reason: String?): LiteFlashRefusal {
            val text = reason.orEmpty()
            return when {
                "정원이 찼습니다" in text -> FULL
                "이미 지난 모임" in text || "앞으로의 모임 시각" in text -> PAST
                "글을 찾을 수 없습니다" in text -> GONE
                "너무 자주" in text -> TOO_OFTEN
                else -> OTHER
            }
        }
    }
}
