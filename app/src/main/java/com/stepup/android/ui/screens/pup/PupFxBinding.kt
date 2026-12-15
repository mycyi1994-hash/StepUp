package com.stepup.android.ui.screens.pup

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.stepup.android.core.ServiceLocator
import com.stepup.android.ui.screens.pup.anim.LocalPupAnimConfig
import com.stepup.android.ui.screens.pup.anim.PupAnimConfig
import com.stepup.android.ui.screens.pup.sound.PupCueTable
import com.stepup.android.ui.screens.pup.sound.PupFxEngine
import com.stepup.android.ui.screens.pup.sound.PupSounds
import com.stepup.android.ui.screens.pup.sound.rawUri
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle

/**
 * 화면의 [PupFx] 이름을 소리 엔진([PupFxEngine] — 기획서 31.19)에 잇는다.
 * 로티 marker 로 나는 소리(call · hello · walked · 단계 오름 징글)는 클립이 내므로 여기서는 무대 · 배경음만 다룬다.
 */
private class EngineFx(private val engine: PupFxEngine, private val context: android.content.Context) : PupFx {
    private var shownStage: Int? = null

    override fun cue(name: String, stage: Int?) {
        when (name) {
            // 클립 marker 가 소리를 낸다(31.5 POLICY:oneEntrySound) — 두 번 울리지 않게
            PupCue.CALL, PupCue.HELLO_BABY, PupCue.WALKED -> Unit
            PupCue.LEVEL_UP -> engine.room.onLevelUp(listOfNotNull(stage))
            PupCue.GRADUATE -> engine.room.onGraduateStage()
            PupCue.TOUCH -> engine.touch(0)
            else -> engine.cue(name)
        }
    }

    override fun marker(name: String, stage: Int) {
        engine.marker(name)
    }

    override fun marker(name: String, stage: Int, autonomous: Boolean) {
        engine.marker(name, autonomous)
    }

    override fun haptic(name: String) {
        engine.haptic(
            when (name) {
                "claim" -> "Claim"
                "levelup" -> "LevelRise"
                "graduate" -> "GradRise"
                "error" -> "Reject"
                "place" -> "Place"
                "name" -> "Name"
                else -> "Tap"
            },
        )
    }

    private var shownNight = false

    override fun room(stage: Int?, night: Boolean) {
        if (stage == null) {
            if (shownStage != null) engine.room.onBack()
            shownStage = null
            return
        }
        val before = shownStage
        val wasNight = shownNight
        shownStage = stage
        shownNight = night
        engine.room.onTabSelected(stage)
        when {
            before == null -> engine.room.onRoomShown(stage, firstEver = false)
            night && !wasNight -> engine.room.bgm.dayToNight { engine.room.bgm.enterNight(rawUri(context, PupCueTable.night)) }
            before != stage && !night -> engine.room.onStageClose(stage, PupCueTable.bgmFor(stage))
        }
    }

    /** 설정에서 효과음 · 배경음을 끄면 그 자리에서 멈춘다(다시 켜면 다음 진입부터) */
    fun prefsChanged(sounds: Boolean, ambience: Boolean) {
        if (shownStage != null && (!sounds || !ambience)) engine.room.bgm.onRingerMuted()
    }

    override fun duck(on: Boolean) {
        engine.room.onSheet(on)
    }
}

/** 새 키우기 화면 전체를 감싼다 — 소리 엔진 하나 · 앱이 뒤로 가면 배경음 멈춤 · 로티 밤 느림과 sound_lead */
@Composable
fun PupFxProvider(night: Boolean, soundLead: Int?, stage: Int = 1, content: @Composable () -> Unit) {
    val context = LocalContext.current
    val view = LocalView.current
    val nightNow = rememberUpdated(night)
    // 설정을 먼저 읽는다 — 기본값(소리 켬)으로 배경음 · 포커스를 잡지 않게
    val exp by ServiceLocator.userPrefs.experience.collectAsStateWithLifecycle(initialValue = null)
    val first = exp ?: return
    val engine = remember { PupFxEngine(context, view) { nightNow.value }.also { it.updatePrefs(first) } }
    val fx = remember(engine) { EngineFx(engine, context.applicationContext) }
    LaunchedEffect(exp) {
        exp?.let { engine.updatePrefs(it); fx.prefsChanged(it.sounds, it.ambience) }
    }
    LaunchedEffect(engine, stage) { PupSounds.preload(context.applicationContext, stage.coerceIn(1, 7)) }
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner, engine) {
        // 붙일 때 다시 오는 ON_START 는 건너뛴다(진입 전 음악 · 포커스를 잡지 않게) — 한 번 뒤로 간 뒤의 START 만
        var stopped = false
        val obs = LifecycleEventObserver { _, ev ->
            when (ev) {
                Lifecycle.Event.ON_STOP -> { stopped = true; engine.room.onStop() }
                Lifecycle.Event.ON_START -> if (stopped) engine.room.onStart()
                else -> Unit
            }
        }
        owner.lifecycle.addObserver(obs)
        onDispose {
            owner.lifecycle.removeObserver(obs)
            fx.room(null, false)
            engine.room.bgm.release()   // 방을 한 번도 보이지 않은 길(처음 시작)도 플레이어를 놓는다
        }
    }
    val cfg = if (soundLead != null) PupAnimConfig(soundLead = soundLead, night = night) else PupAnimConfig(night = night)
    CompositionLocalProvider(LocalPupFx provides fx, LocalPupAnimConfig provides cfg, content = content)
}

private class Box<T>(var value: T)

@Composable
private fun <T> rememberUpdated(v: T): Box<T> {
    val b = remember { Box(v) }
    b.value = v
    return b
}
