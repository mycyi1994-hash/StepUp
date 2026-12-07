package com.stepup.android.ui.screens.gacha

import com.stepup.android.core.AppServices
import com.stepup.android.ui.theme.StepUpFonts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.DrawKind
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.tier
import com.stepup.android.ui.components.RunDivider
import com.stepup.android.ui.components.RunNumber
import com.stepup.android.ui.components.RunSpinner
import com.stepup.android.ui.components.ShoeNameWithBadge
import com.stepup.android.ui.components.SneakerGradeStage
import com.stepup.android.ui.components.label
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.components.variantLabel
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.LocalFeedback
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.items.formatShoeNumber
import com.stepup.android.ui.screens.items.shoeName
import com.stepup.android.ui.theme.StepUpDesign
import kotlinx.coroutines.flow.first

/*
 * 뽑기를 누른 뒤의 장면(파란 톤 v4) — 결과 확인 중(DRAW10) → 상자 열기(DRAW11) → 결과(DRAW12 · 13 · 14 · 33), 답을 받지 못했을 때의
 * 결과 확인 지연(DRAW20). 로고 · 잔액 머리는 앱 셸이 그대로 두고(하단 탭만 걷는다), 그 아래에 뒤로 · 가운데 제목 · (건너뛰기) 줄을 둔다.
 * 처리 중 · 결과 불확실 상태에는 새 뽑기 버튼을 두지 않는다. 뒤로(와 기기 뒤로)는 DRAW10 · 20 에서 요청을 그대로 둔 채 메인으로(DRAW26),
 * DRAW11 에서는 같은 확정 결과로, 결과에서는 메인으로 간다. 상자를 기다리는 시간과 서버 확인 시간을 섞지 않는다 — 상자는 서버가
 * 신발을 확정한 뒤에만 연다.
 */

/**
 * 뽑기 결과에서 강화 화면으로 — (대상 = 신은 신발, 재료 = 뽑은 신발). 앱 셸이 길을 준다. 없으면(기기 검사 · 예전 이름의 결과 창)
 * "재료로 쓰면" 줄을 띄우지 않는다.
 */
val LocalOpenForgeWith = staticCompositionLocalOf<((target: Long, material: Long) -> Unit)?> { null }

/** DRAW10 — 서버가 결과를 확인할 때까지. 버튼이 없다(다시 누를 수 없다). 뒤로 → 요청을 둔 채 메인(DRAW26) */
@Composable
fun DrawRequestScreen(kind: DrawKind, onBack: () -> Unit) {
    val t = runTone()
    val feedback = LocalFeedback.current
    // 결과가 올 때까지 섞는 소리를 반복하고, 이 화면을 떠나면(결과가 옴 · 뒤로) 멈춘다(배치표 2026-11-26)
    androidx.compose.runtime.DisposableEffect(kind) {
        feedback?.play(FeedbackCue.DrawShuffle)
        onDispose { feedback?.stop(FeedbackCue.DrawShuffle) }
    }
    Column(Modifier.fillMaxSize().testTag("draw-requesting")) {
        DrawFlowBar(stringResource(Res.string.dv2_check_header), onBack)
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = StepUpDesign.Gutter),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            DrawFlowHeadline(
                stringResource(Res.string.draw_blue_request_head), stringResource(Res.string.draw_blue_request_sub),
                Modifier.padding(top = 20.dp).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
            )
            DrawBoxStage(kind, Modifier.widthIn(max = 420.dp).fillMaxWidth().height(260.dp).padding(top = 16.dp), maxBoxWidth = 280.dp)
            RunSpinner(Modifier.padding(top = 18.dp).size(40.dp))
            Text(
                stringResource(Res.string.dv2_wait), style = runTextStyle(15.sp, t.label, FontWeight.Medium),
                modifier = Modifier.padding(top = 12.dp, bottom = 24.dp),
            )
        }
    }
}

