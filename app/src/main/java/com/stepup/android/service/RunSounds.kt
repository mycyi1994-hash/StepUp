package com.stepup.android.service

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.stepup.android.R
import com.stepup.android.ui.experience.SoundConditions
import com.stepup.android.ui.experience.SoundDuck

/**
 * 러닝 서비스가 내는 소리 — 1km(랩) · 경고(과속 · 오래 멈춤 · 신발 다 씀). 화면이 꺼져 있어도 울린다(배치표 2026-11-26).
 *
 * 앱 화면 쪽([com.stepup.android.ui.experience.ExperienceFeedback])은 이 둘을 내지 않는다 — 두 번 울리지 않게.
 * 설정 › 효과음이 꺼져 있거나 무음 · 진동 · 방해 금지면 내지 않는다.
 */
class RunSounds(context: Context) : AutoCloseable {
    private val app = context.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val duck = SoundDuck(app)
    private val loaded = mutableSetOf<Int>()
    private val pool = SoundPool.Builder().setMaxStreams(2)
        .setAudioAttributes(AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
        .build()
    private val km: Int
    private val warning: Int
    @Volatile var enabled = true
    private var closed = false

    init {
        pool.setOnLoadCompleteListener { _, sample, status -> if (status == 0) loaded.add(sample) }
        km = pool.load(app, R.raw.sfx_run_km, 1)
        warning = pool.load(app, R.raw.sfx_run_warning, 1)
    }

    fun lap() = play(km, 430)
    fun warning() = play(warning, 300)

    private fun play(sample: Int, millis: Long) = main.post {
        if (closed || sample !in loaded) return@post
        if (!SoundConditions.of(app, enabled, foreground = true).mayPlay) return@post
        val now = SystemClock.uptimeMillis()
        duck.duck(now, millis + 150)
        pool.play(sample, 1f, 1f, 1, 0, 1f)
        main.postDelayed({ duck.releaseIfDue(SystemClock.uptimeMillis()) }, millis + 160)
    }

    override fun close() {
        main.post {
            if (closed) return@post
            closed = true
            duck.release()
            pool.release()
        }
    }

    companion object {
        /** 러닝 상태가 바뀔 때 낼 소리 — 없으면 null. [wornAlerted] 는 신발 알림이 이미 소리를 냈는지(두 번 울리지 않게) */
        fun cueOf(previous: WalkSessionState, current: WalkSessionState, wornAlerted: Boolean): RunSound? = when {
            !current.isActive -> null
            current.laps.size > previous.laps.size && previous.isActive -> RunSound.LAP
            current.overspeed != null && current.overspeed.since != previous.overspeed?.since -> RunSound.WARNING
            current.still && !previous.still -> RunSound.WARNING
            current.shoeWornOut && !previous.shoeWornOut && !wornAlerted -> RunSound.WARNING
            else -> null
        }
    }
}

enum class RunSound { LAP, WARNING }
