package com.stepup.android.ui.screens.walk

import androidx.compose.animation.core.CubicBezierEasing

/*
 * 자유러닝 시작 시퀀스의 시간표(2026-10-17 전달본 — docs/redesign/free-run-start-2026-10-17, motion-spec.json).
 *
 * 3 → 2 → 1 → 0 → StepUP! → 지도가 펼쳐짐. t=0 은 "출발"을 누르고 숫자 3 이 보인 순간이다.
 * 2026-12-02 그림은 스댕이 판(안 C — 밤 트랙 출발선의 스댕이 · 숫자 풍선 · StepUP! 꽃가루 · 지도가 위에서 덮으며 달려 나감).
 * 시각표는 예전 그대로이고, 화면은 이 값을 그리기만 한다 — 시각(ms)을 넣으면 풍선 · 로고 · 스댕이 · 펼침의 모습이 나온다(FreeRunStartMotionTest).
 */
object FreeRunStartMotion {
    /** 숫자 3 · 2 · 1 · 0 이 나오는 시각 */
    const val STEP_MS = 1_000L
    const val ZERO_AT = 3_000L

    /** 0 을 보인 뒤 180ms — 숫자 · 원호 퇴장과 StepUP! 진입을 같은 시작점에서 */
    const val LAUNCH_AT = 3_180L
    const val LAUNCH_MS = 300L

    /** 로고가 자리 잡고 280ms 읽을 틈 — 그다음 지도 펼침(러닝 기록 시작) */
    const val LAUNCH_TOTAL_MS = 580L
    const val REVEAL_AT = LAUNCH_AT + LAUNCH_TOTAL_MS

    /**
     * 기록은 "출발"을 누른 순간(t = 0) 켜고, 연출은 처음부터 3 · 2 · 1 · 0 → StepUP! → 지도 펼침을 다 보인다(2026-12-01 사용자 —
     * 2026-11-26 에 3 · 2 · 1 을 뺀 것은 오해였다: 연출은 보여야 하고 기록만 먼저 돈다). 연출은 그림일 뿐이라 화면을 꺼도 기록은 이어진다.
     * 연출 도중 앱을 떠났다 돌아오면 숫자를 다시 세지 않고 StepUP! 부터 잇는다([afterAway]) — 그동안 시계는 이미 흐르고 있었다.
     */
    const val RECORD_AT = 0L

    /** 연출 도중 앱이 뒤로 갔다 돌아왔다 — 숫자를 이어 세지 않고 StepUP! 자리부터(이미 지났으면 그대로) */
    fun afterAway(t: Long): Long = maxOf(t, LAUNCH_AT)

    /** 숫자 풍선이 톡 부풀어 나오는 길이 — 작게 시작해 살짝 넘쳤다가 제 크기 */
    const val BALLOON_ENTER_MS = 300L

    /** 풍선이 둥실 흔들리는 한 번의 길이 · 위아래 폭(dp) · 기울기(도) */
    const val BALLOON_BOB_MS = 1_500L
    const val BALLOON_BOB_DP = 6f
    const val BALLOON_SWAY_DEG = 3f

    /** StepUP! 꽃가루 — 풍선이 터진 자리에서 퍼져 떨어진다 */
    const val CONFETTI_MS = 1_100L

    /** 지도 펼침 — 선행 색면 · 강조 색면 · 러닝 화면(지연 · 길이), 로고는 120ms 남았다가 300ms 동안 빠진다 */
    const val LEAD_DELAY = 0L
    const val LEAD_MS = 500L
    const val ACCENT_DELAY = 35L
    const val ACCENT_MS = 540L
    const val SCREEN_DELAY = 70L
    const val SCREEN_MS = 580L
    const val WORDMARK_EXIT_DELAY = 120L
    const val WORDMARK_EXIT_MS = 300L
    const val REVEAL_MS = 650L

    /** 모션 감소 — 회전 · 이동 · 확대 없이 같은 시작점에서 200ms 페이드 */
    const val REDUCED_FADE_MS = 200L