/** DRAW11 — 결과를 받은 뒤에만. 약 2초(동작 줄이기면 0.2초), 건너뛰기 · 뒤로는 같은 확정 결과로 */
@Composable
fun DrawOpeningScreen(result: DrawnShoe, onFinish: () -> Unit, frozenAt: Float? = null) {
    val t = runTone()
    val feedback = LocalFeedback.current
    LaunchedEffect(result.shoe.id) { feedback?.play(FeedbackCue.DrawFlip) }
    Column(Modifier.fillMaxSize().testTag("draw-opening")) {
        DrawFlowBar(
            stringResource(if (result.kind == DrawKind.FREE) Res.string.dv2_free else Res.string.dv2_premium), onBack = onFinish,
            trailing = {
                Box(
                    Modifier.heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
                        .feedbackClickable(role = Role.Button, onClick = onFinish).padding(horizontal = 12.dp)
                        .testTag("draw-skip"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(stringResource(Res.string.dv2_skip), style = runTextStyle(15.sp, t.label, FontWeight.SemiBold))
                }
            },
        )
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = StepUpDesign.Gutter),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            DrawFlowHeadline(stringResource(Res.string.draw_blue_opening_head), null, Modifier.padding(top = 16.dp))
            UnboxingStage(
                shoe = result.shoe, kind = result.kind, play = true, onFinished = onFinish, frozenAt = frozenAt,
                modifier = Modifier.widthIn(max = 420.dp).fillMaxWidth().padding(top = 8.dp).testTag("draw-opening-stage"),
            )
            Text(
                stringResource(Res.string.draw_blue_opening_note), style = runTextStyle(15.sp, t.label, FontWeight.Medium),
                textAlign = TextAlign.Center, modifier = Modifier.padding(top = 8.dp, bottom = 24.dp),
            )
        }
    }
}

/**
 * DRAW12 무료 결과 · DRAW13 상급 결과 · DRAW14 마지막 기회 · DRAW33 남은 수 확인 중(2026-12-01 리디자인 14) — 꽉 찬 남색 빛줄기 위에
 * 등급 칩 · 이름 · No. · 서버가 준 신발 · 능력치 넷(효율 · 착화감 · 내구도 분 · 행운 — 행운은 5판이 켜진 계정만), 아래 "닫기" +
 * "한 번 더 뽑기"(남은 수를 다시 확인한 새 요청 — 마지막 기회였거나 수를 아직 모르면 "내 신발 보기"). 착용은 바꾸지 않는다.
 */
@Composable
fun DrawResultScreen(
    result: DrawnShoe,
    canDrawAgain: Boolean,
    onOpenShoes: () -> Unit,
    onDrawAgain: () -> Unit,
    onClose: () -> Unit,
) {
    val feedback = LocalFeedback.current
    LaunchedEffect(result.shoe.id) { feedback?.play(result.shoe.rarity.revealCue()) }
    // 13차 S-406 · S-407 — 새 신발 공유(오른쪽 위)
    var share by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    val rulesFlow = androidx.compose.runtime.remember { runCatching { AppServices.shoeRules.rules }.getOrNull() }
    val rules = rulesFlow?.collectAsState()?.value ?: com.stepup.android.domain.ShoeRules.FALLBACK
    DrawFullPage(onDismiss = onClose) {
        DrawResultContent(
            result, canDrawAgain, onOpenShoes, onDrawAgain, onClose, onShare = { share = true }, rules = rules,
            modifier = Modifier.statusBarsPadding().navigationBarsPadding(),
        )
    }
    if (share) DrawShoeShareSheet(result.shoe, onDismiss = { share = false })
}

