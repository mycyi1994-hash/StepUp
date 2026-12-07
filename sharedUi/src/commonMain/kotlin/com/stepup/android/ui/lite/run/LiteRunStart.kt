package com.stepup.android.ui.lite.run

import com.stepup.android.core.AppServices
import com.stepup.android.ui.components.showToast
import com.stepup.android.ui.components.SystemBackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.ExternalIntents
import com.stepup.android.domain.RunEdition
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.SecondaryButton
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.RunFeedback
import com.stepup.android.ui.screens.walk.FreeRunStartSequence
import com.stepup.android.ui.components.prewarmRunStartWordmark
import com.stepup.android.ui.screens.walk.RunLocationOffContent
import com.stepup.android.ui.screens.walk.RunPermissionFlow
import com.stepup.android.ui.screens.walk.locationServicesOn

/** 시작 화면이 지나는 차례 — 남은 러닝 확인 → 권한 → 위치 기능 → 출발 연출(3 · 2 · 1 · 0 → StepUP! → 펼침) */
private enum class LiteStartStep { Recovery, Check, LocationOff, Countdown }

/**
 * 라이트 혼자 러닝 출발(LiteRunRoutes.START) — 신발 점검은 없다(라이트 신발은 능력치가 없다). 프로 자유 러닝과 같은 권한 안내(걸음 ·
 * 정확한 위치 · 알림)와 휴대폰 위치 기능 확인을 지난 뒤, 프로와 같은 출발 연출(FreeRunStartSequence)이 뜨는 순간 기록을 켠다(edition = LITE).
 * 이미 라이트 러닝이 달리는 중이면 바로 [onRunning]. 프로 러닝이 달리는 중이면 알리고 돌아간다(두 판의 러닝을 겹쳐 켜지 않는다).
 * 앱이 죽어 남은 러닝이 있으면 먼저 이어 달릴지 · 끝낼지 묻는다 — 남긴 판(라이트 · 프로) 그대로 되살린다.
 */
