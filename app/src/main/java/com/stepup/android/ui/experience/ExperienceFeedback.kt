package com.stepup.android.ui.experience

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import android.media.SoundPool
import android.os.SystemClock
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.annotation.RawRes
import com.stepup.android.R

/**
 * 앱 효과음 — 배치표(design/sound-2026-11-26/sounds.csv · placement.pdf)의 파일과 1 : 1.
 *
 * 파일마다 음량을 맞춰 두었으므로 앱에서는 1.0 그대로 튼다. [tap] 은 버튼 누름 소리 — 기본 끔(설정 › 버튼 누름 소리를 켠 사람만).
 * [loop] 는 멈출 때까지 반복([ExperienceFeedback.stop]으로 멈춘다). 1km · 러닝 경고는 러닝 서비스가 낸다([com.stepup.android.service.RunSounds]).
 */
enum class FeedbackCue(@RawRes val sound: Int, val tap: Boolean = false, val loop: Boolean = false, val gain: Float = 1f) {
    // 공통
    Tap(R.raw.sfx_ui_tap, tap = true), Back(R.raw.sfx_ui_tap, tap = true),
    Select(R.raw.sfx_ui_tab), Toggle(R.raw.sfx_ui_toggle), Stepper(R.raw.sfx_ui_stepper),
    SheetOpen(R.raw.sfx_ui_sheet_up), SheetClose(R.raw.sfx_ui_sheet_down), Toast(R.raw.sfx_ui_toast),
    Success(R.raw.sfx_ui_success), Error(R.raw.sfx_ui_error), Delete(R.raw.sfx_ui_delete),
    UpdateOpen(R.raw.sfx_update_open),
    // 러닝
    Countdown(R.raw.sfx_run_count_tick), Start(R.raw.sfx_run_count_go),
    Pause(R.raw.sfx_run_pause), Resume(R.raw.sfx_run_resume), HoldEnd(R.raw.sfx_run_hold_end),
    /** 화면에서만 아는 경고(크루에 혼자 남음) — 과속 · 오래 멈춤 · 신발 다 씀은 러닝 서비스가 낸다 */
    RunWarning(R.raw.sfx_run_warning),
    RunLock(R.raw.sfx_run_lock), Finish(R.raw.sfx_run_finish), StepBox(R.raw.sfx_step_box), GoalDone(R.raw.sfx_goal_done),
    /** 다이어트 모드 구간 바뀜 — 화면에서만(1km 는 러닝 서비스) */
    Lap(R.raw.sfx_run_km),
    // 신발
    ShoeSwipe(R.raw.sfx_shoe_swipe), Equip(R.raw.sfx_shoe_equip), RepairDone(R.raw.sfx_repair_done),
    UpgradeCharge(R.raw.sfx_upgrade_charge), UpgradeSuccess(R.raw.sfx_upgrade_success), UpgradeFail(R.raw.sfx_upgrade_fail),
    ShoeLevelUp(R.raw.sfx_shoe_levelup),
    // 뽑기
    DrawShuffle(R.raw.sfx_gacha_shuffle, loop = true), DrawFlip(R.raw.sfx_gacha_flip),
    DrawCommon(R.raw.sfx_gacha_common), DrawRare(R.raw.sfx_gacha_rare), DrawEpic(R.raw.sfx_gacha_epic),
    // 아이템 · 지갑
    ItemSet(R.raw.sfx_item_set), ItemUse(R.raw.sfx_item_use), SupReceive(R.raw.sfx_sup_receive),
    // 함께 뛰기 · 내 정보
    CrewReady(R.raw.sfx_crew_ready), CrewJoin(R.raw.sfx_crew_join), ChatIn(R.raw.sfx_chat_in), Like(R.raw.sfx_like),
    Achievement(R.raw.sfx_achievement),
    // 스댕이 키우기
    PupCall(R.raw.sfx_call), PupTouch(R.raw.sfx_touch), PupEatMilk(R.raw.sfx_eat_milk), PupEatBowl(R.raw.sfx_eat_bowl),
    PupPlay(R.raw.sfx_play), PupPlayBall(R.raw.sfx_play_ball), PupYawn(R.raw.sfx_yawn),
    PupSleep(R.raw.sfx_sleep, loop = true, gain = .5f), PupLeash(R.raw.sfx_leash), PupSteps(R.raw.sfx_steps),
    PupWalked(R.raw.sfx_walked), PupGift(R.raw.sfx_gift), PupDress(R.raw.sfx_dress), PupMedal(R.raw.sfx_medal),
    PupGrow(R.raw.sfx_grow), PupLevelUp(R.raw.sfx_levelup), PupGraduate(R.raw.sfx_graduate), PupName(R.raw.sfx_name),
    PupTap(R.raw.sfx_pup_tap, tap = true),
}

