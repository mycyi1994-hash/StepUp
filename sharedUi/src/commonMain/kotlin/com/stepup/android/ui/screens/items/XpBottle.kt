package com.stepup.android.ui.screens.items

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.StatV5Live
import com.stepup.android.domain.nextLevelTenths
import com.stepup.android.domain.tier
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.DetailPage
import com.stepup.android.ui.components.LockCover
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.ShoeGradeBadge
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpFonts
import kotlinx.coroutines.launch

/*
 * 경험치 병(능력치 대격변, 서버 0131) — 만렙 신발이 주운 경험치. 아이템 탭에 한 장, 누르면 붓는 화면(만렙 · 예전 신발은 빼고).
 * 5판이 아니거나 병이 비었으면 아이템 탭 카드를 그리지 않는다. 부은 뒤 신발 값은 동기화로 다시 받는다.
 *
 * 3판(2026-12-01 신발 탭 시안 11): 보라 카드(가진 경험치) · 부을 신발 목록(다음 레벨 %) · 고른 신발의 미리보기(Lv 변화) · "N 붓기".
 * 시안의 "병 N개"는 서버가 병 수를 주지 않아(`bottle_xp` 점수 하나) 보이지 않는다. 병은 한 번에 다 붓는다(서버 `xp_bottle_pour`).
 */
@Composable
fun XpBottleCard(modifier: Modifier = Modifier) {
    val state = StatV5Live.state.collectAsState().value
    val xp = state?.takeIf { it.on }?.bottleXp ?: 0
    var open by remember { mutableStateOf(false) }
    // 다 부은 뒤에도 붓는 화면은 사용자가 닫을 때까지 둔다
    if (open) XpBottleScreen(onClose = { open = false })
    if (xp <= 0) return
    Row(
        modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(XpViolet)
            .feedbackClickable(role = Role.Button, onClick = { open = true })
            .padding(horizontal = 16.dp, vertical = 14.dp).testTag("xp-bottle"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BottleArt(Modifier.size(width = 34.dp, height = 44.dp))
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(stringResource(Res.string.v5_bottle_title), color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold, fontFamily = StepUpFonts.sans)
            Text(stringResource(Res.string.v5_bottle_body, formatXp(xp)), color = Color.White.copy(alpha = .82f), fontSize = 13.sp,
                fontFamily = StepUpFonts.sans, modifier = Modifier.padding(top = 2.dp))
        }
    }
}

