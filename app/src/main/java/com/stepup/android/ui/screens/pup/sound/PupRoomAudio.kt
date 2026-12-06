package com.stepup.android.ui.screens.pup.sound

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.view.View

// 장 번호 대응(기획서 31.19 머리와 같음): 주석의 원본 5장 = 기획서 31.5, 9장 = 31.9, 13장 = 31.19, 2.x = 31.2.x, 16장 R1 = 29장 S8, 16장 W1 = 29장 S10, spec_patch = 기획서 9장과 23장
class PupRoomAudio(private val ctx: Context, prefs: PupAudioPrefs, night: () -> Boolean) {
    val gate = PupAudioGate(ctx, prefs, night)
    val bgm = PupBgm(ctx, gate)
    val haptics = PupHaptics(ctx, gate)
    val ladder = TouchLadder()
    private val jingle = PupJingleFocus(ctx)
    private val main = Handler(Looper.getMainLooper())

    // 잠든 상태(2.9, POLICY:asleep). 깨운 뒤 첫 call -6, 그 뒤 동작 소리 -6, 다시 잠들 때 yawn 생략, 첫 숨 -6
    var asleep = false
        private set
    private var wokenTonight = false
    private var firstBreathAfterWake = false
    private var level = 0
    private var dressPending: Runnable? = null

    init {
        PupSounds.init(gate, PupCueTable.all)
        gate.onOtherMusicChanged = { bgm.onOtherMusic(it) }
        gate.onRingerChanged = { mode -> if (mode != android.media.AudioManager.RINGER_MODE_NORMAL) bgm.onRingerMuted() }   // 일반으로 돌아와도 다시 켜지 않음
    }

    /** 키우기 탭으로 바뀌는 순간 */
    fun onTabSelected(level: Int) { this.level = level; PupSounds.preload(ctx, level) }

    /** 방 첫 프레임이 그려진 뒤(U19). POLICY:oneEntrySound: 진입 소리는 하나만.
     *  산책 기록이 있으면 walked 클립(목줄, 발소리, PupWalked가 marker로 남), 그때 call은 내지 않음. 없고 오늘 첫 진입이면 call(또는 call_b) */
    fun onRoomShown(level: Int, firstEver: Boolean) {
        this.level = level
        gate.onEnterRoom()
        if (gate.night()) bgm.enterNight(rawUri(ctx, PupCueTable.night))
        else bgm.enter(rawUri(ctx, PupCueTable.bgmFor(level)), firstEver)
    }

    /** 진입 클립 고르기. 반환값은 앱이 틀 클립 이름(null이면 진입 클립 없음). 소리는 그 클립 marker가 냄.
     *  dayOfMonth = pup_me.day(한국 시각 game_day)의 일. 기기 날짜를 쓰지 않음.
     *  zoomed = stage ≥ 3이고 walked_since_visit.kind == RUN일 때만 true(호출 쪽에서 정함). 2단계는 늘 false */
    fun onEntry(walkedSinceVisit: Boolean, firstToday: Boolean, zoomed: Boolean, dayOfMonth: Int): String? = when {
        walkedSinceVisit -> if (zoomed) "zoom" else "walked"          // 산책 기록이 call을 대신함
        firstToday -> if (dayOfMonth % 2 == 1) "call_b" else "call"   // spec_patch: 홀수 날 call_b. 둘 다 f6 sfx:PupCall
        else -> null
    }

    /** 몸 탭. 잠들어 있으면 wake 흐름(아래 onNightTap) */
    fun onBodyTap(view: View, strokesToday: Int) {
        if (asleep) { onNightTap(view); return }
        val k = ladder.onBodyTap(strokesToday)
        haptics.play(PupHaptic.Tap, view, k)
    }

    /** 밤에 자는 스댕이를 탭(spec_patch 5): 탭 순간 PupTouchPlain + Tap 진동 -> wake 1.6초 -> call.
     *  call은 call 클립 f6 marker가 -6 dB로 냄(runner.extraGainDb = -6). 16장 결정 W1: wake 시작으로 당길지 */
    fun onNightTap(view: View) {
        PupSounds.play("PupTouchPlain", gainDb = 0f)
        haptics.play(PupHaptic.Tap, view)
        asleep = false
        wokenTonight = true
    }

    /** 깨운 뒤 동작 소리(먹기, 놀기, 꾸미기)는 -6. FrameCueRunner.extraGainDb에 이 값을 넣음 */
    fun onActionWhileAsleep(): Float = if (gate.night() && wokenTonight) -6f else 0f

    /** 다시 잠들 때. 깨운 적이 있으면 yawn을 건너뛰고 sleep으로, 첫 숨은 -6. 반환값 true면 yawn 클립을 틂 */
    fun onFallAsleep(): Boolean {
        asleep = true
        firstBreathAfterWake = wokenTonight
        return !wokenTonight
    }

    /** sleep_loop 바퀴마다 runner.extraGainDb에 넣을 값 */
    fun breathGainDb(): Float = if (firstBreathAfterWake) { firstBreathAfterWake = false; -6f } else 0f

    /** 단계 오름 무대 열림(S0). POLICY:multiStep: 두 단계 한 번에 오르면 최종 단계 하나만 무대와 징글.
     *  새 단계 큐를 여기서 미리 올림(무대 2초 넘게 열려 있음). 징글은 levelup 클립 f2 marker가 냄 */
    fun onLevelUp(levels: List<Int>) {
        val to = levels.maxOrNull() ?: return
        level = to
        PupSounds.preload(ctx, to)
        bgm.duck(PupBgm.Duck.STAGE, 300)
        jingle.during(gate.otherMusic(), 2_900) {}
    }

    @Deprecated("onLevelUp(levels)를 씀") fun onStageOpen() = onLevelUp(listOf(level))

    fun onStageClose(newLevel: Int, newTrack: Int?) {
        PupSounds.preload(ctx, newLevel)                                 // 무대 동안 빠진 큐가 있으면 한 번 더
        if (newTrack != null) { bgm.unduck(PupBgm.Duck.STAGE, 0); bgm.crossTo(rawUri(ctx, newTrack)) }
        else bgm.unduck(PupBgm.Duck.STAGE, 1000)
    }

    /** 꾸미기 미리보기. POLICY:lastOnly: 400ms 안에 넘긴 것은 마지막 선택만 소리. Lv.1은 PupTouchPlain */
    fun onDressPreview(item: String, playClip: (String) -> Unit) {
        dressPending?.let(main::removeCallbacks)
        dressPending = Runnable {
            if (level <= 1) PupSounds.play("PupTouchPlain") else playClip(item)   // dress 클립 f4 sfx:PupDress
        }.also { main.postDelayed(it, 400) }
    }

    /** 졸업: 응답 S0에 부르고, 267ms 뒤 징글, 400ms 뒤 bring */
    fun onGraduateStage() {
        bgm.pauseForGraduate()
        main.postDelayed({
            jingle.during(gate.otherMusic(), 3_400) { PupSounds.play("PupGraduate") }
        }, 267)
    }

    fun onSheet(open: Boolean) = if (open) bgm.duck(PupBgm.Duck.SHEET, 200) else bgm.unduck(PupBgm.Duck.SHEET, 600)
    fun onStop() { bgm.onStop(); PupSounds.onStop() }
    fun onStart() { bgm.onStart(); PupSounds.onStart() }
    fun onBack() { bgm.onBack(); gate.onLeaveRoom(); PupSounds.release() }
}
