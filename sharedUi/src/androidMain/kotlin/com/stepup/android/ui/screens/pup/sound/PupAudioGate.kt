package com.stepup.android.ui.screens.pup.sound

// 장 번호 대응(기획서 31.19 머리와 같음): 주석의 원본 5장 = 기획서 31.5, 9장 = 31.9, 13장 = 31.19, 2.x = 31.2.x, 16장 R1 = 29장 S8, 16장 W1 = 29장 S10, spec_patch = 기획서 9장과 23장
// 스댕이 방 재생 판정. 방 하나에 하나만 만듦
// 근거: coverage C-01~C-03, C-09, C-10, C-12. 스댕이 소리(SoundPool, 배경음)는 모두 USAGE_GAME이라 USAGE_MEDIA만 음악 후보로 봄
// docs 1204 고침(지적 5, 14)
//   - 진입 판정도 콜백과 같은 기준(activePlaybackConfigurations의 USAGE_MEDIA 수). isMusicActive는 우리 앱 소리(USAGE_GAME 포함)까지 세므로 값을 못 얻을 때만 씀
//   - StepUp 자기 재생 중 USAGE_MEDIA인 것(앱 안 음악, 영상)은 OwnMedia에 등록해 빼고 셈. 러닝 음성 안내는 USAGE_ASSISTANCE_NAVIGATION_GUIDANCE로 내므로 처음부터 안 셈(5장)
//   - AudioPlaybackConfiguration에는 세션 id 공개 API가 없어서, 우리 앱이 지금 돌리는 USAGE_MEDIA 플레이어 수를 빼는 방식

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import androidx.core.content.ContextCompat
import android.os.Handler
import android.os.Looper
import android.view.accessibility.AccessibilityManager

interface PupAudioPrefs {
    val sfxOn: Boolean       // 설정 > 소리와 진동 > 효과음(기존 줄, 기본 켬)
    val pupBgmOn: Boolean    // 설정 > 소리와 진동 > 스댕이 방 배경음(새 줄, 기본 켬)
}

/** StepUp 자기 USAGE_MEDIA 재생 수. 앱 안 음악, 영상 플레이어가 재생 시작과 멈춤에 부름. 러닝 음성 안내는 USAGE_ASSISTANCE_NAVIGATION_GUIDANCE라 부르지 않음 */
object OwnMedia {
    @kotlin.concurrent.Volatile var playing = 0
        private set
    fun onStart() { playing += 1 }
    fun onStop() { playing = maxOf(0, playing - 1) }
}

class PupAudioGate(
    ctx: Context,
    private val prefs: PupAudioPrefs,
    private val isNight: () -> Boolean,          // 서버 응답 night(22:00~05:59)
) {
    private val am = ctx.getSystemService(AudioManager::class.java)
    private val a11y = ctx.getSystemService(AccessibilityManager::class.java)
    private var otherMusicAtEntry = false
    @kotlin.concurrent.Volatile private var otherMediaNow = false
    var onOtherMusicChanged: ((Boolean) -> Unit)? = null
    var onRingerChanged: ((Int) -> Unit)? = null    // 방에 있는 동안 무음, 진동, 일반으로 바뀜(31.5)
    private val appCtx = ctx.applicationContext
    private val ringerRx = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) { onRingerChanged?.invoke(am.ringerMode) }
    }

    private fun otherMedia(configs: List<AudioPlaybackConfiguration>): Boolean {
        val media = configs.count { it.audioAttributes.usage == AudioAttributes.USAGE_MEDIA }
        return media > OwnMedia.playing                  // 우리 앱 USAGE_MEDIA 플레이어 수를 빼고 남으면 다른 앱 음악
    }

    private val playbackCb = object : AudioManager.AudioPlaybackCallback() {
        override fun onPlaybackConfigChanged(configs: MutableList<AudioPlaybackConfiguration>) {
            val now = otherMedia(configs)
            if (now != otherMediaNow) {
                otherMediaNow = now
                onOtherMusicChanged?.invoke(now)
            }
        }
    }

    /** 방 진입 때, 배경음을 켜기 전에 한 번. 콜백과 같은 기준으로 판정 */
    fun onEnterRoom() {
        otherMusicAtEntry = runCatching { otherMedia(am.activePlaybackConfigurations) }
            .getOrElse { am.isMusicActive && OwnMedia.playing == 0 }   // 값을 못 얻을 때만. 우리 배경음 페이드 중이면 오판할 수 있어 마지막 수단
        otherMediaNow = otherMusicAtEntry
        am.registerAudioPlaybackCallback(playbackCb, Handler(Looper.getMainLooper()))
        ContextCompat.registerReceiver(appCtx, ringerRx, IntentFilter(AudioManager.RINGER_MODE_CHANGED_ACTION), ContextCompat.RECEIVER_NOT_EXPORTED)
    }

    fun onLeaveRoom() {
        am.unregisterAudioPlaybackCallback(playbackCb)
        runCatching { appCtx.unregisterReceiver(ringerRx) }
    }

    val ringer: Int get() = am.ringerMode
    private val normal get() = ringer == AudioManager.RINGER_MODE_NORMAL

    fun sfxAllowed() = normal && prefs.sfxOn
    fun bgmAllowed() = normal && prefs.pupBgmOn && !otherMusic() && !a11y.isTouchExplorationEnabled
    fun otherMusic() = otherMusicAtEntry || otherMediaNow
    fun night() = isNight()
}