@Composable
internal fun LiteRunStartScreen(onRunning: () -> Unit, onCancel: () -> Unit) {
    val context = LocalContext.current
    val session by com.stepup.android.core.AppServices.run.state.collectAsStateWithLifecycle()
    val refusals by com.stepup.android.core.AppServices.run.startRefusals.collectAsStateWithLifecycle()
    val recovery by com.stepup.android.core.AppServices.run.recovery.collectAsStateWithLifecycle()
    var step by rememberSaveable { mutableStateOf(LiteStartStep.Recovery) }
    val running by rememberUpdatedState(onRunning)
    val cancel by rememberUpdatedState(onCancel)
    val otherRun = stringResource(Res.string.lite_run_other_active)
    val startFailed = stringResource(Res.string.run_start_failed)
    RunFeedback()
    // 출발 연출의 로고 · 스댕이 그림을 미리 푼다(권한 안내를 지나는 동안)
    LaunchedEffect(Unit) { prewarmRunStartWordmark(context) }

    LaunchedEffect(Unit) {
        val now = com.stepup.android.core.AppServices.run.state.value
        when {
            now.isActive && now.lite -> running()
            now.isActive -> {
                showToast(otherRun, long = true)
                cancel()
            }
            step == LiteStartStep.Recovery -> {
                com.stepup.android.core.AppServices.run.checkRecovery()
                if (com.stepup.android.core.AppServices.run.recovery.value == null) step = LiteStartStep.Check
            }
        }
    }
    Box(Modifier.fillMaxSize().background(StepUpUi.colors.background)) {
        when (step) {
            LiteStartStep.Recovery -> {
                val left = recovery
                if (left != null) {
                    val liteLeft = left.state.edition == RunEdition.LITE
                    LiteRecoverySheet(
                        lite = liteLeft,
                        onResume = {
                            com.stepup.android.core.AppServices.run.recover(finish = false)
                            running()
                        },
                        onFinish = {
                            com.stepup.android.core.AppServices.run.recover(finish = true)
                            // 라이트 러닝이면 끝 화면으로. 프로에서 남은 러닝은 프로 기록에 저장만 하고 돌아간다(라이트 화면에 프로 결과를 그리지 않는다)
                            if (liteLeft) running() else cancel()
                        },
                        onDismiss = cancel,
                    )
                } else if (session.isActive && session.lite) {
                    LaunchedEffect(Unit) { running() }
                }
            }
            LiteStartStep.Check -> RunPermissionFlow(
                minimal = true,
                onReady = { step = if (locationServicesOn(context)) LiteStartStep.Countdown else LiteStartStep.LocationOff },
                onCancel = cancel,
                onHome = cancel,
            )
            LiteStartStep.LocationOff -> {
                // 위치 설정에서 돌아와 켜져 있으면 바로 3 · 2 · 1. 위치 기능이 꺼진 채 시작하는 길은 없다(프로와 같다)
                LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
                    if (locationServicesOn(context)) step = LiteStartStep.Countdown
                }
                SystemBackHandler { cancel() }
                RunLocationOffContent(
                    title = stringResource(Res.string.lite_run_solo),
                    onBack = cancel,
                    onOpenSettings = { ExternalIntents.openLocationSettings() },
                )
            }
            LiteStartStep.Countdown -> {
                // 프로 자유 러닝과 같은 출발(2026-12-02 사용자 "라이트랑 pro 랑 똑같이 · pro 꺼 써") — 누른 순간 기록을 켜고
                // 3 · 2 · 1 · 0 → StepUP! → 가운데에서 펼침. 펼침이 드러내는 아래 화면은 라이트의 달리는 중 화면 그대로다
                if (session.isActive && session.lite) LiteRunLiveHost(session)
                FreeRunStartSequence(
                    sessionActive = session.isActive && session.lite,
                    startRefusals = refusals,
                    onStartSession = {
                        // 앱이 화면에 있을 때만 불린다 — 서비스를 켜지 못하면 시작하지 않은 것으로 거둔다
                        runCatching { com.stepup.android.core.AppServices.run.start(edition = RunEdition.LITE) }.isSuccess
                    },
                    onFinished = running,
                    onFailed = {
                        // 끝나지 않은 러닝 묻기 · 저장 공간 안내는 서비스가 띄운다 — 여기는 거두고 돌아간다
                        if (com.stepup.android.core.AppServices.run.recovery.value == null) showToast(startFailed, long = true)
                        cancel()
                    },
                    onCancel = cancel,
                )
            }
        }
    }
}

/** 앱이 꺼져 멈춘 채 남은 러닝 — 이어 달리기 · 여기서 끝내기(남긴 판 그대로 되살린다) */
@Composable
internal fun LiteRecoverySheet(lite: Boolean, onResume: () -> Unit, onFinish: () -> Unit, onDismiss: () -> Unit) {
    val c = StepUpUi.colors
    RunSheet(onDismiss = onDismiss, modifier = Modifier.testTag("lite-run-recovery")) {
        Text(
            stringResource(Res.string.lite_run_recovery_title), style = liteText(21.sp, c.label, androidx.compose.ui.text.font.FontWeight.Bold),
            modifier = Modifier.fillMaxWidth(),
        )
        Spacer(Modifier.height(8.dp))
        Text(
            stringResource(if (lite) Res.string.lite_run_recovery_body else Res.string.lite_run_recovery_body_pro),
            style = liteText(15.sp, c.secondaryLabel, androidx.compose.ui.text.font.FontWeight.Medium),
            modifier = Modifier.fillMaxWidth(),
        )
        Spacer(Modifier.height(20.dp))
        // 프로에서 남은 러닝은 라이트에서 이어 달리지 않는다(프로 러닝 화면이 없다) — 저장만
        if (lite) {
            PrimaryButton(
                stringResource(Res.string.lite_run_recovery_resume), onResume, Modifier.fillMaxWidth().testTag("lite-run-recovery-resume"),
                arrow = false,
            )
            Spacer(Modifier.height(10.dp))
        }
        SecondaryButton(
            stringResource(Res.string.lite_run_recovery_finish), onFinish, Modifier.fillMaxWidth().padding(bottom = 4.dp)
                .testTag("lite-run-recovery-finish"),
        )
    }
}
