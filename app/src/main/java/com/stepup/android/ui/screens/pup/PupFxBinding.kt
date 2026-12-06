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
import com.stepup.android.ui.screens.pup.sound.PupFxEngine

/**
 * 화면의 [PupFx] 이름을 소리 엔진([PupFxEngine] — 기획서 31.19)에 잇는다.
 * 로티 marker 로 나는 소리(call · hello · walked · 단계 오름 징글)는 클립이 내므로 여기서는 무대 · 배경음만 다룬다.
 */
private class EngineFx(private val engine: PupFxEngine) : PupFx {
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

    override fun room(stage: Int?, night: Boolean) {
        if (stage == null) {
            if (shownStage != null) engine.room.onBack()
            shownStage = null
            return
        }
        val before = shownStage
        shownStage = stage
        engine.room.onTabSelected(stage)
        if (before == null) engine.room.onRoomShown(stage, firstEver = false)
        else if (before != stage) engine.room.onStageClose(stage, null)
    }

    override fun duck(on: Boolean) {
        engine.room.onSheet(on)
    }
}

/** 새 키우기 화면 전체를 감싼다 — 소리 엔진 하나 · 앱이 뒤로 가면 배경음 멈춤 · 로티 밤 느림과 sound_lead */
@Composable
fun PupFxProvider(night: Boolean, soundLead: Int?, content: @Composable () -> Unit) {
    val context = LocalContext.current
    val view = LocalView.current
    val nightNow = rememberUpdated(night)
    val engine = remember { PupFxEngine(context, view) { nightNow.value } }
    val fx = remember(engine) { EngineFx(engine) }
    LaunchedEffect(engine) { ServiceLocator.userPrefs.experience.collect { engine.updatePrefs(it) } }
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner, engine) {
        val obs = LifecycleEventObserver { _, ev ->
            when (ev) {
                Lifecycle.Event.ON_STOP -> engine.room.onStop()
                Lifecycle.Event.ON_START -> engine.room.onStart()
                else -> Unit
            }
        }
        owner.lifecycle.addObserver(obs)
        onDispose {
            owner.lifecycle.removeObserver(obs)
            fx.room(null, false)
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