    /** 기록 시작을 요청하고 이만큼 지나도 러닝이 시작되지 않으면 연출을 거둔다(실패한 러닝을 시작한 것처럼 보이지 않게) */
    const val START_TIMEOUT_MS = 5_000L

    /** 한 프레임에 나아가는 시간의 상한 — 멈췄다 돌아온 첫 프레임에 시퀀스를 건너뛰지 않게 */
    const val MAX_FRAME_MS = 100L

    /** 숫자 · 로고가 들어오고 나가는 곡선 cubic-bezier(.23,1,.32,1) */
    val ExitEnter = CubicBezierEasing(0.23f, 1f, 0.32f, 1f)

    /** 지도 펼침 곡선 cubic-bezier(.77,0,.175,1) */
    val Reveal = CubicBezierEasing(0.77f, 0f, 0.175f, 1f)

    /** 화면 하나의 모습 — 투명도 · 이동(dp) · 배율 · 기울기(도) */
    data class Look(val alpha: Float = 1f, val dx: Float = 0f, val dy: Float = 0f, val scale: Float = 1f, val tilt: Float = 0f) {
        companion object {
            val Shown = Look()
            val Hidden = Look(alpha = 0f)
        }
    }

    /** t(ms)에 보일 숫자 — 3 · 2 · 1 · 0 */
    fun digitAt(t: Long): Int = when {
        t < STEP_MS -> 3
        t < 2 * STEP_MS -> 2
        t < ZERO_AT -> 1
        else -> 0
    }

    /** 지금 숫자가 나온 시각 */
    fun digitOnset(t: Long): Long = when {
        t < STEP_MS -> 0L
        t < 2 * STEP_MS -> STEP_MS
        t < ZERO_AT -> 2 * STEP_MS
        else -> ZERO_AT
    }

    /**
     * 숫자 풍선 — 숫자가 바뀔 때마다 새 풍선이 톡 부풀어 나오고(투명도 .4→1 · 배율 .55→1.08→1), 늘 둥실 흔들린다.
     * 모션 감소면 그대로(흔들림 · 부풂 없음).
     */
    fun balloon(t: Long, reduced: Boolean): Look {
        if (reduced) return Look.Shown
        val since = t - digitOnset(t)
        val p = fraction(since, BALLOON_ENTER_MS)
        val scale = if (p < 0.6f) {
            lerp(0.55f, 1.08f, ExitEnter.transform(p / 0.6f))
        } else {
            lerp(1.08f, 1f, (p - 0.6f) / 0.4f)
        }
        val alpha = lerp(0.4f, 1f, (p / 0.4f).coerceAtMost(1f))
        val phase = 2.0 * kotlin.math.PI * (t.coerceAtLeast(0L) % BALLOON_BOB_MS) / BALLOON_BOB_MS
        return Look(
            alpha = alpha,
            dy = -BALLOON_BOB_DP * kotlin.math.sin(phase).toFloat(),
            scale = scale,
            tilt = BALLOON_SWAY_DEG * kotlin.math.cos(phase).toFloat(),
        )
    }

    /**
     * 풍선이 터지며 빠진다 — [sinceLaunch] 는 LAUNCH_AT 부터(음수면 아직 그대로). StepUP! 진입과 같은 시작점이라 둘 다 없는 프레임이 없다.
     * 300ms 동안 부풀며(1→1.3) 사라진다. 모션 감소면 200ms 투명도만.
     */
    fun countExit(sinceLaunch: Long, reduced: Boolean): Look {
        if (sinceLaunch < 0) return Look.Shown
        if (reduced) return Look(alpha = 1f - fraction(sinceLaunch, REDUCED_FADE_MS))
        val p = ExitEnter.transform(fraction(sinceLaunch, LAUNCH_MS))
        return Look(alpha = 1f - p, scale = lerp(1f, 1.3f, p))
    }

