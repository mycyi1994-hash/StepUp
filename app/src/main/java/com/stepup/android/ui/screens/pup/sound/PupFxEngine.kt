package com.stepup.android.ui.screens.pup.sound

import android.app.NotificationManager
import android.content.Context
import android.os.SystemClock
import android.view.View
import com.stepup.android.data.prefs.ExperiencePreferences
import com.stepup.android.ui.experience.ExperienceEvents
import com.stepup.android.ui.experience.FeedbackCue

/**
 * 앱 설정을 스댕이 방 소리 판정([PupAudioGate])에 잇는다.
 * - 효과음 = 설정 › 소리와 진동 › 효과음([ExperiencePreferences.sounds]), 방 배경음 = 효과음 + 배경음([ExperiencePreferences.ambience])
 * - 방해 금지(알림 거르기)면 둘 다 내지 않는다 — 앱의 다른 소리([com.stepup.android.ui.experience.SoundConditions])와 같다.
 *   무음 · 진동은 [PupAudioGate] 가 본다(벨소리 모드). 다른 앱 음악이 나오면 스댕이 소리는 -6 dB · 배경음은 쉰다(31.5 —
 *   앱의 다른 소리처럼 남의 음악을 낮추지는 않는다).
 * - 버튼 누름 소리(PupTap) · 진동은 [PupFxEngine] 이 따로 본다(버튼 누름 소리 기본 끔).
 */
class PupAppAudioPrefs(context: Context) : PupAudioPrefs {
    private val notifications = context.applicationContext.getSystemService(NotificationManager::class.java)
    @Volatile var experience: ExperiencePreferences = ExperiencePreferences()

    private fun interruptionsAllowed(): Boolean = runCatching {
        notifications.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL
    }.getOrDefault(true)

    override val sfxOn: Boolean get() = experience.sounds && interruptionsAllowed()
    override val pupBgmOn: Boolean get() = experience.sounds && experience.ambience && interruptionsAllowed()
    val tapSounds: Boolean get() = experience.tapSounds
    val haptics: Boolean get() = experience.haptics
}

/** 로티 marker 이름(sfx:<큐>[.<변형 1부터>]:<dB> · hap:<진동> · ui:<사건>) */
sealed class PupMarkerName {
    data class Sfx(val cue: String, val variant: Int?, val gainDb: Float) : PupMarkerName()
    data class Hap(val haptic: String) : PupMarkerName()
    data class Ui(val event: String) : PupMarkerName()

    companion object {
        fun parse(raw: String): PupMarkerName? {
            val p = raw.trim().split(':')
            return when (p.getOrNull(0)) {
                "sfx" -> {
                    val idv = p.getOrNull(1)?.split('.')?.takeIf { it[0].isNotEmpty() } ?: return null
                    Sfx(idv[0], idv.getOrNull(1)?.toIntOrNull()?.minus(1), p.getOrNull(2)?.toFloatOrNull() ?: 0f)
                }
                "hap" -> p.getOrNull(1)?.takeIf { it.isNotEmpty() }?.let(::Hap)
                "ui" -> p.getOrNull(1)?.takeIf { it.isNotEmpty() }?.let(::Ui)
                else -> null
            }
        }
    }
}

/**
 * 스댕이 방 소리 · 진동 한 곳(기획서 31.2 큐 이름 → 납품 31.19 코드). 방 화면 하나에 하나만 만든다.
 *
 * - [cue] 큐 이름 하나(31.2 — [CUE_NAMES]): 스댕이 큐(PupTap … PupBark)는 [PupSounds] 탭 경로(묶음 · 반복 감쇠),
 *   PupTouch 는 쓰다듬기 사다리, PupClaim 은 받기 규칙, 앱 공통 큐(AppSheet · AppError · AppTab · AppSuccess)는 앱 소리
 *   ([ExperienceEvents] — 시트는 배경음도 줄인다).
 * - [marker] 로티 marker(PupLottie 의 onMarker 를 그대로 넘긴다): sfx 는 클립 경로, hap 은 진동. 자율 행동 클립이면
 *   [autoSfx] 가 켜졌을 때만 -6 dB · 4초에 하나, 진동은 내지 않는다(31.19.4).
 * - 방 수명은 [room] 의 함수(onTabSelected · onRoomShown · onStop · onStart · onBack …)를 그대로 부른다.
 *
 * 이 방은 [com.stepup.android.ui.experience.AmbientScene] 을 켜지 않는다(배경음은 [PupBgm] 하나 — 두 곡이 겹치지 않게).
 */