/** 배경음 — 스댕이 방에서만(단계별, 끊김 없이 반복). 방을 나가면 0.5초 동안 줄이며 멈춘다. */
enum class AmbientScene(@RawRes val sound: Int) {
    PupLv1to2(R.raw.bgm_lv1_2),
    PupLv3to5(R.raw.bgm_lv3_5),
    PupLv6to7(R.raw.bgm_lv6_7),
    PupRoom(R.raw.bgm_room_common);

    companion object {
        /** 스댕이 단계(1 ~ 7) → 방 배경음. 단계를 모르면 공통 */
        fun pupRoom(stage: Int?): AmbientScene = when (stage) {
            1, 2 -> PupLv1to2
            3, 4, 5 -> PupLv3to5
            6, 7 -> PupLv6to7
            else -> PupRoom
        }
    }
}

/**
 * Activity-owned short sounds and the pup-room music. Never changes the volume.
 *
 * 배치표(2026-11-26): 짧은 효과음은 미리 불러 두고 동시에 최대 4개 · 음악 앱이 재생 중이면 잠깐 낮춘다(duck) ·
 * 무음 · 진동 · 방해 금지면 내지 않는다 · 배경음은 스댕이 방에서만 반복하고 나가면 0.5초 동안 줄이며 멈춘다.
 */
