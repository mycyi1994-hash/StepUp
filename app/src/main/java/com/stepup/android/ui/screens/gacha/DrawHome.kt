package com.stepup.android.ui.screens.gacha

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.List
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.outlined.CardGiftcard
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.domain.DrawDistance
import com.stepup.android.domain.DrawKind
import com.stepup.android.domain.DrawStatus
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.theme.StepUpSans

/*
 * 신발 뽑기 메인(2026-12-01 신발 탭 리디자인 03 — docs/redesign/shoes-2026-12-01) — 큰 파란 무대 하나. 무대 안 위에 무료 / 상급 탭
 * (상급 칸을 보이지 않는 판 — 스토어 판에 선물이 없으면 탭이 없다, [premiumPanelShown]), 가운데 상자, 아래 상자 이름 · 남은 수 ·
 * "N회 뽑기" + "1회 뽑기". 무대 아래 흰 카드에 상자 받는 곳 · 기회 받는 방법 · 기회 내역.
 * 고른 칸의 상태 · 버튼은 예전 규칙([drawHomeCard]) 그대로다 — 모르는 수는 "—", 결과를 모르는 요청은 "확인 중"(0 이 아니다).
 * 공통 머리(로고 · 잔액) · 위 글자 탭(내 신발 / 뽑기) · 하단 탭은 앱 셸이 그린다.
 */

/** 메인 아래 흰 카드의 줄 — 상자 받는 곳 · 기회 받는 방법 · 기회 내역 */
private enum class DrawMenu { Boxes, Rules, History }

/**
 * 메인 한 화면. [tab] 은 무대 안에서 고른 종류(상급 칸이 없으면 늘 무료), [onTab] 으로 바꾼다.
 * [onPage] 는 기회 내역 판(17)을 연다.
 */
@Composable
internal fun DrawHome(
    /** 아래에 비울 자리 — 짧은 알림(DRAW18)이 보이는 동안 */
    bottomInset: Dp,
    status: DrawStatus?,
    loading: Boolean,
    signedOut: Boolean,
    pending: DrawPending?,
    actions: DrawActions,
    onSheet: (DrawSheet) -> Unit,
    tab: DrawKind = DrawKind.FREE,
    onTab: (DrawKind) -> Unit = {},
    onHistory: () -> Unit = {},
    /** 블록체인 기능이 있는 판인가 — 스토어 판(false)의 상급 칸은 선물로 받은 상급 뽑기만(지갑 · 러닝 안내 없이, 0112) */
    web3: Boolean = com.stepup.android.BuildConfig.WEB3,
    /** 지갑 주소 연결이 있는 판인가 — 스토어 판의 선물 칸이 0 이고 연결 전이면 "지갑 주소 연결하고 N회 받기" */
    walletLink: Boolean = com.stepup.android.BuildConfig.WALLET_LINK,
    /** 상자 현황(0116) — 있으면 "상자 받는 곳" 줄 */
    boxes: com.stepup.android.domain.BoxStatus? = null,
    /** "SUP로 상자 사기" 카드의 "사기"(그 상자의 확인 창까지) · 카드 제목(상자 사기 판) — null 이면 판만 */
    onBuyBox: (BoxKind?) -> Unit = {},
) {
    val premiumShown = premiumPanelShown(web3, status, pending?.kind)
    val kind = if (premiumShown) tab else DrawKind.FREE
    val card = drawHomeCard(status, kind, pending?.kind, loading, signedOut, web3, walletLink)
    val key = if (kind == DrawKind.FREE) "free" else "premium"
    val menu = buildList {
        if (status != null && boxes != null) add(DrawMenu.Boxes)
        if (status != null) add(DrawMenu.Rules)
        if (status != null && pending == null) add(DrawMenu.History)
    }
    // SUP로 상자 사기(2026-12-02) — 무대 바로 아래. 상자 현황이 있고 로그인했을 때만, 팔지 않는 상자는 빼고
    val buyViews = if (status != null && boxes != null && !signedOut) boxes.shownBuyViews() else emptyList()
    BoxWithConstraints(Modifier.fillMaxSize().padding(bottom = bottomInset).testTag("draw-home")) {
        val fontScale = LocalDensity.current.fontScale
        // 무대는 남은 높이를 채운다 — 아래 흰 카드(줄마다 64) · 틈을 뺀 만큼. 작은 화면 · 큰 글씨면 최소 높이로 두고 넘긴다
        val menuHeight = if (menu.isEmpty()) 0.dp else (menu.size * 64).dp * fontScale.coerceAtLeast(1f) + 14.dp
        val buyHeight = if (buyViews.isEmpty()) 0.dp else boxBuyCardHeight(buyViews.size, fontScale) + 14.dp
        val stageHeight = drawStageHeight(maxHeight - menuHeight - buyHeight - 30.dp, fontScale)
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).testTag("draw-scroll").padding(horizontal = 16.dp),
        ) {
            Spacer(Modifier.height(12.dp))
            DrawStage(
                card = card, status = status, actions = actions, onSheet = onSheet, web3 = web3, key = key,
                tabs = premiumShown, onTab = onTab,
                modifier = Modifier.fillMaxWidth().height(stageHeight),
            )
            if (buyViews.isNotEmpty()) {
                Spacer(Modifier.height(14.dp))
                DrawBoxBuyCard(
                    buyViews, onBuy = { onBuyBox(it) }, onShop = { onBuyBox(null) }, onOdds = { onSheet(DrawSheet.Rules) },
                )
            }
            if (menu.isNotEmpty()) {
                Spacer(Modifier.height(14.dp))
                WhiteCard {
                    menu.forEachIndexed { i, row ->
                        if (i > 0) CardDivider()
                        when (row) {
                            DrawMenu.Boxes -> MenuRow(Icons.Outlined.CardGiftcard, stringResource(R.string.boxes_title), { onSheet(DrawSheet.Boxes) }, "draw-boxes")
                            DrawMenu.Rules -> MenuRow(Icons.Outlined.Info, stringResource(R.string.dv2_rules_title), { onSheet(DrawSheet.Rules) }, "draw-rules")
                            DrawMenu.History -> MenuRow(Icons.AutoMirrored.Outlined.List, stringResource(R.string.sb_history), onHistory, "draw-$key-history")
                        }
                    }
                }
            }
            Spacer(Modifier.height(16.dp))
        }
    }
}

