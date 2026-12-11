package com.stepup.android.ui.screens.home

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsWalk
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.outlined.Timer
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.State
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.domain.RunnerLevel
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.components.ambientBreath
import com.stepup.android.ui.components.ambientClock
import com.stepup.android.ui.components.ambientOn
import com.stepup.android.ui.experience.feedbackClickable
import java.util.Locale

/*
 * 러닝 홈 맨 위 카드(2026-12-02 시안 C1 — 달리는 스댕이 장면을 대신한다).
 * 위: 스댕이 · 러너 레벨 Lv · 보라 막대 · 다음 레벨까지 걸음(서버 runner_me — 없으면 이 줄을 두지 않는다, 누르면 러너 레벨 시트).
 * 아래 두 칸: 오늘 적립 남은 시간(남은 에너지 ÷ 분당 165보 · 하루 N분은 러너 레벨의 분) · 오늘 걸음(목표).
 * 모르는 값은 "—" — 앱이 숫자를 지어내지 않는다. 두 칸을 누르면 오늘의 활동 시트(예전 걸음 칸 · 검사 표지 home-steps).
 */

/** 오늘 적립 남은 시간 칸 — [minutesLeft] 가 null 이면 아직 모른다("—") */
internal data class HomeEarnTime(
    val minutesLeft: Int?,
    /** 막대 몫(남은 에너지 ÷ 하루 에너지) — 모르면 0 */
    val fraction: Float,
    /** 하루 적립 시간(분, 러너 레벨 서버 값) — 모르면 그 줄을 두지 않는다 */
    val dailyMinutes: Int?,
)

/** 오늘 걸음 칸 — [steps] 가 null 이면 "—" */
internal data class HomeTodaySteps(val steps: Int?, val goal: Int?)

private object LevelCardInk {
    val Violet = Color(0xFF7B5CFF)
    val VioletSoft = Color(0xFFA68BFF)
    val EnergyDark = Color(0xFF6E9BFF)
    val EnergyLight = Color(0xFF3D74FA)
    val StepsDark = Color(0xFF4CD5A0)
    val StepsLight = Color(0xFF1FB57E)
}

