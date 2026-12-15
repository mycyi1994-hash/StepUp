package com.stepup.android.ui.screens.pup.sound

// 장 번호 대응(기획서 31.19 머리와 같음): 주석의 원본 5장 = 기획서 31.5, 9장 = 31.9, 13장 = 31.19, 2.x = 31.2.x, 16장 R1 = 29장 S8, 16장 W1 = 29장 S10, spec_patch = 기획서 9장과 23장
// 스댕이 방 배경음. Media3 ExoPlayer 두 개(교차용), 오디오 포커스는 이 클래스 하나가 가짐
// 재생 볼륨: 낮 0.5(파일 -24 LUFS -> 약 -30), 계정 첫 진입 0.25, 밤 판 0.35(파일 -27 -> 약 -36)
// 낮춤(덕)은 겹치면 가장 큰 값 하나만 씀: 시트 -6, 앨범 -6, 무대 -10, 포커스 CAN_DUCK -12
// docs 1204 고침(지적 4, 12)
//   - 볼륨 페이드(fadeAnim)와 곡 교차(crossAnim)를 따로 둠. 교차 중 덕이나 페이드가 와도 교차는 끝까지 가고, 끝이나 취소 때 앞 곡을 늘 멈춤
//   - 멈춤으로 끝나는 페이드(LOSS, 다른 앱 음악, 밤 꼬리, 뒤로 가기)는 다른 페이드에 밀려 취소돼도 끝 동작을 실행함. 일시 정지로 끝나는 페이드만 취소 때 건너뜀
//   - AUDIOFOCUS_LOSS: 포커스를 바로 반납하고(hasFocus는 반납 뒤 내림) 400ms 페이드 뒤 정지
//   - 밤 onStop: 정지와 포커스 반납까지 함(onStart가 밤 판을 다시 틀지 않으므로)
//   - AUDIOFOCUS_GAIN: 다시 틀기 전에 gate.bgmAllowed()를 다시 봄

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.content.ContentResolver
import android.content.Context
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.view.animation.LinearInterpolator
import androidx.annotation.RawRes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

fun rawUri(ctx: Context, @RawRes id: Int): Uri =
    Uri.Builder().scheme(ContentResolver.SCHEME_ANDROID_RESOURCE).authority(ctx.packageName).path(id.toString()).build()

class PupBgm(private val ctx: Context, private val gate: PupAudioGate) {
    enum class Duck(val db: Float) { SHEET(-6f), ALBUM(-6f), STAGE(-10f), FOCUS(-12f) }