    /** 꽃가루의 진행(0..1, 없으면 null) — 풍선이 터진 때(LAUNCH_AT)부터 [CONFETTI_MS]. 모션 감소면 없다 */
    fun confetti(t: Long, reduced: Boolean): Float? {
        if (reduced || t < LAUNCH_AT) return null
        val since = t - LAUNCH_AT
        if (since >= CONFETTI_MS) return null
        return fraction(since, CONFETTI_MS)
    }

    /**
     * StepUP! 진입 — 숫자 퇴장과 같은 시작점. 0: 투명 · 왼쪽 18 · .96 → 72%: 보임 · 오른쪽 3 · 1.025 → 끝: 제자리.
     * 곡선은 전체 진행에 한 번 걸고(키프레임 사이는 곧은 보간), 모션 감소면 200ms 투명도만.
     */
    fun wordmarkEnter(sinceLaunch: Long, reduced: Boolean): Look {
        if (sinceLaunch < 0) return Look.Hidden
        if (reduced) return Look(alpha = fraction(sinceLaunch, REDUCED_FADE_MS))
        if (sinceLaunch >= LAUNCH_MS) return Look.Shown
        val p = ExitEnter.transform(fraction(sinceLaunch, LAUNCH_MS))
        return if (p <= 0.72f) {
            val k = p / 0.72f
            Look(alpha = lerp(0f, 1f, k), dx = lerp(-18f, 3f, k), scale = lerp(0.96f, 1.025f, k))
        } else {
            val k = (p - 0.72f) / 0.28f
            Look(alpha = 1f, dx = lerp(3f, 0f, k), scale = lerp(1.025f, 1f, k))
        }
    }

    /** 지도 펼침 동안 로고 — 120ms 남았다가 300ms 동안 빠진다(투명 · 1.045 배). 모션 감소면 200ms 페이드 */
    fun wordmarkExit(sinceReveal: Long, reduced: Boolean): Look {
        if (sinceReveal < 0) return Look.Shown
        if (reduced) return Look(alpha = 1f - fraction(sinceReveal, REDUCED_FADE_MS))
        val p = ExitEnter.transform(fraction(sinceReveal - WORDMARK_EXIT_DELAY, WORDMARK_EXIT_MS))
        return Look(alpha = 1f - p, scale = lerp(1f, 1.045f, p))
    }

    /** 펼침 층 셋 — 위에서 아래로 덮는 선행 파랑 · 강조 파랑 · 러닝 화면 */
    enum class Layer(val delayMs: Long, val durationMs: Long) {
        LEAD(LEAD_DELAY, LEAD_MS),
        ACCENT(ACCENT_DELAY, ACCENT_MS),
        SCREEN(SCREEN_DELAY, SCREEN_MS),
    }

    /** 펼침 층의 진행 비율(0..1) — 같은 시작점에서 지연 · 길이만 다르다 */
    fun revealFraction(layer: Layer, sinceReveal: Long): Float =
        Reveal.transform(fraction(sinceReveal - layer.delayMs, layer.durationMs))

    /** 펼침이 끝나는 길이 — 모션 감소면 200ms 교차 페이드 */
    fun revealDuration(reduced: Boolean): Long = if (reduced) REDUCED_FADE_MS else REVEAL_MS

    /** 펼침 경계의 기울기 — 왼쪽이 오른쪽보다 화면 높이의 이만큼 낮다(지도가 비스듬히 내려 덮는다) */
    const val WIPE_SLANT = 0.12f

    /**
     * 진행 [fraction] 일 때 가로 [x] 에서 펼침 경계의 세로 자리(px) — 이보다 위는 덮였다. 0 이면 어디도 덮지 않고(화면 위 0 이하),
     * 1 이면 화면 아래 끝까지 다 덮는다(둥근 모서리 포함 — [extra] 만큼 더).
     */
    fun wipeEdge(fraction: Float, x: Float, width: Float, height: Float, extra: Float): Float {
        val slant = height * WIPE_SLANT
        val span = height + slant + extra * 2
        val across = if (width <= 0f) 0f else (x / width).coerceIn(0f, 1f)
        return -extra + fraction * span - slant * across
    }