@Composable
internal fun HomeLevelCard(
    level: RunnerLevel?,
    earn: HomeEarnTime,
    today: HomeTodaySteps,
    /** 걸음 권한이 없고 서버 걸음도 없다 — 걸음 칸 아래 권한 줄 */
    needsPermission: Boolean,
    onRequestPermission: () -> Unit,
    onOpenDetails: () -> Unit,
    modifier: Modifier = Modifier,
    /** 적립 시간 칸 — 적립 시간 창(없으면 오늘의 활동) */
    onOpenEarn: () -> Unit = onOpenDetails,
) {
    val c = StepUpUi.colors
    val dark = c.dark
    val shape = RoundedCornerShape(26.dp)
    val bg = if (dark) Brush.linearGradient(listOf(Color(0xFF16224A), Color(0xFF0F1829)))
    else Brush.linearGradient(listOf(Color(0xFFE9EEFF), Color(0xFFFFFFFF)))
    var levelSheet by rememberSaveable { mutableStateOf(false) }
    // 움직임(2026-12-11 시안 1-D "차오르는 막대") — 막대 안 빗금이 흐르고, 카드 테두리가 보라빛으로 숨 쉰다
    val on = ambientOn()
    val stripe = ambientClock(on, 600, "level-stripe")
    val ring = ambientBreath(on, 1_200, "level-ring")
    val ringWidth = 1.5.dp
    Column(
        modifier.fillMaxWidth().clip(shape).background(bg).stepUpRim(shape, RimKind.Surface)
            .drawWithContent {
                drawContent()
                if (on) {
                    val r = 26.dp.toPx()
                    val w = ringWidth.toPx()
                    val a = .15f + .75f * ring.value
                    // 안쪽 번짐 한 겹 + 선 한 겹(카드가 둥글게 잘려 있어 바깥 빛은 안쪽에 그린다)
                    drawRoundRect(
                        LevelCardInk.Violet.copy(alpha = a * .35f), topLeft = Offset(w * 2, w * 2),
                        size = androidx.compose.ui.geometry.Size(size.width - w * 4, size.height - w * 4),
                        cornerRadius = CornerRadius(r - w * 2), style = Stroke(w * 4),
                    )
                    drawRoundRect(
                        LevelCardInk.VioletSoft.copy(alpha = a), topLeft = Offset(w / 2, w / 2),
                        size = androidx.compose.ui.geometry.Size(size.width - w, size.height - w),
                        cornerRadius = CornerRadius(r), style = Stroke(w),
                    )
                }
            }
            .padding(18.dp).testTag("home-level-card"),
    ) {
        CompositionLocalProvider(LocalBarStripe provides stripe.takeIf { on }) {
            if (level != null) {
                LevelRow(level, onClick = { levelSheet = true })
                Spacer(Modifier.height(16.dp))
            }
            // 두 칸은 같은 높이(한쪽에만 권한 줄 · 두 줄 글이 있어도)
            Row(Modifier.fillMaxWidth().height(androidx.compose.foundation.layout.IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                EarnTile(earn, onOpenEarn, Modifier.weight(1f).fillMaxHeight())
                StepsTile(today, needsPermission, onRequestPermission, onOpenDetails, Modifier.weight(1f).fillMaxHeight())
            }
        }
    }
    if (levelSheet && level != null) {
        com.stepup.android.ui.screens.profile.RunnerLevelInfoSheet(level, onClose = { levelSheet = false })
    }
}

@Composable
private fun LevelRow(level: RunnerLevel, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val open = stringResource(R.string.hc1_level_open)
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp))
            .feedbackClickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = open }
            .testTag("home-runner-level"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(76.dp).clip(RoundedCornerShape(24.dp))
                .background(if (c.dark) Color(0xFF24336A) else Color(0xFFDCE4FF)),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Image(
                painterResource(R.drawable.home_level_pup), null,
                Modifier.fillMaxWidth(.84f).fillMaxHeight(.9f).padding(bottom = 2.dp).testTag("home-level-pup"),
                contentScale = ContentScale.Fit,
            )
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Row {
                Text(
                    stringResource(R.string.rl_info_title), color = c.secondaryLabel, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.alignByBaseline(),
                )
                Spacer(Modifier.width(8.dp))
                Text(
                    "Lv.${level.level}", style = StepUpUi.type.numberHero.copy(fontSize = 28.sp, lineHeight = 30.sp),
                    color = c.label, maxLines = 1, modifier = Modifier.alignByBaseline().testTag("home-runner-level-value"),
                )
            }
            Spacer(Modifier.height(8.dp))
            Bar(level.progress, Brush.horizontalGradient(listOf(LevelCardInk.Violet, LevelCardInk.VioletSoft)), 8.dp)
            Spacer(Modifier.height(6.dp))
            val toNext = level.stepsToNext
            Text(
                if (toNext == null) stringResource(R.string.rl_card_max)
                else stringResource(R.string.rl_card_to_next, String.format(Locale.ROOT, "%,d", toNext)),
                color = c.secondaryLabel, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.testTag("home-runner-level-next"),
            )
        }
        Spacer(Modifier.width(6.dp))
        Icon(Icons.Filled.ChevronRight, null, tint = c.accentText, modifier = Modifier.size(20.dp))
    }
}

@Composable
private fun EarnTile(earn: HomeEarnTime, onClick: () -> Unit, modifier: Modifier) {
    val c = StepUpUi.colors
    val minutes = earn.minutesLeft
    Tile(Icons.Outlined.Timer, stringResource(R.string.hc1_earn_left), onClick, modifier.testTag("home-earn-time")) {
        BigNumber(minutes?.toString() ?: "—", unit = if (minutes != null) stringResource(R.string.hc1_min_unit) else null, tag = "home-earn-time-value")
        Spacer(Modifier.height(8.dp))
        Bar(if (minutes != null) earn.fraction else 0f, solid(if (c.dark) LevelCardInk.EnergyDark else LevelCardInk.EnergyLight), 9.dp)
        Spacer(Modifier.height(6.dp))
        val foot = when {
            minutes == 0 -> stringResource(R.string.hc1_refill)
            minutes != null && earn.dailyMinutes != null -> stringResource(R.string.hc1_daily_minutes, earn.dailyMinutes)
            else -> null
        }
        if (foot != null) {
            Text(foot, color = c.secondaryLabel, fontSize = 12.sp, maxLines = 2, modifier = Modifier.testTag("home-earn-time-foot"))
        }
    }
}