    private val am = ctx.getSystemService(AudioManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private val players = Array(2) { newPlayer() }
    private var cur = 0
    private val p get() = players[cur]
    private var base = 0.5f
    private val ducks = HashSet<Duck>()
    private var fadeAnim: ValueAnimator? = null
    private var crossAnim: ValueAnimator? = null
    private var crossFrom: ExoPlayer? = null
    private var leaving = false
    private var hasFocus = false
    private var resumeOnGain = false
    private var nightTail: Runnable? = null

    private fun newPlayer() = ExoPlayer.Builder(ctx).build().apply {
        setAudioAttributes(
            androidx.media3.common.AudioAttributes.Builder()
                .setUsage(C.USAGE_GAME)
                .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
                .build(),
            /* handleAudioFocus = */ false
        )
        repeatMode = Player.REPEAT_MODE_ONE
        volume = 0f
    }

    private val focusReq = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(
            android.media.AudioAttributes.Builder()
                .setUsage(android.media.AudioAttributes.USAGE_GAME)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
        )
        .setWillPauseWhenDucked(true)          // false면 시스템이 알아서 낮추고 CAN_DUCK이 거의 안 옴. 직접 -12 dB로 낮추려고 true
        .setOnAudioFocusChangeListener({ onFocus(it) }, main)
        .build()

    private fun onFocus(change: Int) {
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS -> {                       // 다른 앱 음악 시작(C-04). 자동 재시작 없음
                resumeOnGain = false
                abandonFocus()                                       // 먼저 반납, 그 안에서 hasFocus = false
                fadeTo(0f, 400, endOnCancel = true) { stopPlayers() }
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {             // 통화, 알림(C-05)
                resumeOnGain = p.isPlaying
                fadeTo(0f, 150) { p.pause() }
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> duck(Duck.FOCUS, 200)
            AudioManager.AUDIOFOCUS_GAIN -> {
                hasFocus = true
                ducks -= Duck.FOCUS
                if (!gate.bgmAllowed()) {                            // 그 사이 무음 모드, 다른 앱 음악, 설정 끔으로 바뀜
                    resumeOnGain = false
                    stopAll(abandon = true)
                    return
                }
                if (resumeOnGain) {
                    resumeOnGain = false
                    p.volume = 0f; p.play()
                    fadeTo(target(), 1500)                           // 0에서 다시 올림
                } else fadeTo(target(), 600)
            }
        }
    }

    /** 방 진입(낮). P16-05처럼 bgmAllowed가 false면 포커스도 요청하지 않음 */
    fun enter(track: Uri, firstEver: Boolean) {
        if (!requestFocus()) return
        base = if (firstEver) 0.25f else 0.5f                       // C-11
        startOn(cur, track, 1500)
    }

    /** 방 진입(밤) 또는 22:00 넘김 뒤: 밤 판 0.35로 한 바퀴, 6초 페이드, 그 뒤 숨소리만 */
    fun enterNight(nightTrack: Uri, loopMs: Long = NIGHT_LOOP_MS) {
        if (!requestFocus()) return
        base = 0.35f
        startOn(cur, nightTrack, 1500)
        nightTail?.let(main::removeCallbacks)
        nightTail = Runnable { fadeTo(0f, 6_000, endOnCancel = true) { stopAll(abandon = true) } }.also { main.postDelayed(it, loopMs) }
    }

    /** 방에 있는 채 22:00: 낮 곡 3초 페이드 아웃 -> yawn(앱) -> enterNight */
    fun dayToNight(then: () -> Unit) = fadeTo(0f, 3_000) { p.stop(); then() }

    /** 묶음 바뀜(2->3, 5->6, 0->1), 친구 방 들고 남: 1200ms 등전력 교차 */
    fun crossTo(track: Uri, ms: Long = 1200, newBase: Float = base) {
        if (!hasFocus || leaving) return
        finishCross()                                                // 앞 교차가 남아 있으면 그 앞 곡부터 멈춤
        fadeAnim?.cancel()
        val from = players[cur]
        val to = players[1 - cur]
        val fromV = from.volume
        base = newBase
        to.repeatMode = Player.REPEAT_MODE_ONE
        to.setMediaItem(MediaItem.fromUri(track)); to.volume = 0f; to.prepare(); to.play()
        cur = 1 - cur
        crossFrom = from
        // to 볼륨은 매 프레임 target()을 다시 읽어 교차 중 덕도 반영. 끝이나 취소 때 앞 곡은 늘 멈춤
        crossAnim = ValueAnimator.ofFloat(0f, 1f).setDuration(ms).apply {
            interpolator = LinearInterpolator()
            addUpdateListener {
                val t = it.animatedValue as Float
                from.volume = fromV * cos(t * PI.toFloat() / 2)
                to.volume = target() * sin(t * PI.toFloat() / 2)
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) { finishCross() }   // 취소에도 onAnimationEnd가 옴
            })
            start()
        }
    }

    private fun finishCross() {
        crossFrom?.let { it.volume = 0f; it.stop() }
        crossFrom = null
        crossAnim?.let { a -> crossAnim = null; a.cancel() }
    }

    // 교차 중이면 볼륨은 교차가 target()으로 맞추므로 집합만 바꿈
    fun duck(d: Duck, downMs: Long) { ducks += d; if (crossAnim == null) fadeTo(target(), downMs) }
    fun unduck(d: Duck, upMs: Long) { ducks -= d; if (crossAnim == null) fadeTo(target(), upMs) }

    /** 졸업 무대: 600ms 페이드 뒤 일시 정지. 끝나면 crossTo(Lv6to7) 대신 resumeWith(Lv6to7, 1500) */
    fun pauseForGraduate() = fadeTo(0f, 600) { p.pause() }
    fun resumeWith(track: Uri, fadeMs: Long = 1500) { if (hasFocus) startOn(cur, track, fadeMs) }

    fun onStop() {                                                                              // C-07
        nightTail?.let(main::removeCallbacks)
        if (base == 0.35f) fadeTo(0f, 400, endOnCancel = true) { stopAll(abandon = true) }    // 밤: 정지와 포커스 반납
        else fadeTo(0f, 400) { p.pause(); abandonFocus() }                                   // 낮: 일시 정지 뒤 포커스 반납(31.5)
    }
    fun onStart() {                                                                             // call은 다시 하지 않음
        if (base == 0.35f || leaving) return                                                   // 밤 판은 다시 틀지 않음
        if (!requestFocus()) return                                                            // 포커스를 다시 요청해 GRANTED이고 bgmAllowed일 때만
        p.play(); fadeTo(target(), 1500)
    }

