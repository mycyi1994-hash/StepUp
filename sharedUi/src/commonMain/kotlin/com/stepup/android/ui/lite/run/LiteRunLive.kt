package com.stepup.android.ui.lite.run

import com.stepup.android.ui.components.SystemBackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.pluralStringResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.LiteRunText
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.HoldBubble
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.LocalFeedback
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** 번개러닝에서 함께 달리는 사람 한 줄(시안 11) — [km] 는 위치 공유를 켠 사람만 · 나, [goalKm] 은 대기실에서 고른 거리 */
internal data class LiteRunner(val id: String, val name: String, val me: Boolean, val km: Double?, val goalKm: Double?)

/** 달리는 중 화면이 그리는 값 — 러닝 서비스 상태에서 만든다(LiteRunScreen) */
internal data class LiteLiveUi(
    val paused: Boolean,
    val elapsedSec: Long,
    val km: Double,
    val steps: Int,
    /** 번개러닝(시안 11)이면 함께 달리는 사람 · 내 목표. 혼자면 빈 목록 · null */
    val flash: Boolean = false,
    val flashCount: Int = 1,
    val goalKm: Double? = null,
    val runners: List<LiteRunner> = emptyList(),
    /** 위치 꺼짐 · 오래 멈춤 · 과속 같은 한 줄 */
    val notice: String? = null,
    val noticeWarn: Boolean = false,
    val saving: Boolean = false,
    val saveFailed: Boolean = false,
)

/**
 * 라이트 달리는 중(시안 04 · 05 · 11) — 지도가 크게, 시간 · 거리 · 페이스 · 걸음(번개는 목표), 트랙 위 스댕이(번개는 함께 달리는 사람),
 * 아래 일시정지 · 정지. SUP · 신발 내구도 · 아이템 · 운은 없다.
 *
 * 정지(빨간 네모)는 1초 꾹 누르면 끝나고, 짧게 누르면 멈춘다(멈춘 화면의 "꾹 눌러서 끝내기"로 마칠 수 있다). 멈춘 화면(05)은 시간이
 * 흐려지고 스댕이가 흐려진다. 끝내면 저장이 끝날 때까지 버튼을 막고, 저장하지 못했으면 다시 저장을 묻는다.
 */
