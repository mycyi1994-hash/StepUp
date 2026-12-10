package com.stepup.android.ui.screens.pup.sound

// 장 번호 대응(기획서 31.19 머리와 같음): 주석의 원본 5장 = 기획서 31.5, 9장 = 31.9, 13장 = 31.19, 2.x = 31.2.x, 16장 R1 = 29장 S8, 16장 W1 = 29장 S10, spec_patch = 기획서 9장과 23장
// 스댕이 효과음. SoundPool 하나, 동시 4개
// 탭 경로(play): 400ms 묶음, 2초 안 반복 -3 dB씩 최저 -9
// 클립 경로(playClip): 로티 marker, 발소리, 공 튐, 딸랑이, 쓰다듬기 사다리, 받기. 묶음과 감쇠 없이 넘겨준 값만
// 표(PupCueTable)는 docs/pup14/sound_motion/cues.json에서 만든 것. 값을 바꿀 때는 cues.json을 먼저 고침

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import kotlin.math.pow
import kotlin.random.Random

enum class PupPrio(val v: Int) { TAP(1), ACTION(2), CLAIM(3), JINGLE(4) }

class PupCue(
    val id: String,
    val res: IntArray,               // R.raw.sfx_pup_touch_1 ...
    val durMs: IntArray,             // 파일마다 길이
    val prio: PupPrio,
    val levels: IntRange = 0..7,     // 그 단계에서만 미리 올림
    val cooldownMs: Long = 400,      // 탭 경로 묶음
    val volume: Float = 1f,          // 숨소리 0.5
    val pitchJitter: Float = 0f,     // 음정 없는 소리(PupStep, PupTouchPlain)만 0.03
    val nightExempt: Boolean = false, // 밤 -6 dB를 받지 않는 소리(숨소리)
    val exclusiveMs: Int = 0         // 징글만: 시작부터 이 시간 동안 다른 소리를 버림. 0이면 파일 길이(PupGrow 600, PupLevelUp 1800, PupGraduate 2500)
)

object PupSounds {
    private lateinit var gate: PupAudioGate
    private var pool: SoundPool? = null
    private val cues = HashMap<String, PupCue>()
    private val sampleIds = HashMap<String, IntArray>()
    private val ready = HashSet<Int>()
    private val nextVar = HashMap<String, Int>()
    private val lastAt = HashMap<String, Long>()
    private val repeatDb = HashMap<String, Float>()
    private class Live(val stream: Int, val prio: PupPrio, val endAt: Long, val gain: Float)
    private val live = ArrayList<Live>()
    private var jingleUntil = 0L
    private val main = Handler(Looper.getMainLooper())

    fun init(g: PupAudioGate, table: List<PupCue>) {
        gate = g
        table.forEach { cues[it.id] = it }
        ensurePool()
    }