    // ── 스댕이(2026-12-02 안 C — 사용자 "스댕이 느낌 강하게, 새로") ──────────────────────────────────
    // 출발선에 서서 풍선 끈을 잡고, 숫자마다 살짝 콩, 0 에서 웅크렸다가 StepUP! 와 함께 높이 폴짝(신난 얼굴),
    // 펼침에서 오른쪽으로 쌩 달려 나간다. 시간표(숫자 · 로고 · 펼침 · 기록 시작)는 그대로 — 스댕이는 그 위에 얹기만 한다.

    /** 숫자마다 콩 — 공중 [PUP_AIR_MS] 뒤 [PUP_LAND_MS] 동안 납작. 높이는 스댕이 키의 몫 */
    const val PUP_AIR_MS = 320L
    const val PUP_LAND_MS = 120L
    const val PUP_HOP = 0.08f

    /** StepUP! 폴짝 — 공중 [PUP_JUMP_MS] 동안 스댕이 키의 [PUP_JUMP] 만큼 떴다가 출발선에 내려앉는다(펼침 전에) */
    const val PUP_JUMP_MS = 450L
    const val PUP_JUMP = 0.62f

    /** 펼침에서 달려 나가기 — 웅크림 뒤 [PUP_DASH_MS] 동안 오른쪽 화면 밖으로 */
    const val PUP_DASH_CROUCH_MS = 90L
    const val PUP_DASH_MS = 380L

    /** Lottie 두 동작의 길이 — idle_loop 96프레임 · touch 90프레임(30fps) */
    const val PUP_IDLE_MS = 3_200L
    const val PUP_TOUCH_MS = 3_000L

    /** 모션 감소의 멈춘 그림 — 가만히(idle 첫 프레임) · 신난 얼굴(touch 30/90 — 눈 감고 웃음) */
    const val PUP_IDLE_STILL = 0f
    const val PUP_TOUCH_STILL = 1f / 3f

    /** 신난 동작은 12/90 프레임부터 — 처음 몇 프레임은 아직 무표정이라 폴짝과 함께 바로 웃게 */
    const val PUP_TOUCH_FROM = 12f / 90f

    private fun touchFrame(sinceLaunch: Long): Float =
        (PUP_TOUCH_FROM + sinceLaunch.coerceAtLeast(0L).toFloat() / PUP_TOUCH_MS).coerceAtMost(1f)

    /**
     * 스댕이의 모습 — [hop] 출발선에서 뜬 높이(스댕이 키의 몫) · [dash] 오른쪽 화면 밖으로 달려 나간 몫(0..1) ·
     * 가로 · 세로 배율(쪼그림 · 늘어남) · [tilt] 기울기(도) · [happy] 신난 동작(touch)인지 · [frame] 그 동작의 진행(0..1).
     */
    data class Pup(
        val alpha: Float = 1f,
        val hop: Float = 0f,
        val dash: Float = 0f,
        val scaleX: Float = 1f,
        val scaleY: Float = 1f,
        val tilt: Float = 0f,
        val happy: Boolean = false,
        val frame: Float = 0f,
    )

    /**
     * t(ms, 3 이 보인 때부터) · [sinceReveal](펼침부터, 아직이면 null)에 스댕이 모습. 모션 감소면 뛰지 않고 제자리의 멈춘 그림 —
     * 숫자 동안은 가만히, StepUP! 부터는 신난 얼굴(같은 시작점에서 바뀐다), 펼침에서는 판과 함께 흐려진다.
     */
    fun pup(t: Long, sinceReveal: Long?, reduced: Boolean): Pup {
        if (reduced) {
            return if (t >= LAUNCH_AT) Pup(happy = true, frame = PUP_TOUCH_STILL) else Pup(frame = PUP_IDLE_STILL)
        }
        if (sinceReveal != null) return pupDash(t, sinceReveal)
        if (t >= LAUNCH_AT) return pupJump(t - LAUNCH_AT)
        val idle = fraction(t.coerceAtLeast(0L) % PUP_IDLE_MS, PUP_IDLE_MS)
        if (t < 0) return Pup(frame = idle)
        // 0 — 폴짝 전에 웅크린다(180ms)
        if (t >= ZERO_AT) {
            val k = ExitEnter.transform(fraction(t - ZERO_AT, LAUNCH_AT - ZERO_AT))
            return Pup(scaleX = lerp(1f, 1.1f, k), scaleY = lerp(1f, 0.88f, k), frame = idle)
        }
        return pupHop(t - digitOnset(t)).copy(frame = idle)
    }