@Composable
internal fun LiteRunLiveContent(
    ui: LiteLiveUi,
    map: @Composable BoxScope.() -> Unit,
    onPause: () -> Unit,
    onResume: () -> Unit,
    onEnd: () -> Unit,
    onRetrySave: () -> Unit,
    onNotice: (() -> Unit)? = null,
) {
    val c = StepUpUi.colors
    var tip by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(tip) { if (tip != null) { delay(2_200); tip = null } }
    val holdTip = stringResource(Res.string.lite_run_hold_tip)
    // 이미 기록 중 — 뒤로 가기로 러닝을 버리지 않는다(멈추기 · 끝내기는 아래 버튼)
    SystemBackHandler { if (!ui.paused && !ui.saving) tip = holdTip }
    Box(Modifier.fillMaxSize().background(c.background).testTag("lite-run-live")) {
        Column(
            Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(horizontal = 16.dp),
        ) {
            // 머리 — 모드 칩(멈춘 동안은 비운다, 시안 05)
            Row(Modifier.fillMaxWidth().height(48.dp).padding(start = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                if (!ui.paused) {
                    LiteModeChip(
                        if (ui.flash) pluralStringResource(Res.plurals.lite_run_flash_chip, ui.flashCount, ui.flashCount) else stringResource(Res.string.lite_run_solo),
                        bolt = ui.flash,
                    )
                }
            }
            ui.notice?.let { text ->
                LiteNotice(
                    text, warn = ui.noticeWarn,
                    modifier = Modifier.align(Alignment.CenterHorizontally).padding(bottom = 6.dp)
                        .then(if (onNotice != null) Modifier.pressable(onClick = onNotice) else Modifier),
                )
            }
            // 혼자 — 지도 : 스댕이 트랙 ≈ 1.3 : 1(시안 04). 번개 — 지도가 남는 자리를 다 쓰고 함께 달리는 사람 카드는 제 높이(시안 11)
            LiteMapFrame(Modifier.fillMaxWidth().weight(if (ui.flash) 1f else 1.3f).heightIn(min = 150.dp).testTag("lite-run-map"), content = map)
            Text(
                LiteRunText.clock(ui.elapsedSec),
                style = liteNumber(if (ui.flash) 64.sp else 72.sp, if (ui.paused) c.tertiaryLabel else c.label),
                maxLines = 1,
                modifier = Modifier.align(Alignment.CenterHorizontally).padding(top = 12.dp).testTag("lite-run-time"),
            )
            Spacer(Modifier.height(12.dp))
            val distanceLabel = stringResource(Res.string.lite_run_distance)
            val paceLabel = stringResource(Res.string.lite_run_pace)
            val km = stringResource(Res.string.lite_run_km)
            LiteStats(
                listOf(
                    LiteStat(distanceLabel, LiteRunText.km(ui.km), km, tag = "lite-run-distance"),
                    LiteStat(paceLabel, LiteRunText.pace(ui.km, ui.elapsedSec) ?: "—", tag = "lite-run-pace"),
                    if (ui.flash) {
                        LiteStat(stringResource(Res.string.lite_run_goal), ui.goalKm?.let { LiteRunText.goal(it) } ?: "—", km.takeIf { ui.goalKm != null })
                    } else {
                        LiteStat(stringResource(Res.string.lite_run_steps), "${com.stepup.android.domain.formatGrouped((ui.steps).toLong())}", tag = "lite-run-steps")
                    },
                ),
            )
            Spacer(Modifier.height(10.dp))
            if (ui.flash) {
                LiteRunnersCard(ui.runners, Modifier.fillMaxWidth())
            } else {
                LitePupTrack(Modifier.fillMaxWidth().weight(1f).heightIn(min = 80.dp), muted = ui.paused)
            }
            Spacer(Modifier.height(12.dp))
            when {
                ui.saveFailed -> {
                    LiteNotice(stringResource(Res.string.lite_run_save_failed), warn = true, modifier = Modifier.align(Alignment.CenterHorizontally))
                    Spacer(Modifier.height(10.dp))
                    PrimaryButton(
                        stringResource(Res.string.lite_run_save_retry), onRetrySave,
                        Modifier.fillMaxWidth().padding(bottom = 16.dp).testTag("lite-run-save-retry"), arrow = false,
                    )
                }
                ui.saving -> PrimaryButton(
                    stringResource(Res.string.lite_run_saving), {}, Modifier.fillMaxWidth().padding(bottom = 16.dp).testTag("lite-run-saving"),
                    state = ButtonState.Loading,
                )
                ui.paused -> {
                    PrimaryButton(
                        stringResource(Res.string.lite_run_resume), onResume, Modifier.fillMaxWidth().testTag("lite-run-resume"),
                        arrow = false, cue = FeedbackCue.Resume,
                    )
                    Spacer(Modifier.height(10.dp))
                    LiteHoldToEnd(
                        onEnd = onEnd, onHint = { tip = holdTip },
                        modifier = Modifier.fillMaxWidth().padding(bottom = 16.dp),
                    )
                }
                else -> LiteRunControls(
                    onPause = onPause, onEnd = onEnd,
                    onHint = {
                        onPause()
                        tip = holdTip
                    },
                    modifier = Modifier.align(Alignment.CenterHorizontally).padding(top = 2.dp, bottom = 20.dp),
                )
            }
        }
        tip?.let { shown ->
            HoldBubble(
                shown,
                Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 104.dp).testTag("lite-run-hold-tip"),
            )
        }
    }
}

/** 함께 달리는 사람(시안 11) — 동그라미 · 이름 · 목표까지 막대 · "3.04/5". 나는 맨 위 */
@Composable
private fun LiteRunnersCard(runners: List<LiteRunner>, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    LiteCard(modifier.testTag("lite-run-runners")) {
        Column(Modifier.padding(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 12.dp)) {
            val meLabel = stringResource(Res.string.lite_run_me)
            val colors = liteColors(runners.map { it.id to it.me })
            runners.take(6).forEach { r ->
                Row(
                    Modifier.fillMaxWidth().padding(top = 10.dp).semantics(mergeDescendants = true) { },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    LitePersonDot(r.id, 28.dp, me = r.me, color = colors[r.id])
                    Spacer(Modifier.width(10.dp))
                    Text(
                        if (r.me) meLabel else r.name, style = liteText(13.sp, c.label), maxLines = 1, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.width(52.dp),
                    )
                    Spacer(Modifier.width(10.dp))
                    val f = r.km?.let { km -> r.goalKm?.takeIf { it > 0 }?.let { (km / it).toFloat().coerceIn(0f, 1f) } } ?: 0f
                    val bar = if (r.me) c.primary else colors[r.id] ?: LiteInk.person(r.id)
                    Box(
                        Modifier.weight(1f).height(8.dp).clip(RoundedCornerShape(4.dp)).background(c.fill)
                            .drawBehind { drawRect(bar, size = Size(size.width * f, size.height)) },
                    )
                    Spacer(Modifier.width(10.dp))
                    val kmText = r.km?.let { LiteRunText.km(it) } ?: "—"
                    Text(
                        r.goalKm?.let { "$kmText/${LiteRunText.goal(it)}" } ?: kmText,
                        style = liteNumber(13.sp, c.secondaryLabel), maxLines = 1,
                        modifier = Modifier.widthIn(min = 56.dp),
                        textAlign = androidx.compose.ui.text.style.TextAlign.End,
                    )
                }
            }
        }
    }
}