/** 결과의 몸(창 없이) — 화면 확인(캡처)도 이것을 그린다 */
@Composable
internal fun DrawResultContent(
    result: DrawnShoe,
    canDrawAgain: Boolean,
    onOpenShoes: () -> Unit,
    onDrawAgain: () -> Unit,
    onClose: () -> Unit,
    onShare: () -> Unit,
    rules: com.stepup.android.domain.ShoeRules,
    modifier: Modifier = Modifier,
    /** 신발이 살짝 떠 움직인다(동작 줄이기면 멈춘다) — 화면 확인(캡처)은 끈다 */
    animate: Boolean = true,
) {
    val name = result.shoe.variantLabel()
    // 읽기 도구가 읽는 등급 — 칩과 같은 이름(레드라인 · 피니시 포함)
    val tier = result.shoe.tier
    val grade = tier.label()
    val white = androidx.compose.ui.graphics.Color.White
    Box(Modifier.fillMaxSize().testTag("draw-result")) {
        // 빵빠레 — 등급 빛 · 도는 줄기 · 꽃가루(등급이 높을수록 크게, 동작 줄이기면 멈춘 그림)
        DrawFanfare(tier, Modifier.fillMaxSize(), animate = animate, key = result.shoe.id)
        Column(modifier.fillMaxSize().padding(horizontal = 20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically) {
                Spacer(Modifier.weight(1f))
                ShareIconButton({ onShare() }, "draw-result-share", tint = white)
            }
            Column(
                Modifier.fillMaxWidth().semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                GradeChip(tier, inverted = true, big = true)
                Text(
                    result.shoe.shoeName(), textAlign = TextAlign.Center, maxLines = 2,
                    style = androidx.compose.ui.text.TextStyle(
                        fontFamily = com.stepup.android.ui.theme.StepUpFonts.sans, fontWeight = FontWeight.ExtraBold, fontSize = 32.sp,
                        lineHeight = 38.sp, color = white,
                    ),
                    modifier = Modifier.fillMaxWidth().padding(top = 12.dp).testTag("draw-result-name"),
                )
                NumText(
                    formatShoeNumber(result.shoe.mintNumber).replace(" ", ""), 18.sp, white.copy(alpha = .72f), unitSize = 16.sp,
                    modifier = Modifier.padding(top = 6.dp).testTag("draw-result-number"),
                )
            }
            // 경험치 강화(0118) — "재료로 쓰면 ○○ +34.7%"(서버 값). 안내 한 줄만
            ForgeHintLine(result.shoe, white)
            val described = stringResource(Res.string.dv2_result_cd, name, grade)
            Box(
                Modifier.weight(1f).fillMaxWidth().semantics { contentDescription = described }.testTag("draw-result-stage"),
                contentAlignment = Alignment.Center,
            ) {
                // 신발 칸(가로 1.3 : 1) — 고리는 신발 밑창 자리
                Box(
                    Modifier.fillMaxWidth().widthIn(max = 420.dp).aspectRatio(1.3f).stageRing(.5f, centerY = 0.80f, width = 0.40f, height = 30.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    com.stepup.android.ui.components.SneakerVisual(
                        result.shoe, Modifier.fillMaxSize().graphicsLayer { scaleX = 1.3f; scaleY = 1.3f; translationY = -8.dp.toPx() },
                        animate = animate,
                    )
                }
            }
            ResultStats(result.shoe, rules)
            // 뽑은 뒤 서버에서 다시 읽은 수만 — 아직 못 읽었으면 "확인 중"(DRAW33, 0 으로 보이지 않는다)
            val left = result.left
            Row(
                Modifier.padding(top = 14.dp).semantics(mergeDescendants = true) {}.testTag("draw-result-left"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    stringResource(if (result.kind == DrawKind.FREE) Res.string.dv2_result_free_left else Res.string.dv2_result_premium_left),
                    style = runTextStyle(15.sp, white.copy(alpha = .72f), FontWeight.SemiBold),
                )
                Spacer(Modifier.size(8.dp))
                if (left != null) NumText(stringResource(Res.string.dv2_count, left), 20.sp, white, unitSize = 14.sp)
                else Text(stringResource(Res.string.dv2_pending_value), style = runTextStyle(15.sp, white, FontWeight.Bold))
            }
            if (canDrawAgain) {
                Text(
                    stringResource(Res.string.dv2_open_shoes), style = runTextStyle(15.sp, white.copy(alpha = .85f), FontWeight.Bold),
                    modifier = Modifier.padding(top = 2.dp).heightIn(min = 52.dp).clip(RoundedCornerShape(12.dp))
                        .feedbackClickable(role = Role.Button, onClick = onOpenShoes).padding(horizontal = 12.dp, vertical = 12.dp)
                        .testTag("draw-result-shoes"),
                )
            } else {
                Spacer(Modifier.height(14.dp))
            }
            Row(Modifier.fillMaxWidth().padding(bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                StagePill(stringResource(Res.string.dv2_close), onClose, Modifier.weight(.42f).heightIn(min = 58.dp).testTag("draw-result-close"), glass = true)
                if (canDrawAgain) {
                    StagePill(
                        stringResource(Res.string.dv2_draw_again), onDrawAgain, Modifier.weight(.58f).heightIn(min = 58.dp).testTag("draw-result-again"),
                        ink = ResultNavy,
                    )
                } else {
                    StagePill(
                        stringResource(Res.string.dv2_open_shoes), onOpenShoes, Modifier.weight(.58f).heightIn(min = 58.dp).testTag("draw-result-shoes"),
                        ink = ResultNavy,
                    )
                }
            }
        }
    }
}

/** 능력치 넷 — 이름(작게) 위 · 값(숫자 글꼴) 아래. 행운은 5판이 켜진 계정에 그 신발 값이 있을 때만 */
@Composable
private fun ResultStats(shoe: com.stepup.android.domain.Sneaker, rules: com.stepup.android.domain.ShoeRules) {
    val white = androidx.compose.ui.graphics.Color.White
    val bars = com.stepup.android.ui.screens.customize.statBars(shoe, rules)
    val v5 = com.stepup.android.domain.StatV5Live.state.collectAsState().value?.shoe(shoe.id)
    val items = buildList {
        bars.forEach { bar ->
            val label = stringResource(
                when (bar.stat) {
                    com.stepup.android.ui.screens.customize.BarStat.EFFICIENCY -> Res.string.my_shoes_stat_efficiency
                    com.stepup.android.ui.screens.customize.BarStat.COMFORT -> Res.string.sdv_stat_comfort
                    com.stepup.android.ui.screens.customize.BarStat.DURABILITY -> Res.string.sdv_stat_durability
                },
            )
            val value = when {
                bar.stat == com.stepup.android.ui.screens.customize.BarStat.COMFORT && v5 != null ->
                    "+" + "${com.stepup.android.domain.formatFixed((v5.comfortPct).toDouble(), 1)}" + "%"
                bar.unit == com.stepup.android.ui.screens.customize.StatUnit.MINUTES -> stringResource(Res.string.v4s_minutes, bar.end)
                else -> bar.value
            }
            add(label to value)
        }
        if (v5 != null) add(stringResource(Res.string.v5_stat_luck) to "${com.stepup.android.domain.formatFixed((v5.luck).toDouble(), 0)}")
    }
    Row(Modifier.fillMaxWidth().testTag("draw-result-stats"), horizontalArrangement = Arrangement.SpaceEvenly) {
        items.forEach { (label, value) ->
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.semantics(mergeDescendants = true) {}) {
                Text(label, style = runTextStyle(15.sp, white.copy(alpha = .78f), FontWeight.SemiBold))
                NumText(value, 30.sp, white, Modifier.padding(top = 2.dp), unitSize = 15.sp)
            }
        }
    }
}

/**
 * DRAW20 — 답을 받지 못해 처리 여부를 모른다. "결과 다시 확인"은 새로 뽑지 않고 같은 요청의 서버 목록 · 현황만 다시 읽는다.
 * 읽는 동안은 버튼을 누를 수 없고, 다 읽었는데도 모르면 다시 누를 수 있다. "뽑기 화면으로" · 뒤로 → 요청을 둔 채 메인(DRAW26).
 */
@Composable
fun DrawCheckScreen(checking: DrawFlow.Checking, onCheck: () -> Unit, onBack: () -> Unit) {
    val t = runTone()
    val unknown = checking.tried && !checking.busy
    Column(Modifier.fillMaxSize().testTag("draw-checking")) {
        DrawFlowBar(stringResource(Res.string.dv2_check_header), onBack)
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = StepUpDesign.Gutter),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            DrawFlowHeadline(
                stringResource(if (unknown) Res.string.dv3_check_unknown_head else Res.string.dv2_check_head),
                stringResource(Res.string.draw_blue_check_sub),
                Modifier.padding(top = 20.dp).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
            )
            Box(Modifier.heightIn(min = 52.dp).padding(top = 12.dp), contentAlignment = Alignment.Center) {
                if (checking.busy) RunSpinner(Modifier.size(40.dp))
            }
            DrawBoxStage(checking.kind, Modifier.widthIn(max = 420.dp).fillMaxWidth().height(230.dp), maxBoxWidth = 270.dp)
            Text(
                stringResource(Res.string.dv2_check_note), style = runTextStyle(15.sp, t.label, FontWeight.Medium),
                textAlign = TextAlign.Center, modifier = Modifier.padding(top = 12.dp, bottom = 16.dp).testTag("draw-check-note"),
            )
        }
        Column(Modifier.fillMaxWidth().padding(horizontal = StepUpDesign.Gutter).padding(bottom = 10.dp)) {
            DrawButton(
                stringResource(Res.string.dv2_check_again), onCheck, Modifier.testTag("draw-check-again"),
                enabled = !checking.busy, loading = checking.busy,
            )
            DrawButton(stringResource(Res.string.dv2_to_draw), onBack, Modifier.testTag("draw-check-home"), DrawButtonStyle.Ghost)
        }
    }
}