/** 붓는 화면 — 앱 맨 위 창(잠금 덮개가 덮고 있으면 띄우지 않는다) */
@Composable
private fun XpBottleScreen(onClose: () -> Unit) {
    if (LockCover.hidesWindows()) return
    val scope = rememberCoroutineScope()
    val shoes by AppServices.sneakerRepository.inventory.collectAsState(initial = emptyList())
    val xp = StatV5Live.state.collectAsState().value?.takeIf { it.on }?.bottleXp ?: 0
    val targets = bottleTargets(shoes)
    var selected by remember { mutableStateOf<Long?>(null) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    val failed = stringResource(Res.string.v5_bottle_failed)
    val doneFmt = stringResource(Res.string.v5_bottle_done)
    Dialog(onDismissRequest = { if (!busy) onClose() }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Box(Modifier.fillMaxSize().background(StepUpUi.colors.background).statusBarsPadding().navigationBarsPadding()) {
            XpBottleContent(
                bottleXp = xp, targets = targets, selected = selected?.takeIf { id -> targets.any { it.id == id } },
                busy = busy, message = message,
                onSelect = { id -> if (!busy) { selected = id; message = null } },
                onPour = {
                    val id = selected ?: return@XpBottleContent
                    busy = true
                    scope.launch {
                        val r = runCatching { AppServices.statV5.pourBottle(id) }.getOrNull()
                        // 신발 레벨 · 경험치도 다시 — 답을 잃었어도 서버에서는 부어졌을 수 있다(병은 pourBottle 이 다시 읽는다)
                        runCatching { AppServices.economySync.refresh() }
                        message = if (r?.ok == true) doneFmt.format(formatXp(r.poured)) else failed
                        // 부었다 — 완료 소리(배치표 sfx_ui_success), 못 부었으면 오류 소리
                        com.stepup.android.ui.experience.ExperienceEvents.emit(
                            if (r?.ok == true) com.stepup.android.ui.experience.FeedbackCue.Success
                            else com.stepup.android.ui.experience.FeedbackCue.Error,
                        )
                        busy = false
                    }
                },
                onBack = { if (!busy) onClose() },
            )
        }
    }
}

/** 부을 수 있는 신발 — 서버 신발 · 앱 신발(예전 IMPORT · MINT 빼고) · 만렙 아님 */
internal fun bottleTargets(shoes: List<Sneaker>): List<Sneaker> =
    shoes.filter { s -> s.server?.let { it.upgradable && s.level < it.maxLevel } == true }

/** 화면 본문(상태 없음 — 화면 캡처 검사가 바로 그린다) */
@Composable
internal fun XpBottleContent(
    bottleXp: Long,
    targets: List<Sneaker>,
    selected: Long?,
    busy: Boolean,
    message: String?,
    onSelect: (Long) -> Unit,
    onPour: () -> Unit,
    onBack: () -> Unit,
) {
    val c = StepUpUi.colors
    val pick = targets.firstOrNull { it.id == selected }
    DetailPage(
        title = stringResource(Res.string.v5_bottle_title),
        onBack = onBack,
        bottomBar = {
            PrimaryButton(
                if (bottleXp > 0) stringResource(Res.string.sv3c_bottle_pour, formatXp(bottleXp)) else stringResource(Res.string.v5_bottle_pour),
                onPour, Modifier.fillMaxWidth().testTag("xp-bottle-pour"),
                state = when {
                    busy -> ButtonState.Loading
                    pick == null || bottleXp <= 0 -> ButtonState.Disabled
                    else -> ButtonState.Idle
                },
            )
        },
    ) {
        item(key = "card") { BottleHero(bottleXp) }
        item(key = "title") {
            Text(
                stringResource(if (targets.isEmpty()) Res.string.v5_bottle_none else Res.string.sv3c_bottle_pick),
                style = if (targets.isEmpty()) StepUpUi.type.body else StepUpUi.type.section, color = c.label,
                modifier = Modifier.padding(top = 22.dp, bottom = 12.dp),
            )
        }
        targets.forEach { shoe ->
            item(key = "shoe-${shoe.id}") {
                BottleShoeRow(shoe, shoe.id == selected, enabled = !busy) { onSelect(shoe.id) }
                Spacer(Modifier.height(10.dp))
            }
        }
        if (pick != null) item(key = "preview") { BottlePreview(pick, bottleXp) }
        if (message != null) {
            item(key = "message") {
                Text(message, color = c.accentText, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, fontFamily = StepUpFonts.sans,
                    modifier = Modifier.padding(top = 12.dp).testTag("xp-bottle-message").semantics { liveRegion = LiveRegionMode.Polite })
            }
        }
    }
}

/** 보라 카드 — 병 그림 · "가진 경험치" · 큰 숫자 */
@Composable
private fun BottleHero(xp: Long) {
    val shape = RoundedCornerShape(28.dp)
    Box(Modifier.fillMaxWidth().heightIn(min = 150.dp).clip(shape).background(XpViolet).testTag("xp-bottle-hero")) {
        Canvas(Modifier.matchParentSize()) {
            val step = 22.dp.toPx()
            var y = step / 2
            while (y < size.height) {
                var x = step / 2
                while (x < size.width) {
                    drawCircle(Color.White.copy(alpha = .13f), 3.dp.toPx(), Offset(x, y))
                    x += step
                }
                y += step
            }
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 26.dp, vertical = 24.dp), verticalAlignment = Alignment.CenterVertically) {
            BottleArt(Modifier.size(width = 82.dp, height = 104.dp))
            Spacer(Modifier.width(26.dp))
            Column {
                Text(stringResource(Res.string.sv3c_bottle_have), color = Color.White.copy(alpha = .85f), fontSize = 16.sp,
                    fontWeight = FontWeight.SemiBold, fontFamily = StepUpFonts.sans)
                Text(numberText(formatXp(xp), 52.sp, Color.White), maxLines = 1, modifier = Modifier.testTag("xp-bottle-amount"))
            }
        }
    }
}

