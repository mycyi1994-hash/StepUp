package com.stepup.android.ui.screens.pup.sound

// 장 번호 대응(기획서 31.19 머리와 같음): 주석의 원본 5장 = 기획서 31.5, 9장 = 31.9, 13장 = 31.19, 2.x = 31.2.x, 16장 R1 = 29장 S8, 16장 W1 = 29장 S10, spec_patch = 기획서 9장과 23장
// 로티 프레임 큐. 클립 JSON의 markers를 읽어 소리, 진동, 앱 그림을 그 프레임에 냄
// marker 이름 문법
//   sfx:<큐>[.<변형 번호, 1부터>]:<dB>   예: sfx:PupBallBounce:-3.1, sfx:PupCall.4:0
//   hap:<PupHaptic 이름>                  예: hap:LevelChord
//   ui:<앱 사건>                          예: ui:hideBowl, ui:heart, ui:glow, ui:title, ui:card, ui:sweep, ui:pawPrint
// 소리는 SOUND_LEAD 프레임 먼저(기기 지연 보정, 원격 설정 0~3, 기본 1). 진동과 그림은 제 프레임
// 3프레임 넘게 늦은 소리, 진동 큐는 버림. ui 큐는 늦어도 한 번은 냄(31.19.4). 처음 시작과 반복마다 처음부터 다시 셈
// 클립이 끝나기 전에 바뀌거나 취소되면 flush()가 남은 상태 ui 사건(propDrop, swapLayer, showBowl 등)을 차례대로 냄
// docs 1204 고침: 자율 행동 클립(hop_*, nudge, lookup, dig, catch, play_p, 꾸미기 흐름 안 dress 등, 사용자가 누르지 않은 움직임)은
//   bind(…, autonomous = true)로 묶음. 이때 sfx marker는 원격 설정 pup_auto_sfx가 켜졌을 때만(기본 끔, 대표 허락 뒤),
//   T1보다 6 dB 낮게(-6 덧값), 4초에 하나만 냄. hap marker는 자율 클립에서 늘 무시(원칙 1.1 2번). ui marker는 그대로

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import com.airbnb.lottie.LottieAnimationView
import com.airbnb.lottie.LottieComposition
import kotlin.math.roundToInt

sealed class FrameCue(val frame: Int) {
    class Sfx(frame: Int, val cue: String, val variant: Int?, val gainDb: Float) : FrameCue(frame)
    class Hap(frame: Int, val haptic: PupHaptic) : FrameCue(frame)
    class Ui(frame: Int, val event: String) : FrameCue(frame)
}

object PupMarkers {
    fun parse(comp: LottieComposition): List<FrameCue> = comp.markers.mapNotNull { m ->
        val f = m.startFrame.roundToInt()
        val p = m.name.trim().split(':')
        when (p.getOrNull(0)) {
            "sfx" -> {
                val idv = p.getOrNull(1)?.split('.') ?: return@mapNotNull null
                FrameCue.Sfx(f, idv[0], idv.getOrNull(1)?.toIntOrNull()?.minus(1), p.getOrNull(2)?.toFloatOrNull() ?: 0f)
            }
            "hap" -> runCatching { PupHaptic.valueOf(p[1]) }.getOrNull()?.let { FrameCue.Hap(f, it) }
            "ui" -> p.getOrNull(1)?.let { FrameCue.Ui(f, it) }
            else -> null
        }
    }.sortedBy { it.frame }
}

class FrameCueRunner(
    private val view: LottieAnimationView,
    private val haptics: PupHaptics,
    private val onUi: (String) -> Unit = {},
) {
    private var sounds: List<FrameCue.Sfx> = emptyList()
    private var others: List<FrameCue> = emptyList()
    private var nextSound = 0
    private var nextOther = 0
    var soundLead = 1                 // pup_me.client.sound_lead(economy_settings pup_sound_lead), 0~3
    var extraGainDb = 0f              // 잠든 상태에서 깨움 -6 같은 장면 값
    var hapticScale = 1f              // 하루 4번째 쓰다듬기부터 0.7
    var autoSfxOn = false             // pup_me.client.auto_sfx(economy_settings pup_auto_sfx), 기본 끔
    private var autonomous = false

    /** 클립을 바꿀 때마다 */
    fun bind(comp: LottieComposition, autonomous: Boolean = false) = bind(PupMarkers.parse(comp), autonomous)

    /** marker 없는 효과 로티(fx_ball_hop 등)는 cues.json frame_cues에서 만든 목록을 넘김 */
    fun bind(list: List<FrameCue>, autonomous: Boolean = false) {
        flush()                       // 앞 클립이 끝나기 전에 바뀌면 남은 상태 ui 사건을 먼저 냄
        this.autonomous = autonomous
        sounds = list.filterIsInstance<FrameCue.Sfx>().sortedBy { it.frame }
        others = list.filter { it !is FrameCue.Sfx }.sortedBy { it.frame }
        reset()
    }

    private fun reset() { nextSound = 0; nextOther = 0 }

    /** 클립이 끝나기 전에 바뀌거나 취소될 때. 아직 내지 않은 ui 사건을 차례대로 모두 냄(소리, 진동은 내지 않음).
     *  화면 이동과 효과(goRun, heart, pawPrint)는 취소된 클립에서 내지 않음 */
    fun flush() {
        while (nextOther < others.size) {
            val c = others[nextOther++]
            if (c is FrameCue.Ui && c.event !in NO_FLUSH) onUi(c.event)
        }
    }

    init {
        view.addAnimatorListener(object : AnimatorListenerAdapter() {
            override fun onAnimationStart(animation: Animator) = reset()
            override fun onAnimationRepeat(animation: Animator) = reset()
            override fun onAnimationCancel(animation: Animator) = flush()
        })
        view.addAnimatorUpdateListener {
            val f = view.frame
            while (nextSound < sounds.size && sounds[nextSound].frame - soundLead <= f) {
                val c = sounds[nextSound++]
                if (f - c.frame > LATE_SKIP) continue
                if (autonomous) {
                    val now = android.os.SystemClock.uptimeMillis()
                    if (!autoSfxOn || now - lastAutoSfxAt < AUTO_GAP_MS) continue
                    lastAutoSfxAt = now
                    PupSounds.playClip(c.cue, c.gainDb + extraGainDb + AUTO_DB, c.variant)
                } else PupSounds.playClip(c.cue, c.gainDb + extraGainDb, c.variant)
            }
            while (nextOther < others.size && others[nextOther].frame <= f) {
                val c = others[nextOther++]
                if (c !is FrameCue.Ui && f - c.frame > LATE_SKIP) continue   // ui는 늦어도 한 번은 냄
                when (c) {
                    is FrameCue.Hap -> if (!autonomous) haptics.play(c.haptic, view, hapticScale)
                    is FrameCue.Ui -> onUi(c.event)
                    is FrameCue.Sfx -> Unit
                }
            }
        }
    }

    companion object {
        const val LATE_SKIP = 3                // 소리와 진동에만
        val NO_FLUSH = setOf("goRun", "heart", "pawPrint")
        const val AUTO_DB = -6f                // 자율 행동 소리는 T1보다 6 dB 낮게
        const val AUTO_GAP_MS = 4_000L         // 4초에 하나
        private var lastAutoSfxAt = Long.MIN_VALUE / 2
    }
}
