package com.stepup.watchlink

/**
 * 폰 앱 ↔ 갤럭시 워치 앱(Wear OS) 약속 — 두 앱이 이 파일 하나를 같이 컴파일한다(app · wear 의 sourceSets).
 *
 * 폰이 지금 러닝 상태를 데이터 항목 [RUN_PATH] 에 적고, 워치는 그것을 그린다. 워치는 메시지 [CMD_PREFIX] + 명령으로
 * 폰 러닝을 멈추고 · 다시 달리고 · 끝낸다. 러닝 기록 · 보상 셈은 모두 폰이 한다(워치는 숫자를 지어내지 않는다).
 * 칸을 더할 때는 뒤에만 더한다 — 예전 판 워치 · 폰이 모르는 칸은 건너뛴다.
 */
object WatchLink {
    const val RUN_PATH = "/stepup/run"
    const val CMD_PREFIX = "/stepup/cmd/"
    const val CMD_PAUSE = "${CMD_PREFIX}$PAUSE"
    const val CMD_RESUME = "${CMD_PREFIX}$RESUME"
    const val CMD_STOP = "${CMD_PREFIX}$STOP"

    /** 명령 이름 — 갤럭시 워치는 [CMD_PREFIX] 뒤에, 가민 워치는 이 글 그대로 보낸다 */
    const val PAUSE = "pause"
    const val RESUME = "resume"
    const val STOP = "stop"

    /** 가민 워치 앱이 켜질 때 보낸다 — 폰은 바로 지금 러닝을 답한다 */
    const val HELLO = "hello"

    /** 가민 워치 앱(garmin/manifest.xml 의 id)과 같아야 한다 */
    const val GARMIN_APP_ID = "458949fcbf5748baac1bb3386764f2f8"

    /** 워치의 정지는 길게 눌러야 한다(폰 자유 러닝과 같은 1초) */
    const val STOP_HOLD_MS = 1_000L
}

/** 러닝 상태 — 폰이 보내는 그대로. 거리 · 페이스는 폰 잠금화면 알림과 같은 값이다. */
data class WatchRun(
    /** 폰이 이 값을 만든 시각(ms) — 워치는 여기서부터 시간을 스스로 흘린다 */
    val at: Long = 0,
    val active: Boolean = false,
    val paused: Boolean = false,
    /** 끝낸 뒤 폰이 기록을 저장하는 중 */
    val saving: Boolean = false,
    val elapsedSec: Long = 0,
    val km: String = "0.00",
    /** 1km 당 분'초" — 아직 모르면 빈 글 */
    val pace: String = "",
    val runSteps: Int = 0,
    val todaySteps: Int = 0,
    /** 크루 · 번개 러닝(혼자가 아님) — 워치는 정지 버튼을 숨기고 폰에서 끝내게 한다 */
    val group: Boolean = false,
) {
    /** 지금 보일 달린 시간(초) — 달리는 중이면 마지막으로 받은 뒤 흐른 시간을 더한다 */
    fun elapsedAt(now: Long): Long =
        if (active && !paused && !saving && at > 0) elapsedSec + ((now - at).coerceIn(0, MAX_DRIFT_MS) / 1000)
        else elapsedSec

    fun encode(): ByteArray = listOf(
        "v" to VERSION.toString(),
        "at" to at.toString(),
        "a" to flag(active),
        "p" to flag(paused),
        "s" to flag(saving),
        "e" to elapsedSec.toString(),
        "km" to km,
        "pc" to pace,
        "rs" to runSteps.toString(),
        "ts" to todaySteps.toString(),
        "g" to flag(group),
    ).joinToString("\n") { (k, v) -> "$k=${v.replace("\n", " ")}" }.toByteArray(Charsets.UTF_8)

    /** 가민 워치로 보내는 모양 — 칸 이름은 [encode] 와 같다(가민 SDK 가 Dictionary 로 바꿔 보낸다) */
    fun toMap(): Map<String, Any> = mapOf(
        "v" to VERSION,
        "a" to active,
        "p" to paused,
        "s" to saving,
        "e" to elapsedSec.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(),
        "km" to km,
        "pc" to pace,
        "rs" to runSteps,
        "ts" to todaySteps,
        "g" to group,
    )

    companion object {
        const val VERSION = 1

        /** 폰 소식이 끊겨도 시간을 이만큼까지만 스스로 흘린다 — 그 뒤는 멈춘 채 보인다 */
        const val MAX_DRIFT_MS = 60_000L

        private fun flag(b: Boolean) = if (b) "1" else "0"

        fun decode(bytes: ByteArray?): WatchRun? {
            if (bytes == null || bytes.isEmpty()) return null
            val m = runCatching { String(bytes, Charsets.UTF_8) }.getOrNull()
                ?.lineSequence()
                ?.mapNotNull { line -> line.indexOf('=').takeIf { it > 0 }?.let { line.substring(0, it) to line.substring(it + 1) } }
                ?.toMap() ?: return null
            if (m["v"] == null) return null
            return WatchRun(
                at = m["at"]?.toLongOrNull() ?: 0,
                active = m["a"] == "1",
                paused = m["p"] == "1",
                saving = m["s"] == "1",
                elapsedSec = m["e"]?.toLongOrNull()?.coerceAtLeast(0) ?: 0,
                km = m["km"].orEmpty().ifEmpty { "0.00" },
                pace = m["pc"].orEmpty(),
                runSteps = m["rs"]?.toIntOrNull()?.coerceAtLeast(0) ?: 0,
                todaySteps = m["ts"]?.toIntOrNull()?.coerceAtLeast(0) ?: 0,
                group = m["g"] == "1",
            )
        }
    }
}
