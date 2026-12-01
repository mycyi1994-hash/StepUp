package com.stepup.android.ui.lite.run

import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.core.ExternalIntents
import com.stepup.android.domain.RunEdition
import com.stepup.android.service.WalkSessionService
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.SecondaryButton
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.LocalFeedback
import com.stepup.android.ui.experience.RunFeedback
import com.stepup.android.ui.screens.walk.FreeRunStartMotion
import com.stepup.android.ui.screens.walk.RunLocationOffContent
import com.stepup.android.ui.screens.walk.RunPermissionFlow
import com.stepup.android.ui.screens.walk.locationServicesOn

/**
 * 라이트 혼자 러닝의 출발 시각표(시안 03) — 3 · 2 · 1 다음 달리는 중(04). 기록은 이 화면이 뜬 순간(메인의 "러닝 시작"을 누른 바로 뒤)
 * 한 번 켠다(프로와 같은 규칙 — [FreeRunStartMotion.RECORD_AT]). 숫자는 그 위에 보이기만 한다. 앱을 떠났다 돌아오면 숫자를
 * 이어 세지 않고 바로 달리는 중으로 — 그동안 기록은 이미 돌았다.
 */
internal object LiteStartMotion {
    const val RECORD_AT = FreeRunStartMotion.RECORD_AT
    const val STEP_MS = FreeRunStartMotion.STEP_MS

    /** 1 을 다 보인 때 — 여기서 달리는 중으로 넘어간다 */
    const val END_AT = 3 * STEP_MS

    /** 기록을 켜고 이만큼 지나도 러닝이 켜지지 않으면 거둔다 */
    const val START_TIMEOUT_MS = FreeRunStartMotion.START_TIMEOUT_MS

    /** 한 프레임에 나아가는 시간의 상한 — 멈췄다 돌아온 첫 프레임이 숫자를 건너뛰지 않게 */
    const val MAX_FRAME_MS = FreeRunStartMotion.MAX_FRAME_MS

    /** t(ms)에 보일 숫자 — 3 · 2 · 1 */
    fun digitAt(t: Long): Int = (3 - (t.coerceAtLeast(0) / STEP_MS)).toInt().coerceIn(1, 3)

    /** 연출 도중 앱을 떠났다 돌아왔다 — 숫자를 이어 세지 않는다 */
    fun afterAway(t: Long): Long = maxOf(t, END_AT)

    /** 달리는 중으로 넘어갈까 — 다 셌고 러닝이 실제로 켜졌다 */
    fun done(t: Long, active: Boolean): Boolean = active && t >= END_AT

    /** 거둘까 — 서비스가 시작을 거절했거나(끝나지 않은 러닝 · 저장 공간) 오래 켜지지 않았다 */
    fun failed(t: Long, active: Boolean, refused: Boolean): Boolean = !active && (refused || t >= START_TIMEOUT_MS)
}

/** 3 · 2 · 1 그림(시안 03) — 파란 빛 바탕 · 스댕이 동그라미 · 큰 숫자. 시각만 받아 그린다 */
@Composable
internal fun LiteCountdownStage(digit: Int, modifier: Modifier = Modifier) {
    Box(
        modifier.fillMaxSize()
            .background(Color(0xFF0B1033))
            // 연출 동안 아래 화면을 누르지 않게
            .pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent() } }
            .testTag("lite-run-countdown"),
    ) {
        LiteGlow()
        Column(
            Modifier.align(Alignment.Center),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            LitePupCircle(170.dp, ring = Color.White.copy(alpha = .85f), ringWidth = 5.dp)
            Spacer(Modifier.height(26.dp))
            Text(
                digit.toString(), style = liteNumber(150.sp, Color.White), textAlign = TextAlign.Center,
                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }.testTag("lite-run-countdown-digit"),
            )
        }
    }
}