class PupFxEngine(context: Context, private val view: View, night: () -> Boolean) {
    val prefs = PupAppAudioPrefs(context)
    val room = PupRoomAudio(context.applicationContext, prefs, night)

    /** pup_me.client.auto_sfx — 자율 행동 소리(기본 끔) */
    var autoSfx = false
    /** 잠든 스댕이를 깨운 뒤 동작 소리 같은 장면 값(dB) — [PupRoomAudio.onActionWhileAsleep] */
    var extraGainDb = 0f
    /** 하루 4번째 쓰다듬기부터 0.7 */
    var hapticScale = 1f
    private var lastAutoSfxAt = Long.MIN_VALUE / 2

    fun updatePrefs(p: ExperiencePreferences) { prefs.experience = p }

    /** 31.2 큐 하나. 낸 것이 있으면 true */
    fun cue(name: String, variant: Int? = null, gainDb: Float = 0f): Boolean = when (name) {
        "PupTap" -> if (prefs.tapSounds) PupSounds.play(name, variant, gainDb) != 0 else false
        "PupTouch" -> { touch(0); true }
        "PupClaim" -> { claim(); true }
        "AppSheet", "AppSheetOpen" -> { room.onSheet(true); ExperienceEvents.emit(FeedbackCue.SheetOpen); true }
        "AppSheetClose" -> { room.onSheet(false); ExperienceEvents.emit(FeedbackCue.SheetClose); true }
        "AppError" -> { ExperienceEvents.emit(FeedbackCue.Error); haptic("Reject"); true }
        "AppTab" -> { ExperienceEvents.emit(FeedbackCue.Select); true }
        "AppSuccess" -> { ExperienceEvents.emit(FeedbackCue.Success); true }
        else -> if (name in PUP_CUES) PupSounds.play(name, variant, gainDb) != 0 else false
    }

    /** 로티 marker 하나(PupLottie onMarker). ui 사건은 화면 몫이라 false */
    fun marker(raw: String, autonomous: Boolean = false): Boolean = when (val m = PupMarkerName.parse(raw)) {
        is PupMarkerName.Sfx -> if (autonomous) {
            val now = SystemClock.uptimeMillis()
            if (!autoSfx || now - lastAutoSfxAt < AUTO_GAP_MS) false
            else { lastAutoSfxAt = now; PupSounds.playClip(m.cue, m.gainDb + extraGainDb + AUTO_DB, m.variant) != 0 }
        } else PupSounds.playClip(m.cue, m.gainDb + extraGainDb, m.variant) != 0
        is PupMarkerName.Hap -> if (!autonomous) haptic(m.haptic, hapticScale) else false
        is PupMarkerName.Ui, null -> false
    }

    /** 진동 하나(PupHaptic 이름 — Tap · Claim · BallPick · Stamp · Medal · Card · Name · Place · LevelRise · LevelChord · GradRise · GradChord · HighFive · Reject) */
    fun haptic(name: String, scale: Float = 1f): Boolean {
        if (!prefs.haptics) return false
        val h = runCatching { PupHaptic.valueOf(name) }.getOrNull() ?: return false
        room.haptics.play(h, view, scale)
        return true
    }

    /** 몸 쓰다듬기(사다리 소리 + Tap 진동). 잠들어 있으면 깨우기 흐름 */
    fun touch(strokesToday: Int) {
        if (room.asleep) { room.onNightTap(view); return }
        val k = room.ladder.onBodyTap(strokesToday)
        if (prefs.haptics) room.haptics.play(PupHaptic.Tap, view, k)
    }

    /** 받기(그림이 칸에 닿는 순간) */
    fun claim() {
        PupClaims.play()
        haptic("Claim")
    }

    companion object {
        const val AUTO_DB = -6f
        const val AUTO_GAP_MS = 4_000L
        /** 앱 공통 큐(cues.json app_cues) — 앱 소리를 그대로 낸다 */
        val APP_CUES = listOf("AppSheet", "AppSheetOpen", "AppSheetClose", "AppError", "AppTab", "AppSuccess")
        /** 스댕이 큐(cues.json cues — [PupCueTable]) */
        val PUP_CUES: Set<String> by lazy { PupCueTable.all.map { it.id }.toSet() }
        /** [cue] 가 받는 이름 전부 */
        val CUE_NAMES: List<String> get() = PupCueTable.all.map { it.id } + APP_CUES
    }
}