/**
 * 일시정지(파란 동그라미) + 정지(흰 동그라미 · 빨간 네모, 시안 04). 정지는 1초 꾹 누르면 끝나고(테두리가 빨갛게 찬다), 짧게 누르면 [onHint]
 * (멈추고 "꾹 누르면 끝나요").
 */
@Composable
private fun LiteRunControls(onPause: () -> Unit, onEnd: () -> Unit, onHint: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val scope = rememberCoroutineScope()
    val progress = remember { Animatable(0f) }
    val feedback = LocalFeedback.current
    val end by rememberUpdatedState(onEnd)
    val hint by rememberUpdatedState(onHint)
    val pauseLabel = stringResource(Res.string.lite_run_pause)
    val endLabel = stringResource(Res.string.lite_run_end)
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(28.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier.size(72.dp).pressable(onClick = onPause, cue = FeedbackCue.Pause).clip(CircleShape).background(c.primary)
                .semantics { contentDescription = pauseLabel }.testTag("lite-run-pause"),
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Rounded.Pause, null, tint = c.onPrimary, modifier = Modifier.size(32.dp))
        }
        Box(
            Modifier.size(72.dp).clip(CircleShape).background(c.card)
                .drawBehind {
                    val w = 2.dp.toPx()
                    drawCircle(LiteInk.Stop, radius = size.minDimension / 2f - w / 2f, style = androidx.compose.ui.graphics.drawscope.Stroke(w))
                    if (progress.value > 0f) {
                        drawArc(
                            LiteInk.Stop, -90f, 360f * progress.value, false,
                            topLeft = androidx.compose.ui.geometry.Offset(w * 1.5f, w * 1.5f),
                            size = Size(size.width - w * 3f, size.height - w * 3f),
                            style = androidx.compose.ui.graphics.drawscope.Stroke(w * 2f),
                        )
                    }
                }
                .semantics {
                    role = Role.Button
                    contentDescription = endLabel
                    onClick(label = pauseLabel) { hint(); true }
                    onLongClick(label = endLabel) { end(); true }
                }
                .pointerInput(Unit) {
                    detectTapGestures(onPress = {
                        feedback?.play(FeedbackCue.HoldEnd)
                        val job = scope.launch {
                            progress.animateTo(1f, tween(1_000, easing = LinearEasing))
                            end()
                        }
                        tryAwaitRelease()
                        if (progress.value < 1f) {
                            job.cancel()
                            feedback?.stop(FeedbackCue.HoldEnd)
                            scope.launch { progress.snapTo(0f) }
                            hint()
                        }
                    })
                }
                .testTag("lite-run-stop"),
            contentAlignment = Alignment.Center,
        ) {
            Box(Modifier.size(24.dp).clip(RoundedCornerShape(5.dp)).background(LiteInk.Stop))
        }
    }
}

/** "꾹 눌러서 끝내기"(시안 05) — 빨간 테 알약. 1초 누르면 왼쪽부터 빨갛게 차고 끝난다. 짧게 누르면 [onHint] */
@Composable
private fun LiteHoldToEnd(onEnd: () -> Unit, onHint: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val scope = rememberCoroutineScope()
    val progress = remember { Animatable(0f) }
    val feedback = LocalFeedback.current
    val end by rememberUpdatedState(onEnd)
    val hint by rememberUpdatedState(onHint)
    val label = stringResource(Res.string.lite_run_hold_end)
    val shape = RoundedCornerShape(26.dp)
    Box(
        modifier.height(52.dp).clip(shape).background(c.card)
            .drawBehind { if (progress.value > 0f) drawRect(LiteInk.StopSoft, size = Size(size.width * progress.value, size.height)) }
            .border(2.dp, LiteInk.Stop, shape)
            .semantics {
                role = Role.Button
                contentDescription = label
                onClick(label = label) { hint(); true }
                onLongClick(label = label) { end(); true }
            }
            .pointerInput(Unit) {
                detectTapGestures(onPress = {
                    feedback?.play(FeedbackCue.HoldEnd)
                    val job = scope.launch {
                        progress.animateTo(1f, tween(1_000, easing = LinearEasing))
                        end()
                    }
                    tryAwaitRelease()
                    if (progress.value < 1f) {
                        job.cancel()
                        feedback?.stop(FeedbackCue.HoldEnd)
                        scope.launch { progress.animateTo(0f, tween(200)) }
                        hint()
                    }
                })
            }
            .testTag("lite-run-hold-end"),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, style = liteText(16.sp, LiteInk.Stop, FontWeight.Bold), maxLines = 1)
    }
}

/** 지도가 아직 자리를 모를 때 — 빈 바탕(찾는 중 글은 두지 않는다, 2026-10-17 "지도 앱처럼") */
@Composable
internal fun LiteMapBlank(modifier: Modifier = Modifier) {
    Box(modifier.fillMaxSize().background(StepUpUi.colors.mapBackground))
}