/** 바탕 빛 — 시안의 radial-gradient(circle at 50% 42%, #4B63E8 0, #1E2A86 50%, #0B1033 100%) */
@Composable
private fun LiteGlow() {
    androidx.compose.foundation.Canvas(Modifier.fillMaxSize()) {
        val c = Offset(size.width / 2f, size.height * 0.42f)
        val r = maxOf(size.width, size.height) * 0.75f
        drawRect(
            Brush.radialGradient(0f to Color(0xFF4B63E8), 0.5f to Color(0xFF1E2A86), 1f to Color(0xFF0B1033), center = c, radius = r),
        )
    }
}

/**
 * 3 · 2 · 1 의 주인 — 화면이 뜨면 [onStartSession] 으로 기록을 한 번 켜고(그 순간 앱이 앞에 있다 — 서비스를 켤 수 있다), 숫자를 센다.
 * 다 셌고 러닝이 켜졌으면 [onFinished], 거절 · 시간 초과면 [onFailed]. 뒤로 가기는 막는다(이미 기록 중이다 — 달리는 중 화면에서 멈춘다).
 */
@Composable
internal fun LiteStartSequence(
    sessionActive: Boolean,
    startRefusals: Int,
    onStartSession: () -> Boolean,
    onFinished: () -> Unit,
    onFailed: () -> Unit,
) {
    var clock by rememberSaveable { mutableLongStateOf(LiteStartMotion.RECORD_AT) }
    var requested by rememberSaveable { mutableStateOf(false) }
    var refusalsAtStart by rememberSaveable { mutableIntStateOf(0) }
    val active by rememberUpdatedState(sessionActive)
    val refusals by rememberUpdatedState(startRefusals)
    val start by rememberUpdatedState(onStartSession)
    val finished by rememberUpdatedState(onFinished)
    val failed by rememberUpdatedState(onFailed)
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val feedback = LocalFeedback.current

    LaunchedEffect(Unit) {
        if (!requested) {
            // 이미 달리는 라이트 러닝으로 돌아왔다 — 숫자를 다시 보이지 않는다
            if (active) {
                finished()
                return@LaunchedEffect
            }
            requested = true
            refusalsAtStart = refusals
            if (!start()) {
                failed()
                return@LaunchedEffect
            }
        }
        var last = withFrameNanos { it }
        var away = false
        var shown = -1
        while (true) {
            val now = withFrameNanos { it }
            val step = ((now - last) / 1_000_000L).coerceIn(0L, LiteStartMotion.MAX_FRAME_MS)
            last = now
            if (!lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) {
                away = true
                continue
            }
            if (away) {
                away = false
                clock = LiteStartMotion.afterAway(clock)
            }
            clock += step
            val digit = LiteStartMotion.digitAt(clock)
            if (digit != shown && clock < LiteStartMotion.END_AT) {
                shown = digit
                feedback?.play(FeedbackCue.Countdown)
            }
            when {
                LiteStartMotion.done(clock, active) -> {
                    finished()
                    return@LaunchedEffect
                }
                LiteStartMotion.failed(clock, active, refusals != refusalsAtStart) -> {
                    failed()
                    return@LaunchedEffect
                }
            }
        }
    }
    // 이미 기록 중 — 뒤로 가기는 달리는 중 화면의 일이다(멈추기 · 끝내기)
    BackHandler { }
    LiteCountdownStage(LiteStartMotion.digitAt(clock))
}

/** 시작 화면이 지나는 차례 — 남은 러닝 확인 → 권한 → 위치 기능 → 3 · 2 · 1 */
private enum class LiteStartStep { Recovery, Check, LocationOff, Countdown }

/**
 * 라이트 혼자 러닝 출발(LiteRunRoutes.START) — 신발 점검은 없다(라이트 신발은 능력치가 없다). 프로 자유 러닝과 같은 권한 안내(걸음 ·
 * 정확한 위치 · 알림)와 휴대폰 위치 기능 확인을 지난 뒤, 3 · 2 · 1 이 뜨는 순간 기록을 켠다(edition = LITE).
 * 이미 라이트 러닝이 달리는 중이면 바로 [onRunning]. 프로 러닝이 달리는 중이면 알리고 돌아간다(두 판의 러닝을 겹쳐 켜지 않는다).
 * 앱이 죽어 남은 러닝이 있으면 먼저 이어 달릴지 · 끝낼지 묻는다 — 남긴 판(라이트 · 프로) 그대로 되살린다.
 */