/** 병 그림 — 흰 선 병 · 옅은 보라 물 · 거품 둘 */
@Composable
private fun BottleArt(modifier: Modifier) {
    Canvas(modifier) {
        val w = size.width
        val h = size.height
        val line = (w * .06f).coerceAtLeast(2f)
        // 뚜껑
        drawRoundRect(Color.White.copy(alpha = .75f), Offset(w * .3f, 0f), Size(w * .4f, h * .12f), CornerRadius(w * .06f))
        // 병 — 목에서 어깨로 둥글게 넓어지는 한 줄
        val nl = w * .36f
        val nr = w * .64f
        val top = h * .13f
        val bl = w * .06f + line / 2
        val br = w * .94f - line / 2
        val bottom = h - line / 2
        val r = w * .16f
        val bottle = Path().apply {
            moveTo(nl, top)
            lineTo(nl, h * .24f)
            quadraticTo(bl, h * .28f, bl, h * .42f)
            lineTo(bl, bottom - r)
            quadraticTo(bl, bottom, bl + r, bottom)
            lineTo(br - r, bottom)
            quadraticTo(br, bottom, br, bottom - r)
            lineTo(br, h * .42f)
            quadraticTo(br, h * .28f, nr, h * .24f)
            lineTo(nr, top)
            close()
        }
        clipPath(bottle) {
            drawRect(Color.White.copy(alpha = .14f))
            drawRect(Color(0xFFB9A8FF), Offset(0f, h * .55f), Size(w, h))
        }
        drawPath(bottle, Color.White, style = Stroke(line, join = androidx.compose.ui.graphics.StrokeJoin.Round))
        drawCircle(Color.White.copy(alpha = .8f), w * .08f, Offset(w * .32f, h * .74f))
        drawCircle(Color.White.copy(alpha = .8f), w * .045f, Offset(w * .5f, h * .84f))
    }
}

/** 부을 신발 한 줄 — 그림 · 이름 · 등급 · Lv, 오른쪽 다음 레벨 %(서버 통을 알 때만) · 고른 표시 */
@Composable
private fun BottleShoeRow(shoe: Sneaker, selected: Boolean, enabled: Boolean, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val tenths = shoe.nextLevelTenths
    val name = shoe.shoeName()
    Row(
        Modifier.fillMaxWidth().heightIn(min = 92.dp).careCard(24.dp, selected = if (selected) XpViolet else null)
            .feedbackClickable(enabled = enabled, role = Role.RadioButton, onClick = onClick)
            .semantics(mergeDescendants = true) { this.selected = selected; contentDescription = name }
            .padding(horizontal = 12.dp, vertical = 10.dp)
            .testTag("xp-bottle-shoe-${shoe.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ShoeThumbBox(shoe, Modifier.width(88.dp).height(66.dp))
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(name, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Row(verticalAlignment = Alignment.CenterVertically) {
                ShoeGradeBadge(shoe.tier, decorative = true)
                Spacer(Modifier.width(8.dp))
                Text(numberText(stringResource(Res.string.upg_level, shoe.level), 17.sp, c.secondaryLabel, unitScale = 1f, weight = FontWeight.SemiBold))
            }
        }
        if (tenths != null) {
            Column(Modifier.width(60.dp), horizontalAlignment = Alignment.End) {
                Text(numberText("${tenths / 10}%", 18.sp, c.label))
                Spacer(Modifier.height(6.dp))
                HatchedBar(tenths / 1000f, tenths / 1000f, XpViolet, Modifier.fillMaxWidth().height(7.dp))
            }
            Spacer(Modifier.width(12.dp))
        }
        CheckDot(selected, XpViolet)
    }
}

/**
 * 고른 신발의 미리보기 — 통(서버 값)에 병을 다 부으면: 통 안에서 끝나면 "Lv.2"와 막대(지금 → 부은 뒤), 통이 차면 "Lv.2 → Lv.3+"
 * (그다음 레벨의 통 크기는 서버만 안다 — 최소 한 레벨). 통을 모르면 미리보기를 그리지 않는다.
 */
@Composable
private fun BottlePreview(shoe: Sneaker, bottleXp: Long) {
    val c = StepUpUi.colors
    val s = shoe.server ?: return
    val need = s.forgeNeed?.takeIf { it > 0 } ?: return
    val have = (s.forgeXp ?: return).coerceAtLeast(0).toLong()
    val fills = have + bottleXp >= need
    val now = (have.toFloat() / need).coerceIn(0f, 1f)
    val after = if (fills) 1f else ((have + bottleXp).toFloat() / need).coerceIn(0f, 1f)
    val level = stringResource(Res.string.upg_level, shoe.level)
    val value = buildAnnotatedString {
        appendNumber(level, 18.sp, c.label, unitScale = 1f)
        if (fills) {
            withStyle(SpanStyle(color = c.secondaryLabel, fontSize = 15.sp)) { append("  →  ") }
            appendNumber(stringResource(Res.string.upg_level, shoe.level + 1) + "+", 18.sp, XpViolet, unitScale = 1f)
        }
    }
    Column(
        Modifier.fillMaxWidth().padding(top = 4.dp).careCard(24.dp).padding(horizontal = 20.dp, vertical = 18.dp).testTag("xp-bottle-preview"),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(shoe.shoeName(), style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label, maxLines = 1,
                overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            Text(value, maxLines = 1, modifier = Modifier.testTag("xp-bottle-preview-level"))
        }
        HatchedBar(now, after, XpViolet, Modifier.fillMaxWidth().height(14.dp))
    }
}