/** 큰 파란 무대 — 탭 · 상자 · 이름 · 남은 수 · 버튼. 무대는 누르는 곳이 아니다(행동은 안의 탭 · 버튼만) */
@Composable
private fun DrawStage(
    card: DrawHomeCard,
    status: DrawStatus?,
    actions: DrawActions,
    onSheet: (DrawSheet) -> Unit,
    web3: Boolean,
    key: String,
    tabs: Boolean,
    onTab: (DrawKind) -> Unit,
    modifier: Modifier,
) {
    val shape = RoundedCornerShape(30.dp)
    Column(
        modifier.blueStage(shape).padding(horizontal = 18.dp).padding(top = 18.dp, bottom = 18.dp).testTag("draw-$key"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (tabs) {
            StageTabs(
                labels = listOf(stringResource(R.string.dv2_free), stringResource(R.string.dv2_premium)),
                selected = if (card.kind == DrawKind.FREE) 0 else 1,
                onSelect = { onTab(if (it == 0) DrawKind.FREE else DrawKind.PREMIUM) },
                tags = listOf("draw-tab-free", "draw-tab-premium"),
            )
        }
        StageBox(card.kind, Modifier.weight(1f).fillMaxWidth().padding(top = 8.dp), dim = card.dim)
        StageValue(card, key)
        val sub = panelSub(card, status, web3)
        if (sub != null) {
            Text(sub, style = stageCaption(), textAlign = TextAlign.Center, modifier = Modifier.padding(top = 2.dp).testTag("draw-$key-sub"))
        }
        val detail = panelDetail(card, status, web3)
        if (detail != null) {
            Text(detail, style = stageCaption(), textAlign = TextAlign.Center, modifier = Modifier.padding(top = 2.dp).testTag("draw-$key-detail"))
        }
        if (card.sub == DrawCardSub.Paused) {
            Text(
                stringResource(R.string.dv3_state_paused), style = stageCaption().copy(fontWeight = FontWeight.Bold, color = Color.White),
                modifier = Modifier.padding(top = 6.dp).clip(CircleShape).background(Color.White.copy(alpha = .18f))
                    .padding(horizontal = 12.dp, vertical = 4.dp).testTag("draw-premium-paused"),
            )
        }
        Spacer(Modifier.height(16.dp))
        StageButtons(card, status, actions, onSheet, key, web3)
    }
}

/**
 * 뽑기 무대 높이 — 남은 높이 [available] 를 420(큰 글씨면 그 배율만큼) ~ 640 안으로. 글씨가 아주 크면(× 1.53 넘게) 아래 끝이 위 끝을 넘어
 * coerceIn 이 멈추므로(IllegalArgumentException) 그때는 위 끝을 아래 끝까지 올린다 — 무대는 최소 높이로 두고 화면이 넘긴다
 */
internal fun drawStageHeight(available: Dp, fontScale: Float): Dp {
    val min = 420.dp * fontScale.coerceAtLeast(1f)
    return available.coerceIn(min, maxOf(640.dp, min))
}

private fun stageCaption(): TextStyle = TextStyle(
    fontFamily = StepUpSans, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, lineHeight = 19.sp, color = Color.White.copy(alpha = .8f),
)

/** 상자 이름(또는 상태) · 큰 수 — 남은 횟수 · 처음 연결하면 받을 수 · 뽑은 신발 확인 중 · 모르는 수 "—" */
@Composable
private fun StageValue(card: DrawHomeCard, key: String) {
    val label = when (val row = card.row) {
        is DrawRow.Gift -> stringResource(R.string.draw_blue_on_first_link)
        DrawRow.Pending -> stringResource(R.string.dv2_pending_label)
        is DrawRow.Count -> if (row.label == DrawRowLabel.PremiumKept) stringResource(R.string.dv2_kept_premium) else boxName(card.kind)
        is DrawRow.Unknown -> boxName(card.kind)
    }
    val tag = if (card.row is DrawRow.Gift) "draw-premium-gift" else "draw-$key-value"
    // 이름과 수를 한 번에 읽는다("일반 상자 6회")
    Column(
        Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            label, textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() },
            style = TextStyle(fontFamily = StepUpSans, fontWeight = FontWeight.ExtraBold, fontSize = 20.sp, color = Color.White),
        )
        when (val row = card.row) {
            is DrawRow.Count -> NumText(
                stringResource(R.string.dv2_count, row.value), 64.sp, Color.White, unitSize = 22.sp,
                modifier = Modifier.testTag("draw-$key-left"),
            )
            is DrawRow.Gift -> NumText(stringResource(R.string.dv2_count, row.value), 64.sp, Color.White, unitSize = 22.sp)
            DrawRow.Pending -> Text(
                stringResource(R.string.dv2_pending_value),
                style = TextStyle(fontFamily = StepUpSans, fontWeight = FontWeight.ExtraBold, fontSize = 34.sp, color = Color.White),
                modifier = Modifier.padding(vertical = 10.dp).semantics { liveRegion = LiveRegionMode.Polite }.testTag("draw-pending"),
            )
            is DrawRow.Unknown -> Text(
                DASH, style = TextStyle(fontFamily = StepUpSans, fontWeight = FontWeight.ExtraBold, fontSize = 44.sp, color = Color.White),
                modifier = Modifier.padding(vertical = 4.dp).testTag("draw-$key-unknown"),
            )
        }
    }
}