@Composable
internal fun LiteRunStartScreen(onRunning: () -> Unit, onCancel: () -> Unit) {
    val context = LocalContext.current
    val session by WalkSessionService.state.collectAsStateWithLifecycle()
    val refusals by WalkSessionService.startRefusals.collectAsStateWithLifecycle()
    val recovery by WalkSessionService.recovery.collectAsStateWithLifecycle()
    var step by rememberSaveable { mutableStateOf(LiteStartStep.Recovery) }
    val running by rememberUpdatedState(onRunning)
    val cancel by rememberUpdatedState(onCancel)
    val otherRun = stringResource(R.string.lite_run_other_active)
    val startFailed = stringResource(R.string.run_start_failed)
    RunFeedback()

    LaunchedEffect(Unit) {
        val now = WalkSessionService.state.value
        when {
            now.isActive && now.lite -> running()
            now.isActive -> {
                Toast.makeText(context, otherRun, Toast.LENGTH_LONG).show()
                cancel()
            }
            step == LiteStartStep.Recovery -> {
                WalkSessionService.checkRecovery()
                if (WalkSessionService.recovery.value == null) step = LiteStartStep.Check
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
                            WalkSessionService.recover(context, finish = false)
                            running()
                        },
                        onFinish = {
                            WalkSessionService.recover(context, finish = true)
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
                BackHandler { cancel() }
                RunLocationOffContent(
                    title = stringResource(R.string.lite_run_solo),
                    onBack = cancel,
                    onOpenSettings = { ExternalIntents.openLocationSettings(context) },
                )
            }
            LiteStartStep.Countdown -> LiteStartSequence(
                sessionActive = session.isActive && session.lite,
                startRefusals = refusals,
                onStartSession = {
                    // 앱이 화면에 있을 때만 불린다 — 서비스를 켜지 못하면 시작하지 않은 것으로 거둔다
                    runCatching { WalkSessionService.start(context, edition = RunEdition.LITE) }.isSuccess
                },
                onFinished = running,
                onFailed = {
                    // 끝나지 않은 러닝 묻기 · 저장 공간 안내는 서비스가 띄운다 — 여기는 거두고 돌아간다
                    if (WalkSessionService.recovery.value == null) Toast.makeText(context, startFailed, Toast.LENGTH_LONG).show()
                    cancel()
                },
            )
        }
    }
}

/** 앱이 꺼져 멈춘 채 남은 러닝 — 이어 달리기 · 여기서 끝내기(남긴 판 그대로 되살린다) */
@Composable
internal fun LiteRecoverySheet(lite: Boolean, onResume: () -> Unit, onFinish: () -> Unit, onDismiss: () -> Unit) {
    val c = StepUpUi.colors
    RunSheet(onDismiss = onDismiss, modifier = Modifier.testTag("lite-run-recovery")) {
        Text(
            stringResource(R.string.lite_run_recovery_title), style = liteText(21.sp, c.label, androidx.compose.ui.text.font.FontWeight.Bold),
            modifier = Modifier.fillMaxWidth(),
        )
        Spacer(Modifier.height(8.dp))
        Text(
            stringResource(if (lite) R.string.lite_run_recovery_body else R.string.lite_run_recovery_body_pro),
            style = liteText(15.sp, c.secondaryLabel, androidx.compose.ui.text.font.FontWeight.Medium),
            modifier = Modifier.fillMaxWidth(),
        )
        Spacer(Modifier.height(20.dp))
        // 프로에서 남은 러닝은 라이트에서 이어 달리지 않는다(프로 러닝 화면이 없다) — 저장만
        if (lite) {
            PrimaryButton(
                stringResource(R.string.lite_run_recovery_resume), onResume, Modifier.fillMaxWidth().testTag("lite-run-recovery-resume"),
                arrow = false,
            )
            Spacer(Modifier.height(10.dp))
        }
        SecondaryButton(
            stringResource(R.string.lite_run_recovery_finish), onFinish, Modifier.fillMaxWidth().padding(bottom = 4.dp)
                .testTag("lite-run-recovery-finish"),
        )
    }
}