class ExperienceFeedback(context: Context, private val view: View) : AutoCloseable {
    private val app = context.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val duck = SoundDuck(app)
    private val loaded = mutableSetOf<Int>()
    private val streams = ArrayDeque<Int>()
    /** 소리마다 마지막으로 낸 것 — [stop] 으로 멈춘다(반복 소리 · 손을 떼면 멈추는 길게 눌러 종료) */
    private val playing = mutableMapOf<FeedbackCue, Int>()
    private val pool = SoundPool.Builder().setMaxStreams(MAX_STREAMS)
        .setAudioAttributes(AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
        .build()
    private val samples: Map<Int, Int>
    var soundsEnabled = false
        set(value) {
            field = value
            if (!value) stop() else refreshAmbient()
        }
    /** 버튼 누름 소리(sfx_ui_tap · sfx_pup_tap) — 기본 끔 */
    var tapSoundsEnabled = false
    var ambientEnabled = false
        set(value) {
            field = value
            refreshAmbient()
        }
    private var ambientScene: AmbientScene? = null
    private var ambientPlaying: AmbientScene? = null
    private var ambientPlayer: MediaPlayer? = null
    var hapticsEnabled = false
    var foreground = false
        set(value) {
            field = value
            if (!value) stop() else refreshAmbient()
        }
    private var closed = false
    private var lastCueAt = -1_000L
    private var lastCue: FeedbackCue? = null

    init {
        pool.setOnLoadCompleteListener { _, sample, status ->
            if (status == 0 && !closed) loaded.add(sample)
        }
        samples = FeedbackCue.entries.map { it.sound }.distinct().associateWith { pool.load(app, it, 1) }
    }

    fun setAmbientScene(scene: AmbientScene?) {
        if (ambientScene == scene) return
        ambientScene = scene
        refreshAmbient()
    }

    fun recheckAmbientPolicy() = refreshAmbient()

    private fun conditions() = SoundConditions.of(app, soundsEnabled, foreground)

    /** 배경음은 켜 둔 사람 · 앱이 앞에 있을 때 · 스댕이 방에서만. 다른 앱의 음악이 나오면 양보한다(우리가 낮추지 않는다). */
    private fun refreshAmbient() {
        if (closed) return
        val scene = ambientScene?.takeIf { ambientEnabled && conditions().mayPlay && !duck.otherMediaActive() }
        if (scene == ambientPlaying) return
        fadeOutAmbient()
        if (scene == null) return
        try {
            ambientPlayer = MediaPlayer.create(app, scene.sound,
                // 음악(MEDIA)으로 틀면 우리 배경음이 [SoundDuck.otherMediaActive] 에 잡혀 스스로 멈춘다 — 효과음과 같은 갈래로
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build(), 0)?.apply {
                isLooping = true
                setVolume(AMBIENT_VOLUME, AMBIENT_VOLUME)
                start()
            }
            if (ambientPlayer != null) ambientPlaying = scene
        } catch (_: Exception) {
            stopAmbientNow()
        }
    }

    /** 0.5초 동안 줄이며 멈춘다 */
    private fun fadeOutAmbient() {
        val player = ambientPlayer ?: return
        ambientPlayer = null
        ambientPlaying = null
        val steps = 10
        for (i in 1..steps) {
            main.postDelayed({
                runCatching {
                    if (i == steps) player.release()
                    else (AMBIENT_VOLUME * (steps - i) / steps).let { player.setVolume(it, it) }
                }
            }, FADE_MS * i / steps)
        }
    }

    private fun stopAmbientNow() {
        ambientPlaying = null
        ambientPlayer?.release()
        ambientPlayer = null
    }

    fun play(cue: FeedbackCue) {
        if (closed || !foreground) return
        val now = SystemClock.uptimeMillis()
        val elapsed = now - lastCueAt
        if (cue == lastCue && elapsed < 100) return
        // A navigation click must not mask a result or the beginning of a run.
        if (cue.tap && elapsed < 180) return
        lastCue = cue
        lastCueAt = now
        if (hapticsEnabled) {
            val effect = when (cue) {
                FeedbackCue.Tap, FeedbackCue.Back, FeedbackCue.PupTap, FeedbackCue.Select,
                FeedbackCue.Toggle, FeedbackCue.Stepper, FeedbackCue.ShoeSwipe -> HapticFeedbackConstants.CLOCK_TICK
                FeedbackCue.Error, FeedbackCue.Delete, FeedbackCue.UpgradeFail -> HapticFeedbackConstants.LONG_PRESS
                else -> HapticFeedbackConstants.CONTEXT_CLICK
            }
            view.performHapticFeedback(effect)
        }
        if (cue.tap && !tapSoundsEnabled) return
        if (!conditions().mayPlay) return
        val sample = samples[cue.sound]?.takeIf { it in loaded } ?: return
        stop(cue)
        if (streams.size >= MAX_STREAMS) pool.stop(streams.removeFirst())
        duck.duck(now, if (cue.loop) LOOP_DUCK_MS else SHORT_DUCK_MS)
        main.postDelayed({ duck.releaseIfDue(SystemClock.uptimeMillis()) }, (if (cue.loop) LOOP_DUCK_MS else SHORT_DUCK_MS) + 20)
        val stream = pool.play(sample, cue.gain, cue.gain, 1, if (cue.loop) -1 else 0, 1f)
        if (stream == 0) return
        playing[cue] = stream
        if (!cue.loop) streams.addLast(stream)
    }

    /** 소리 하나를 멈춘다(뽑기 섞기 · 스댕이 잠 · 끝까지 누르지 않은 길게 눌러 종료) */
    fun stop(cue: FeedbackCue) {
        playing.remove(cue)?.let(pool::stop)
    }

    fun stop() {
        streams.forEach(pool::stop)
        streams.clear()
        playing.values.forEach(pool::stop)
        playing.clear()
        duck.release()
        fadeOutAmbient()
    }

    override fun close() {
        if (closed) return
        closed = true
        stop()
        main.postDelayed({
            pool.setOnLoadCompleteListener(null)
            pool.release()
            loaded.clear()
        }, FADE_MS + 50)
    }

    private companion object {
        const val MAX_STREAMS = 4
        const val AMBIENT_VOLUME = 1f
        const val FADE_MS = 500L
        const val SHORT_DUCK_MS = 2_000L
        const val LOOP_DUCK_MS = 10_000L
    }
}