    /** 숫자 하나에 한 번 — 포물선으로 살짝 떴다가 내려앉아 납작해진 뒤 제 모양 */
    private fun pupHop(s: Long): Pup {
        if (s >= PUP_AIR_MS + PUP_LAND_MS) return Pup()
        if (s >= PUP_AIR_MS) {
            val squash = kotlin.math.sin(fraction(s - PUP_AIR_MS, PUP_LAND_MS) * kotlin.math.PI).toFloat()
            return Pup(scaleX = 1f + 0.08f * squash, scaleY = 1f - 0.08f * squash)
        }
        val p = fraction(s, PUP_AIR_MS)
        val stretch = if (p < 0.2f) p / 0.2f else 1f - (p - 0.2f) / 0.8f
        return Pup(hop = PUP_HOP * 4f * p * (1f - p), scaleX = 1f - 0.05f * stretch, scaleY = 1f + 0.07f * stretch)
    }

    /** StepUP! — 웅크린 데서 높이 폴짝(늘어나며 살짝 기울고, 신난 얼굴), 출발선에 내려앉아 납작 */
    private fun pupJump(s: Long): Pup {
        val frame = touchFrame(s)
        if (s >= PUP_JUMP_MS) {
            val squash = kotlin.math.sin(fraction(s - PUP_JUMP_MS, PUP_LAND_MS) * kotlin.math.PI).toFloat()
            return Pup(scaleX = 1f + 0.12f * squash, scaleY = 1f - 0.12f * squash, happy = true, frame = frame)
        }
        val p = fraction(s, PUP_JUMP_MS)
        val stretch = 1f - p
        return Pup(
            hop = PUP_JUMP * 4f * p * (1f - p),
            scaleX = lerp(0.9f, 1f, p),
            scaleY = lerp(1.14f, 1f, p),
            tilt = 7f * stretch * kotlin.math.sin(p * kotlin.math.PI).toFloat(),
            happy = true,
            frame = frame,
        )
    }

    /** 펼침 — 살짝 웅크렸다가 오른쪽으로 쌩. 길게 늘어나며 앞으로 기울고 반쯤 가서 흐려진다 */
    private fun pupDash(t: Long, s: Long): Pup {
        val frame = touchFrame(t - LAUNCH_AT)
        if (s < PUP_DASH_CROUCH_MS) {
            val k = fraction(s, PUP_DASH_CROUCH_MS)
            return Pup(scaleX = lerp(1f, 1.1f, k), scaleY = lerp(1f, 0.9f, k), happy = true, frame = frame)
        }
        val p = fraction(s - PUP_DASH_CROUCH_MS, PUP_DASH_MS)
        return Pup(
            alpha = 1f - fraction(s - PUP_DASH_CROUCH_MS - PUP_DASH_MS / 2, PUP_DASH_MS / 2),
            dash = Reveal.transform(p),
            scaleX = lerp(1.1f, 1.2f, p), scaleY = lerp(0.9f, 0.94f, p), tilt = lerp(0f, 10f, p),
            happy = true, frame = frame,
        )
    }

    private fun fraction(elapsed: Long, duration: Long): Float =
        if (duration <= 0L) 1f else (elapsed.toFloat() / duration).coerceIn(0f, 1f)

    /** 끝점은 정확히 — 진행이 다 차면 목표값 그대로(부동소수 오차로 1.0000001 배가 되지 않게) */
    private fun lerp(from: Float, to: Float, p: Float): Float = when {
        p <= 0f -> from
        p >= 1f -> to
        else -> from + (to - from) * p
    }
}
