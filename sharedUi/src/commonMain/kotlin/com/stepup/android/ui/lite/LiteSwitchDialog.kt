package com.stepup.android.ui.lite

import com.stepup.android.core.AppServices
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.stepup.ui.res.*
import com.stepup.android.domain.lite.Edition
import com.stepup.android.ui.components.LockCover
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable

/**
 * 판 바꾸기 확인(라이트 시안 21) — 가운데 창: 판 딱지 · "PRO 계정으로 들어갈까요?" · 남는 것 한 줄 · 들어가기 · 취소.
 * 계정은 따로라 아무것도 옮기지 않는다(기록 · 포인트 · 신발은 그 판 계정에 그대로). PRO 내 정보의 "LITE 계정으로 바꾸기"도 같은 창이다.
 * 달리는 중 · 함께 뛰기가 출발한 동안은 바꾸지 않고 그 까닭만 보인다(LiteSwitch.blocked — 창이 열린 동안 계속 본다).
 */
@Composable
fun LiteSwitchDialog(target: Edition, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    // 잠금 화면 덮개가 덮고 있으면 창을 띄우지 않는다(LockCover)
    if (LockCover.hidesWindows()) return
    // 창이 열린 동안 러닝 · 함께 뛰기 출발을 계속 본다 — 처음 한 번만 읽으면 창을 연 뒤 출발한 러닝에도 "들어가기"가 눌렸다(2026-12-01 점검)
    val run by com.stepup.android.core.AppServices.run.state.collectAsState()
    val party by AppServices.crewRepository.party.collectAsState()
    val blocked = LiteSwitch.blocked(run.isActive, party.phase)
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        LiteSwitchCard(target, running = blocked, onConfirm = { if (!blocked) onConfirm() }, onDismiss = onDismiss)
    }
}

/** 창 안 — 상태 없는 그림(화면 캡처 검사가 바로 그린다) */
@Composable
fun LiteSwitchCard(target: Edition, running: Boolean, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    val c = Lite.colors
    val toPro = target == Edition.PRO
    val shape = RoundedCornerShape(28.dp)
    Column(
        Modifier.padding(horizontal = 24.dp).widthIn(max = 380.dp).fillMaxWidth()
            .clip(shape).background(c.panel, shape).border(2.dp, c.text.copy(alpha = if (c.dark) .25f else .9f), shape)
            .padding(start = 24.dp, end = 24.dp, top = 26.dp, bottom = 12.dp).testTag("lite-switch"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        EditionBadge(target)
        Spacer(Modifier.height(14.dp))
        Text(
            stringResource(if (toPro) Res.string.lsh_to_pro_title else Res.string.lsh_to_lite_title),
            style = liteText(22.sp, c.text, FontWeight.Bold, 1.3f), textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(8.dp))
        Text(
            stringResource(
                when {
                    running -> Res.string.lsh_switch_running
                    toPro -> Res.string.lsh_to_pro_body
                    else -> Res.string.lsh_to_lite_body
                },
            ),
            style = liteText(15.sp, c.label, FontWeight.SemiBold, 1.45f), textAlign = TextAlign.Center,
            modifier = Modifier.semantics { if (running) liveRegion = LiveRegionMode.Polite },
        )
        Spacer(Modifier.height(20.dp))
        val enter = stringResource(Res.string.lsh_enter)
        Box(
            Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(CircleShape)
                .background(if (running) c.muted else c.navyTop)
                .border(2.dp, Color.White.copy(alpha = .4f), CircleShape)
                .feedbackClickable(enabled = !running, onClick = onConfirm).testTag("lite-switch-confirm"),
            contentAlignment = Alignment.Center,
        ) {
            Text(enter, style = liteText(18.sp, Color.White, FontWeight.Bold))
        }
        Box(
            Modifier.fillMaxWidth().heightIn(min = 48.dp).feedbackClickable(cue = FeedbackCue.Back, onClick = onDismiss)
                .testTag("lite-switch-cancel"),
            contentAlignment = Alignment.Center,
        ) {
            Text(stringResource(Res.string.lsh_cancel), style = liteText(15.sp, c.label, FontWeight.SemiBold))
        }
    }
}

/** 판 딱지 — PRO 금빛 · LITE 파랑 */
@Composable
fun EditionBadge(edition: Edition, modifier: Modifier = Modifier, large: Boolean = true) {
    val c = Lite.colors
    val pro = edition == Edition.PRO
    Box(
        modifier.clip(CircleShape).background(if (pro) c.gold else c.blue)
            .padding(horizontal = if (large) 16.dp else 10.dp, vertical = if (large) 6.dp else 3.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            stringResource(if (pro) Res.string.lsh_badge_pro else Res.string.lsh_badge_lite),
            style = liteText(if (large) 15.sp else 12.sp, if (pro) Color(0xFF0E1424) else Color.White, FontWeight.Bold, 1.15f),
        )
    }
}
