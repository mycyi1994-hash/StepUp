package com.stepup.android.ui.experience

import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.provider.Settings

/**
 * All gates are required; UI feedback must never override a quieter device setting.
 *
 * 음악이 나오는 중이면 소리를 끄지 않고 음악을 잠깐 낮춘다(배치표 2026-11-26 — 오디오 포커스 duck, [SoundDuck]).
 */
data class SoundConditions(
    val enabled: Boolean,
    val foreground: Boolean,
    val ringerNormal: Boolean,
    val interruptionsAllowed: Boolean,
    val systemEffectsEnabled: Boolean,
    val audibleVolume: Boolean,
) {
    val mayPlay: Boolean get() = enabled && foreground && ringerNormal && interruptionsAllowed &&
        systemEffectsEnabled && audibleVolume

    companion object {
        /** 휴대폰 쪽 조건(무음 · 진동 · 방해 금지 · 시스템 소리 · 음량) — 앱 설정 · 앞에 있음은 부르는 쪽이 넣는다 */
        fun of(context: Context, enabled: Boolean, foreground: Boolean): SoundConditions {
            val app = context.applicationContext
            val audio = app.getSystemService(AudioManager::class.java)
            val notifications = app.getSystemService(NotificationManager::class.java)
            return SoundConditions(
                enabled = enabled, foreground = foreground,
                ringerNormal = audio.ringerMode == AudioManager.RINGER_MODE_NORMAL,
                interruptionsAllowed = notifications.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL,
                systemEffectsEnabled = Settings.System.getInt(app.contentResolver, Settings.System.SOUND_EFFECTS_ENABLED, 1) != 0,
                audibleVolume = audio.getStreamVolume(AudioManager.STREAM_SYSTEM) > 0,
            )
        }
    }
}

/** 소리를 내는 동안만 다른 앱의 음악을 잠깐 낮춘다(멈추지 않는다). 다른 미디어가 없으면 포커스를 잡지 않는다. */
class SoundDuck(context: Context) {
    private val audio = context.applicationContext.getSystemService(AudioManager::class.java)
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
    private var request: AudioFocusRequest? = null
    private var releaseAt = 0L

    fun otherMediaActive(): Boolean = runCatching {
        audio.activePlaybackConfigurations.any { config ->
            config.audioAttributes.usage in listOf(AudioAttributes.USAGE_MEDIA, AudioAttributes.USAGE_GAME)
        }
    }.getOrDefault(audio.isMusicActive)

    /** [millis] 동안 낮춘다 — 이미 낮추고 있으면 끝을 늦춘다 */
    fun duck(now: Long, millis: Long) {
        releaseAt = maxOf(releaseAt, now + millis)
        if (request != null || !otherMediaActive()) return
        val r = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(attributes).setOnAudioFocusChangeListener { }.build()
        if (audio.requestAudioFocus(r) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) request = r
    }

    /** 낮춘 시간이 지났으면 돌려준다 */
    fun releaseIfDue(now: Long) {
        if (now >= releaseAt) release()
    }

    fun release() {
        request?.let(audio::abandonAudioFocusRequest)
        request = null
    }
}