@Composable
private fun boxName(kind: DrawKind): String = stringResource(if (kind == DrawKind.PREMIUM) R.string.boxes_premium else R.string.boxes_normal)

/** 이름 아래 상태 한 줄 — 상급의 지갑 상태(연결 전 · 연결 필요) · 선물 칸. 일시 중단은 따로 알약으로 */
@Composable
private fun panelSub(card: DrawHomeCard, status: DrawStatus?, web3: Boolean): String? = when {
    // 로그인 전 — 수 대신 한 줄(무대에 한 번)
    card.action == DrawCardAction.SignIn -> stringResource(R.string.dv3_signed_out_title)
    // 연결 전 — 이름 자리가 이미 "처음 연결하면"이다
    card.kind == DrawKind.PREMIUM && card.action == DrawCardAction.Connect -> null
    card.kind == DrawKind.PREMIUM && status?.premiumMode(web3) == PremiumMode.Reconnect -> stringResource(R.string.dv3_state_wallet_needed)
    else -> null
}

/** 수 아래 한 줄 — 무료는 출처별 남은 수, 상급은 다음 1회까지의 거리(서버 값) · 오늘 한도 · 다시 연결 · 결과 대기 */
@Composable
private fun panelDetail(card: DrawHomeCard, status: DrawStatus?, web3: Boolean): String? {
    if (card.action == DrawCardAction.SignIn) return null
    if (status == null) return null
    if (card.row == DrawRow.Pending) return stringResource(R.string.draw_blue_pending_hint)
    return if (card.kind == DrawKind.FREE) {
        when {
            status.signupLeft > 0 -> stringResource(R.string.draw_blue_free_breakdown, status.signupLeft, status.dailyLeft.coerceAtLeast(0))
            else -> null
        }
    } else {
        when (status.premiumMode(web3)) {
            PremiumMode.Gift, PremiumMode.Connect -> null
            PremiumMode.Reconnect -> stringResource(R.string.draw_blue_reconnect_hint)
            else -> when {
                status.runCapReached -> stringResource(R.string.dv2_run_capped)
                status.runStepMeters > 0 -> stringResource(R.string.dv2_next_premium, DrawDistance.remainingKm(status.metersToNextPremium))
                else -> null
            }
        }
    }
}