    /** 방에 있는 동안 무음, 진동 모드로 바뀜(31.5): 400ms 페이드 뒤 정지, 포커스 반납. 일반으로 돌아와도 다시 켜지 않음 */
    fun onRingerMuted() {
        nightTail?.let(main::removeCallbacks)
        fadeTo(0f, 400, endOnCancel = true) { stopAll(abandon = true) }
    }
    fun onBack() { finishCross(); leaving = true; fadeTo(0f, 400, endOnCancel = true) { release() } }   // P07-21
    fun onNoisy() { fadeAnim?.cancel(); finishCross(); stopAll(abandon = true) }                // C-06, 리시버에서 즉시
    fun onOtherMusic(started: Boolean) { if (started) fadeTo(0f, 400, endOnCancel = true) { stopAll(abandon = true) } }

    private var released = false
    fun release() {
        if (released) return
        released = true
        nightTail?.let(main::removeCallbacks)
        fadeAnim?.cancel()
        finishCross()
        stopAll(abandon = true)
        players.forEach { it.release() }
    }

    private fun requestFocus(): Boolean {
        if (!gate.bgmAllowed()) return false
        if (hasFocus) return true
        hasFocus = am.requestAudioFocus(focusReq) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        return hasFocus
    }

    private fun startOn(i: Int, track: Uri, fadeMs: Long) {
        val pl = players[i]
        pl.repeatMode = Player.REPEAT_MODE_ONE
        pl.setMediaItem(MediaItem.fromUri(track)); pl.volume = 0f; pl.prepare(); pl.play()
        cur = i
        fadeTo(target(), fadeMs)
    }

    private fun stopPlayers() { finishCross(); players.forEach { it.stop() } }
    private fun abandonFocus() { if (hasFocus) am.abandonAudioFocusRequest(focusReq); hasFocus = false }
    private fun stopAll(abandon: Boolean) {
        stopPlayers()
        if (abandon) abandonFocus()
    }

    private fun target(): Float = base * PupSounds.dbToGain(ducks.minOfOrNull { it.db } ?: 0f)

    /** endOnCancel = false: 일시 정지로 끝나는 페이드. 다른 페이드에 밀려 취소되면 끝 동작을 건너뜀(포커스가 돌아온 뒤 앞의 pause가 늦게 도는 일 방지)
     *  endOnCancel = true: 멈춤, 해제로 끝나는 페이드. 취소돼도 끝 동작을 실행(앞 곡이나 플레이어가 남지 않음) */
    private fun fadeTo(v: Float, ms: Long, endOnCancel: Boolean = false, end: (() -> Unit)? = null) {
        if (leaving && end == null) return                           // 나가는 중에는 덕, 올림 페이드를 받지 않음
        if (crossAnim != null && end != null) finishCross()          // 멈춤, 정지 페이드는 교차를 먼저 끝냄
        val pl = p
        val from = pl.volume
        fadeAnim?.cancel()
        if (ms <= 0) { pl.volume = v; end?.invoke(); return }
        fadeAnim = ValueAnimator.ofFloat(0f, 1f).setDuration(ms).apply {
            interpolator = LinearInterpolator()
            addUpdateListener { pl.volume = from + (v - from) * (it.animatedValue as Float) }
            addListener(object : AnimatorListenerAdapter() {
                private var cancelled = false
                override fun onAnimationCancel(animation: Animator) { cancelled = true }
                override fun onAnimationEnd(animation: Animator) { if (!cancelled || endOnCancel) end?.invoke() }
            })
            start()
        }
    }

    companion object {
        /** bundle 판 bgm_night 한 바퀴(41.143초, 48박 70 BPM). deliver_sound 판을 고르면 53_329 (16장 결정 R1) */
        const val NIGHT_LOOP_MS = 41_140L
    }
}

/** 단계 오름, 졸업 징글. 다른 앱 음악이 있을 때만 징글 길이 동안 MAY_DUCK 포커스를 잠깐 받음 */
class PupJingleFocus(ctx: Context) {
    private val am = ctx.getSystemService(AudioManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
        .setAudioAttributes(
            android.media.AudioAttributes.Builder()
                .setUsage(android.media.AudioAttributes.USAGE_GAME)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        ).build()

    fun during(otherMusic: Boolean, jingleMs: Long, play: () -> Unit) {
        if (!otherMusic) { play(); return }
        am.requestAudioFocus(req)                       // Android 15부터 앞에 떠 있을 때만 받을 수 있음. 징글은 늘 앞 화면
        play()
        main.postDelayed({ am.abandonAudioFocusRequest(req) }, jingleMs)
    }
}