/**
 * "재료로 쓰면 {신은 신발} +34.7%" — 서버가 준 그 재료의 %(대상 = 신은 신발, forge_xp_materials). 누르면 그 신발을 골라 둔 강화 화면.
 * 띄우지 않는 때: 길이 없다 · 서버에 경험치 강화가 없다 · 걸려 있는 강화가 있다 · 신은 신발이 첫 신발 · 만렙 · 뽑은 신발이 막혔거나 아까운 신발.
 * 읽는 동안 · 못 읽으면 줄이 없다(숫자를 지어내지 않는다).
 */
@Composable
private fun ForgeHintLine(drawn: com.stepup.android.domain.Sneaker, ink: androidx.compose.ui.graphics.Color? = null) {
    val open = LocalOpenForgeWith.current ?: return
    val t = runTone()
    val nicknames = com.stepup.android.ui.components.LocalShoeNicknames.current
    val hint by produceState<Pair<com.stepup.android.domain.Sneaker, Int>?>(null, drawn.id) {
        value = runCatching { loadForgeHint(drawn.id, nicknames) }.getOrNull()
    }
    val (target, tenths) = hint ?: return
    val name = target.shoeName()
    val gain = com.stepup.android.domain.ForgeXp.formatGain(tenths)
    val described = stringResource(Res.string.fxp_draw_hint_cd, name, gain)
    Row(
        Modifier.padding(top = 6.dp).heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp))
            .feedbackClickable(role = Role.Button) { open(target.id, drawn.id) }
            .semantics(mergeDescendants = true) { contentDescription = described }
            .padding(horizontal = 12.dp, vertical = 6.dp)
            .testTag("draw-result-forge-hint"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            stringResource(Res.string.fxp_draw_hint, name, gain), style = runTextStyle(15.sp, ink ?: t.cyan, FontWeight.SemiBold),
            textAlign = TextAlign.Center, maxLines = 2,
        )
        androidx.compose.material3.Icon(
            Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = ink ?: t.cyan,
            modifier = Modifier.size(20.dp),
        )
    }
}