/** 무대 아래 버튼 — 뽑을 수 있으면 "N회 뽑기"(반투명) + "1회 뽑기"(흰), 아니면 그 상태의 행동 하나 */
@Composable
private fun StageButtons(
    card: DrawHomeCard,
    status: DrawStatus?,
    actions: DrawActions,
    onSheet: (DrawSheet) -> Unit,
    key: String,
    web3: Boolean,
) {
    val tag = Modifier.testTag("draw-$key-action")
    when (card.action) {
        DrawCardAction.Draw -> {
            // 남은 수(서버 값)가 둘 이상이면 왼쪽에 "N회 뽑기"(남은 수까지, 10회까지). 하나면 한 번 뽑기만
            val many = status?.shownLeft(card.kind, web3)?.coerceAtMost(DrawViewModel.BATCH) ?: 0
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                if (many >= 2) {
                    StagePill(
                        stringResource(R.string.v13_draw_n, many), { actions.onDrawMany(card.kind, many) },
                        Modifier.weight(.42f).testTag("draw-$key-many"), glass = true,
                    )
                }
                StagePill(stringResource(R.string.sb_draw_one), { actions.onDraw(card.kind) }, Modifier.weight(.58f).then(tag))
            }
        }
        DrawCardAction.FreeInfo -> StagePill(stringResource(R.string.dv2_action_free_info), { onSheet(DrawSheet.FreeEmpty) }, Modifier.fillMaxWidth().then(tag))
        DrawCardAction.RunInfo -> StagePill(stringResource(R.string.dv2_action_run), { onSheet(DrawSheet.RunChances) }, Modifier.fillMaxWidth().then(tag))
        DrawCardAction.Connect -> StagePill(
            stringResource(R.string.dv2_action_connect, status?.giftOnLink ?: 0), { onSheet(DrawSheet.WalletBenefit) }, Modifier.fillMaxWidth().then(tag),
        )
        // DRAW24 — 선물은 다시 주지 않는다. 연결은 지갑 고르기에서
        DrawCardAction.Reconnect -> StagePill(stringResource(R.string.dv2_action_reconnect), actions.onConnectWallet, Modifier.fillMaxWidth().then(tag))
        DrawCardAction.Paused -> StagePill(stringResource(R.string.dv2_action_paused), {}, Modifier.fillMaxWidth().then(tag), enabled = false)
        // 상급 기회가 없으면 받는 길로(기회 받는 방법 — 지금 탭인 상급 쪽이 열린다)
        DrawCardAction.Spent -> StagePill(stringResource(R.string.dv2_rules_title), { onSheet(DrawSheet.Rules) }, Modifier.fillMaxWidth().then(tag))
        // 스토어 판 — 연결 전 · 상급 기회 0 이면 여기서 바로 지갑 고르기 창(블록체인 판의 Connect 는 혜택 시트를 먼저)
        DrawCardAction.LinkGift -> StagePill(
            stringResource(R.string.dv2_action_connect, status?.giftOnLink ?: 0), actions.onConnectWallet,
            Modifier.fillMaxWidth().testTag("draw-$key-connect"),
        )
        DrawCardAction.Check -> StagePill(stringResource(R.string.dv2_action_check), actions.onCheckPending, Modifier.fillMaxWidth().then(tag))
        DrawCardAction.Loading -> StagePill(stringResource(R.string.dv2_action_loading), {}, Modifier.fillMaxWidth().then(tag), enabled = false)
        DrawCardAction.Reload -> StagePill(stringResource(R.string.dv2_action_reload), actions.onRetry, Modifier.fillMaxWidth().then(tag))
        // DRAW28 — 로그인 화면으로(로그인할 수 없는 빌드면 누를 수 없다)
        DrawCardAction.SignIn -> {
            val signIn = actions.onSignIn
            if (signIn != null) StagePill(stringResource(R.string.dv3_action_sign_in), signIn, Modifier.fillMaxWidth().then(tag))
            else StagePill(stringResource(R.string.dv2_action_sign_in), {}, Modifier.fillMaxWidth().then(tag), enabled = false)
        }
    }
}

/** DRAW18 러닝 반영 · 다시 연결 — 서버 값이 바뀐 것을 확인했을 때만 잠깐. 하단 탭 위 12dp, 버튼을 가리지 않는다 */
@Composable
internal fun DrawToast(text: String?, modifier: Modifier = Modifier) {
    com.stepup.android.ui.experience.ToastCue(text)
    if (text == null) return
    val t = runTone()
    val shape = RoundedCornerShape(14.dp)
    Row(
        modifier.fillMaxWidth().heightIn(min = 48.dp).clip(shape).background(t.panel).border(1.dp, t.panelEdge, shape)
            .padding(horizontal = 16.dp, vertical = 10.dp)
            .semantics { liveRegion = LiveRegionMode.Polite },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(Modifier.size(22.dp).clip(RoundedCornerShape(11.dp)).background(t.cyan.copy(alpha = 0.18f)), contentAlignment = Alignment.Center) {
            Icon(Icons.Filled.Check, contentDescription = null, tint = t.cyan, modifier = Modifier.size(14.dp))
        }
        Text(text, style = runTextStyle(15.sp, t.text, FontWeight.SemiBold))
    }
}