    /** release() 뒤 같은 객체로 돌아와도 다시 만듦 (docs 1204, 지적 6) */
    private fun ensurePool(): SoundPool = pool ?: SoundPool.Builder()
        .setMaxStreams(4)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        ).build().apply {
            setOnLoadCompleteListener { _, sampleId, status -> if (status == 0) ready += sampleId }
        }.also { pool = it }

    /** 그 단계 큐를 올림. 부르는 곳(docs 1204, 지적 6과 7):
     *  - 키우기 탭으로 바뀌는 순간(방이 그려지기 전)
     *  - 단계 오름 무대 열림 S0(새 단계). 무대가 2초 넘게 열려 있어 로드 시간이 충분함. 두 단계 한 번에 오르면 최종 단계
     *  - 무대 닫힘(onStageClose) 한 번 더(앞에서 빠진 것만 올림)
     *  졸업 징글(PupGraduate)은 Lv.6부터 미리 올림. 이미 올린 큐는 다시 올리지 않음 */
    fun preload(ctx: Context, level: Int) {
        if (!::gate.isInitialized) return
        val p = ensurePool()
        cues.values.filter { level in it.levels || (it.id == "PupGraduate" && level >= 6) }.forEach { c ->
            if (sampleIds.containsKey(c.id)) return@forEach
            sampleIds[c.id] = IntArray(c.res.size) { p.load(ctx, c.res[it], 1) }
        }
    }

    fun isReady(id: String) = sampleIds[id]?.all { it in ready } == true

    /** 탭 경로 */
    fun play(id: String, variant: Int? = null, gainDb: Float = 0f): Int {
        val c = cues[id] ?: return 0
        val now = SystemClock.uptimeMillis()
        val last = lastAt[id] ?: (Long.MIN_VALUE / 2)
        if (now - last < c.cooldownMs) return 0
        val rep = if (now - last < 2_000) maxOf((repeatDb[id] ?: 0f) - 3f, -9f) else 0f
        lastAt[id] = now
        repeatDb[id] = rep
        return start(c, variant, rep + gainDb, now)
    }

    /** 클립 경로 */
    fun playClip(id: String, gainDb: Float = 0f, variant: Int? = null): Int {
        val c = cues[id] ?: return 0
        return start(c, variant, gainDb, SystemClock.uptimeMillis())
    }

    private fun start(c: PupCue, variant: Int?, db: Float, now: Long): Int {
        if (!gate.sfxAllowed()) return 0
        val p = pool ?: return 0
        val ids = sampleIds[c.id] ?: return 0
        live.removeAll { it.endAt <= now }
        if (c.prio != PupPrio.JINGLE && now < jingleUntil) return 0          // 징글 독점 구간 안 다른 소리는 버림
        val i = variant?.coerceIn(0, ids.size - 1)
            ?: ((nextVar[c.id] ?: 0) % ids.size).also { nextVar[c.id] = it + 1 }  // 정해진 순서로 돌림
        if (ids[i] !in ready) return 0                                        // 아직 안 올라옴: 건너뜀
        if (live.size >= 4) {
            val low = live.minByOrNull { it.prio.v }!!
            if (low.prio.v > c.prio.v) return 0
            p.stop(low.stream)
            live.remove(low)
        }
        var total = db
        if (gate.otherMusic()) total -= 6f
        if (gate.night() && !c.nightExempt) total -= 6f
        val g = (c.volume * dbToGain(total)).coerceIn(0f, 1f)
        val rate = if (c.pitchJitter > 0f) 1f + (Random.nextFloat() * 2f - 1f) * c.pitchJitter else 1f
        val stream = p.play(ids[i], g, g, c.prio.v, 0, rate)
        if (stream == 0) return 0
        live += Live(stream, c.prio, now + c.durMs[i], g)
        // 독점은 끝 화음 직후까지만(파일 길이 전체를 막으면 졸업 bring f80 PupGift가 버려짐)
        if (c.prio == PupPrio.JINGLE) jingleUntil = maxOf(jingleUntil, now + (if (c.exclusiveMs > 0) c.exclusiveMs else c.durMs[i]))
        return stream
    }

    /** 동작 B가 시작되면 앞 동작 소리를 120ms에 걸쳐 줄이고 멈춤 */
    fun fadeOutActions(ms: Long = 120) {
        val p = pool ?: return
        val targets = live.filter { it.prio == PupPrio.ACTION }
        live.removeAll(targets.toSet())
        val steps = 6
        for (k in 1..steps) main.postDelayed({
            val v = 1f - k / steps.toFloat()
            targets.forEach { if (k == steps) p.stop(it.stream) else p.setVolume(it.stream, it.gain * v, it.gain * v) }
        }, ms * k / steps)
    }

    fun onStop() { pool?.autoPause() }
    fun onStart() { pool?.autoResume() }

    /** 방을 나갈 때만(뒤로 가기, 탭 바꿈 뒤 5분). 다음 preload가 pool을 다시 만듦 */
    fun release() {
        pool?.release()
        pool = null
        sampleIds.clear(); ready.clear(); live.clear(); nextVar.clear(); lastAt.clear(); repeatDb.clear()
        jingleUntil = 0L
    }

    fun dbToGain(db: Float) = 10.0.pow(db / 20.0).toFloat()
}

/** 쓰다듬기 사다리. 400ms 묶음마다 한 칸 올라감(D5 E5 F#5 A5 B5), 2초 쉬면 처음으로 */
class TouchLadder {
    private var step = 0
    private var bundleAt = Long.MIN_VALUE / 2
    private var lastTapAt = Long.MIN_VALUE / 2

    /** 몸 탭마다 부름. 반환값은 진동 크기 배율. 묶음 안 탭은 소리 없이 진동만 */
    fun onBodyTap(strokesToday: Int): Float {
        val now = SystemClock.uptimeMillis()
        if (now - lastTapAt > 2_000) step = 0
        lastTapAt = now
        val day4 = strokesToday >= 4                       // 하루 4번째 쓰다듬기부터
        val hapticScale = if (day4) 0.7f else 1f
        if (now - bundleAt < 400) return hapticScale
        bundleAt = now
        step += 1
        val note = minOf(step, 5)
        val trim = when (step) {
            1, 2 -> 0f
            3 -> -1.5f
            4 -> -3f
            5 -> -4.5f
            else -> maxOf(-4.5f - 3f * (step - 5), -9f)
        }
        PupSounds.playClip("PupTouch", gainDb = trim + (if (day4) -6f else 0f), variant = note - 1)
        return hapticScale
    }
}

/** 받기. 그림이 칸에 닿는 순간 한 번. 2초 안 두 번째는 claim_b, 세 번째부터 -3 dB씩 최저 -9 */
object PupClaims {
    private var lastAt = Long.MIN_VALUE / 2
    private var count = 0

    fun play() {
        val now = SystemClock.uptimeMillis()
        if (now - lastAt < 400) return                     // 모두 받기, 연타는 한 번
        count = if (now - lastAt < 2_000) count + 1 else 1
        lastAt = now
        val variant = if (count == 2) 1 else 0
        val db = if (count >= 3) maxOf(-3f * (count - 2), -9f) else 0f
        PupSounds.playClip("PupClaim", gainDb = db, variant = variant)
    }
}