/** 신은 신발과 서버의 재료 값 — 띄울 수 없으면 null. 서버에 묻기 전에 폰이 아는 것(첫 신발 · 만렙 · 걸린 강화)으로 먼저 거른다 */
private suspend fun loadForgeHint(drawnId: Long, nicknames: Map<Long, String>): Pair<com.stepup.android.domain.Sneaker, Int>? {
    val forge = AppServices.forgeRepository
    if (!forge.xpAvailable || forge.pending() != null) return null
    val equipped = AppServices.sneakerRepository.equipped.first() ?: return null
    val server = equipped.server ?: return null
    if (server.origin == "STARTER" || (server.maxLevel > 0 && equipped.level >= server.maxLevel)) return null
    val catalog = forge.xpCatalog(equipped.id) ?: return null
    val tenths = com.stepup.android.domain.drawForgeHintTenths(equipped, drawnId, catalog, forgePending = false, nicknames)
        ?: return null
    return equipped to tenths
}


private fun Rarity.revealCue(): FeedbackCue = revealCueOf(this)

/** 공개 등급 소리(배치표 2026-11-26) — 일반 · 레어 · 에픽 이상 하나. 가방의 상자 열기도 같은 것을 낸다 */
internal fun revealCueOf(rarity: Rarity): FeedbackCue = when (rarity) {
    Rarity.COMMON -> FeedbackCue.DrawCommon
    Rarity.RARE -> FeedbackCue.DrawRare
    Rarity.EPIC, Rarity.LEGENDARY, Rarity.REDLINE, Rarity.FINISH -> FeedbackCue.DrawEpic
}