@Composable
private fun StepsTile(today: HomeTodaySteps, needsPermission: Boolean, onRequestPermission: () -> Unit, onClick: () -> Unit, modifier: Modifier) {
    val c = StepUpUi.colors
    val label = stringResource(R.string.home_open_details)
    Tile(
        Icons.AutoMirrored.Filled.DirectionsWalk, stringResource(R.string.home_total_steps), onClick,
        modifier.semantics { contentDescription = label }.testTag("home-steps"),
    ) {
        BigNumber(today.steps?.let { String.format(Locale.ROOT, "%,d", it) } ?: "—", unit = null, tag = "home-steps-value")
        Spacer(Modifier.height(8.dp))
        val goal = today.goal?.takeIf { it > 0 }
        val fraction = if (today.steps != null && goal != null) (today.steps.toFloat() / goal).coerceIn(0f, 1f) else 0f
        Bar(fraction, solid(if (c.dark) LevelCardInk.StepsDark else LevelCardInk.StepsLight), 9.dp)
        Spacer(Modifier.height(6.dp))
        if (needsPermission) {
            Text(
                stringResource(R.string.perm_allow), color = c.accentText, fontSize = 12.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.clip(RoundedCornerShape(6.dp)).feedbackClickable(role = Role.Button, onClick = onRequestPermission)
                    .testTag("home-permission"),
            )
        } else if (goal != null) {
            Text(
                stringResource(R.string.home_goal_short, String.format(Locale.ROOT, "%,d", goal)),
                color = c.secondaryLabel, fontSize = 12.sp, maxLines = 1, modifier = Modifier.testTag("home-steps-goal"),
            )
        }
    }
}

@Composable
private fun Tile(icon: ImageVector, title: String, onClick: () -> Unit, modifier: Modifier, body: @Composable () -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier.clip(shape)
            .background(if (c.dark) Color.White.copy(alpha = .06f) else Color(0xFFF2F5FB))
            .then(if (c.dark) Modifier else Modifier.border(1.dp, Color(0x0F10192C), shape))
            .feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(14.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, null, tint = c.secondaryLabel, modifier = Modifier.size(15.dp))
            Spacer(Modifier.width(5.dp))
            Text(title, color = c.secondaryLabel, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            // 누를 수 있다는 표시(2026-12-09 테스터 "칸을 누를 수 있는지 몰랐다") — 두 칸 모두 파란 ›
            Icon(Icons.Filled.ChevronRight, null, tint = c.accentText, modifier = Modifier.size(20.dp))
        }
        Spacer(Modifier.height(4.dp))
        body()
    }
}

@Composable
private fun BigNumber(value: String, unit: String?, tag: String) {
    val c = StepUpUi.colors
    Row(verticalAlignment = Alignment.Bottom) {
        Text(
            value, style = StepUpUi.type.numberHero.copy(fontSize = 32.sp, lineHeight = 36.sp), color = c.label,
            maxLines = 1, softWrap = false, modifier = Modifier.testTag(tag),
        )
        if (unit != null) {
            Spacer(Modifier.width(3.dp))
            Text(unit, color = c.secondaryLabel, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(bottom = 5.dp))
        }
    }
}

private fun solid(color: Color): Brush = Brush.horizontalGradient(listOf(color, color))

@Composable
private fun Bar(fraction: Float, brush: Brush, height: Dp) {
    // 빈 막대도 보이게(2026-12-09 테스터 "막대가 잘 안 보인다") — 예전 #20283D · #DFE4EE 는 칸 바탕과 거의 같았다
    val track = if (StepUpUi.colors.dark) Color.White.copy(alpha = .16f) else Color(0xFFC9D2E3)
    Box(Modifier.fillMaxWidth().height(height).clip(CircleShape).background(track)) {
        val f = fraction.coerceIn(0f, 1f)
        if (f > 0f) {
            val stripe = LocalBarStripe.current
            Box(
                Modifier.fillMaxWidth(f).height(height).clip(CircleShape).background(brush)
                    .then(if (stripe != null) Modifier.drawWithContent { drawContent(); drawBarStripes(stripe.value) } else Modifier),
            )
        }
    }
}

/** 막대 빗금의 시계(0 ~ 1) — 움직임이 꺼져 있으면 null(빗금 없음, 예전 막대 그대로) */
private val LocalBarStripe = staticCompositionLocalOf<State<Float>?> { null }

/** 채운 막대 위 흐르는 흰 빗금 — [phase] 한 바퀴에 빗금 한 칸만큼 오른쪽으로 */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawBarStripes(phase: Float) {
    val gap = 12.dp.toPx()
    val w = 5.dp.toPx()
    val h = size.height
    clipRect {
        var x = -h - gap + gap * phase
        while (x < size.width + h) {
            drawLine(Color.White.copy(alpha = .35f), Offset(x, h), Offset(x + h, 0f), strokeWidth = w)
            x += gap
        }
    }
}
