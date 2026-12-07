package com.stepup.android.ui.screens.gacha

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.BoxStatus
import com.stepup.android.domain.DrawKind
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpFonts

/*
 * 뽑기 메인의 "SUP로 상자 사기" 카드(2026-12-02 — 테스터 "SUP 로 상자 사는 곳이 상자 받는 곳 시트 맨 아래에 숨어 있다").
 * 무대 바로 아래에 상자 둘(일반 · 상급) — 값 · 이번 기간에 남은 수(또는 못 사는 까닭) · "사기". "사기"는 상자 사기 판(16)을 열고 그 상자의
 * 확인 창을 바로 띄운다(사기는 늘 확인 한 번 뒤 box_buy — [BoxShopViewModel]). 값 · 한도 · 잔고는 모두 서버 box_status.
 * 상자는 뽑기 기회라 등급별 확률(기회 받는 방법 시트)로 가는 줄을 함께 둔다. 팔지 않는 상자는 줄이 없고, 둘 다 팔지 않으면 카드가 없다.
 */

/** 카드에 보일 사기 칸 — 팔지 않는 상자는 뺀다 */
internal fun BoxStatus.shownBuyViews(): List<BoxBuyView> =
    listOf(buyView(BoxKind.NORMAL), buyView(BoxKind.PREMIUM)).filter { it.block != BoxBuyBlock.NOT_SELLING }

/** 카드 높이 어림 — 무대 높이를 셀 때 뺀다(머리 52 · 줄마다 80, 큰 글씨면 그 배율만큼) */
internal fun boxBuyCardHeight(rows: Int, fontScale: Float): Dp =
    if (rows <= 0) 0.dp else (52 + rows * 80).dp * fontScale.coerceAtLeast(1f)

@Composable
internal fun DrawBoxBuyCard(
    views: List<BoxBuyView>,
    onBuy: (BoxKind) -> Unit,
    onShop: () -> Unit,
    onOdds: () -> Unit,
    modifier: Modifier = Modifier,
) {
    if (views.isEmpty()) return
    val c = StepUpUi.colors
    WhiteCard(modifier.testTag("draw-box-buy")) {
        Row(
            Modifier.fillMaxWidth().padding(start = 16.dp, end = 8.dp, top = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                stringResource(Res.string.sb_buy_with_sup),
                style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp, fontWeight = FontWeight.Bold, color = c.label),
                modifier = Modifier.weight(1f).semantics { heading() }
                    .feedbackClickable(role = Role.Button, onClick = onShop).padding(vertical = 12.dp).testTag("draw-box-buy-open"),
            )
            Text(
                stringResource(Res.string.dv2_rules_odds),
                style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, color = c.accentText),
                modifier = Modifier.clip(CircleShape).feedbackClickable(role = Role.Button, onClick = onOdds)
                    .padding(horizontal = 8.dp, vertical = 12.dp).testTag("draw-box-buy-odds"),
            )
        }
        views.forEachIndexed { i, view ->
            if (i > 0) CardDivider()
            BuyRow(view, onBuy)
        }
    }
}

@Composable
private fun BuyRow(view: BoxBuyView, onBuy: (BoxKind) -> Unit) {
    val c = StepUpUi.colors
    val normal = view.kind == BoxKind.NORMAL
    val key = if (normal) "normal" else "premium"
    val ink = if (normal) StageBlue else CardViolet
    Row(
        Modifier.fillMaxWidth().heightIn(min = 80.dp).padding(horizontal = 16.dp, vertical = 10.dp).testTag("draw-box-buy-$key"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BoxArt(if (normal) DrawKind.FREE else DrawKind.PREMIUM, Modifier.width(72.dp))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}) {
            Text(
                stringResource(if (normal) Res.string.boxes_normal else Res.string.boxes_premium),
                style = StepUpUi.type.rowTitle.copy(color = c.label),
            )
            NumText(
                stringResource(Res.string.price_sup, supText(view.price)), 20.sp, ink, unitSize = 13.sp,
                modifier = Modifier.testTag("draw-box-buy-$key-price"),
            )
            val sub = when (view.block) {
                BoxBuyBlock.LIMIT -> stringResource(if (normal) Res.string.boxes_block_limit_day else Res.string.boxes_block_limit_week)
                BoxBuyBlock.BALANCE -> stringResource(Res.string.boxes_block_balance)
                else -> stringResource(if (normal) Res.string.sb_left_today else Res.string.sb_left_week, (view.limit - view.bought).coerceAtLeast(0))
            }
            Text(sub, style = StepUpUi.type.rowSubtitle.copy(color = c.secondaryLabel), modifier = Modifier.testTag("draw-box-buy-$key-sub"))
        }
        Spacer(Modifier.width(10.dp))
        val enabled = view.canBuy
        Box(
            Modifier.heightIn(min = 44.dp).widthIn(min = 72.dp).clip(CircleShape)
                .background(if (enabled) ink else c.fill)
                .feedbackClickable(enabled = enabled, role = Role.Button, onClick = { onBuy(view.kind) })
                .padding(horizontal = 16.dp).testTag("draw-box-buy-$key-action"),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                stringResource(Res.string.boxes_buy), maxLines = 1,
                style = TextStyle(
                    fontFamily = StepUpFonts.sans, fontWeight = FontWeight.ExtraBold, fontSize = 16.sp,
                    color = if (enabled) Color.White else c.tertiaryLabel,
                ),
            )
        }
    }
}
