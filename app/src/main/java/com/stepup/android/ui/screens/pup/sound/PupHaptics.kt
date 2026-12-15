package com.stepup.android.ui.screens.pup.sound

// 장 번호 대응(기획서 31.19 머리와 같음): 주석의 원본 5장 = 기획서 31.5, 9장 = 31.9, 13장 = 31.19, 2.x = 31.2.x, 16장 R1 = 29장 S8, 16장 W1 = 29장 S10, spec_patch = 기획서 9장과 23장
// 스댕이 진동. API 31 이상은 VibrationEffect.Composition, 아래는 HapticFeedbackConstants
// addPrimitive의 delay는 앞 프리미티브가 끝난 뒤부터 셈 -> delay = 목표 시각 - 앞 프리미티브 끝 시각(getPrimitiveDurations로 기기에서 읽음)
// THUD는 API 31. 기기가 THUD를 못 내면 CLICK 크기 x0.86(0.7 -> 0.6)
// 매니페스트에 android.permission.VIBRATE

import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.VibrationEffect.Composition.PRIMITIVE_CLICK
import android.os.VibrationEffect.Composition.PRIMITIVE_QUICK_RISE
import android.os.VibrationEffect.Composition.PRIMITIVE_THUD
import android.os.VibrationEffect.Composition.PRIMITIVE_TICK
import android.os.Vibrator
import android.os.VibratorManager
import android.content.Context
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.annotation.RequiresApi

data class Prim(val id: Int, val scale: Float, val atMs: Int)   // atMs: 큐 0 기준 목표 시각
enum class Fb { TICK, CONFIRM, REJECT, NONE }

enum class PupHaptic(val seq: List<Prim>, val fb: Fb, val fbAtMs: Int = 0) {
    Tap(listOf(Prim(PRIMITIVE_TICK, 0.5f, 0)), Fb.TICK),
    Claim(listOf(Prim(PRIMITIVE_CLICK, 0.7f, 0), Prim(PRIMITIVE_TICK, 0.4f, 60), Prim(PRIMITIVE_TICK, 0.6f, 140)), Fb.CONFIRM),
    BallPick(listOf(Prim(PRIMITIVE_THUD, 0.7f, 0), Prim(PRIMITIVE_THUD, 0.49f, 167), Prim(PRIMITIVE_CLICK, 0.7f, 367)), Fb.CONFIRM, 367),
    Stamp(listOf(Prim(PRIMITIVE_THUD, 0.7f, 0)), Fb.CONFIRM),
    Medal(listOf(Prim(PRIMITIVE_CLICK, 0.7f, 0), Prim(PRIMITIVE_TICK, 0.5f, 67), Prim(PRIMITIVE_TICK, 0.7f, 133)), Fb.CONFIRM),
    Card(listOf(Prim(PRIMITIVE_CLICK, 0.7f, 0)), Fb.CONFIRM),
    Name(listOf(Prim(PRIMITIVE_CLICK, 0.5f, 0), Prim(PRIMITIVE_TICK, 0.4f, 167), Prim(PRIMITIVE_TICK, 0.6f, 333)), Fb.CONFIRM),
    Place(listOf(Prim(PRIMITIVE_CLICK, 0.5f, 0)), Fb.CONFIRM),
    LevelRise(listOf(Prim(PRIMITIVE_QUICK_RISE, 0.5f, 0)), Fb.NONE),
    LevelChord(listOf(Prim(PRIMITIVE_CLICK, 1.0f, 0)), Fb.CONFIRM),
    GradRise(listOf(Prim(PRIMITIVE_QUICK_RISE, 0.7f, 0)), Fb.NONE),
    GradChord(listOf(Prim(PRIMITIVE_CLICK, 1.0f, 0)), Fb.CONFIRM),
    HighFive(listOf(Prim(PRIMITIVE_CLICK, 0.7f, 0)), Fb.CONFIRM),
    Reject(emptyList(), Fb.REJECT),
}

class PupHaptics(ctx: Context, private val gate: PupAudioGate) {
    private val vib: Vibrator = if (Build.VERSION.SDK_INT >= 31)
        ctx.getSystemService(VibratorManager::class.java).defaultVibrator
    else @Suppress("DEPRECATION") ctx.getSystemService(Vibrator::class.java)
    private val main = Handler(Looper.getMainLooper())

    /** scale: 하루 4번째 쓰다듬기부터 0.7 */
    fun play(h: PupHaptic, view: View, scale: Float = 1f) {
        when (gate.ringer) {
            AudioManager.RINGER_MODE_SILENT -> { constant(h.fb)?.let { at(h.fbAtMs) { view.performHapticFeedback(it) } }; return }
            AudioManager.RINGER_MODE_VIBRATE -> {
                val c = when (h) {
                    PupHaptic.Tap -> HapticFeedbackConstants.CLOCK_TICK
                    // 받기 다섯 가지(미션, 쌓인 공, 과제, 도장, 카드)와 이름 저장, 단계 오름, 졸업은 CONFIRM (docs 1204, 지적 13)
                    PupHaptic.Claim, PupHaptic.BallPick, PupHaptic.Medal, PupHaptic.Stamp, PupHaptic.Card, PupHaptic.Name,
                    PupHaptic.LevelChord, PupHaptic.GradChord -> confirm()
                    PupHaptic.Reject -> reject()
                    else -> null
                }
                c?.let { view.performHapticFeedback(it) }
                return
            }
        }
        val effect = if (Build.VERSION.SDK_INT >= 31 && h.seq.isNotEmpty()) compose(h.seq, scale) else null
        if (effect == null) { constant(h.fb)?.let { at(h.fbAtMs) { view.performHapticFeedback(it) } }; return }
        if (Build.VERSION.SDK_INT >= 33)
            vib.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
        else vib.vibrate(effect)
    }

    // id 는 모두 Composition.PRIMITIVE_* 값(PupHaptic 표) — 목록을 펼쳐 넘겨 lint 가 따라가지 못한다
    @android.annotation.SuppressLint("WrongConstant")
    @RequiresApi(31)
    private fun compose(seq: List<Prim>, k: Float): VibrationEffect? {
        val thudOk = vib.areAllPrimitivesSupported(PRIMITIVE_THUD)
        val s = seq.map { if (it.id == PRIMITIVE_THUD && !thudOk) it.copy(id = PRIMITIVE_CLICK, scale = it.scale * 0.86f) else it }
        if (!vib.areAllPrimitivesSupported(*s.map { it.id }.distinct().toIntArray())) return null
        val dur = vib.getPrimitiveDurations(*s.map { it.id }.toIntArray())
        val c = VibrationEffect.startComposition()
        var t = 0                                            // 앞 프리미티브가 끝나는 시각
        s.forEachIndexed { i, p ->
            val delay = maxOf(0, p.atMs - t)
            c.addPrimitive(p.id, (p.scale * k).coerceIn(0f, 1f), delay)
            t += delay + dur[i]
        }
        return c.compose()
    }

    private fun at(ms: Int, f: () -> Unit) { if (ms <= 0) f() else main.postDelayed(f, ms.toLong()) }
    private fun confirm() = if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY
    private fun reject() = if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.REJECT else null
    private fun constant(fb: Fb): Int? = when (fb) {
        Fb.TICK -> HapticFeedbackConstants.CLOCK_TICK
        Fb.CONFIRM -> confirm()
        Fb.REJECT -> reject()
        Fb.NONE -> null
    }
}
