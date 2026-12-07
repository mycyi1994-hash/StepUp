package com.stepup.android.ui.screens.gacha

import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.BoxStatus
import com.stepup.android.domain.DrawKind
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.SupPill
import com.stepup.android.ui.theme.StepUpFonts

/*
 * 상자 사기(2026-12-01 리디자인 16) — 꽉 찬 화면에 큰 카드 둘: 일반 상자(파랑 · 빗금) · 상급 상자(보라 · 점). 카드마다 상자 · 값 ·
 * 이번 기간에 남은 수 · "사기". 묶음 상품은 없다. 값 · 한도 · 잔고는 서버 box_status, 사기는 확인 한 번 뒤 box_buy(요청 번호 —
 * [BoxShopViewModel]). 팔지 않는 상자는 카드를 두지 않는다.
 */

@Composable
internal fun BoxShopPage(
    boxes: BoxStatus?,
    step: BoxStep,
    loading: Boolean,
    failed: Boolean,
    onAsk: (BoxKind) -> Unit,
    onConfirm: () -> Unit,
    onCancel: () -> Unit,
    onReload: () -> Unit,
    onClose: () -> Unit,
) {
    DrawFullPage(onDismiss = onClose) {
        BoxShopContent(boxes, step, loading, failed, onAsk, onReload, onClose, Modifier.statusBarsPadding().navigationBarsPadding())
    }
    when (step) {
        is BoxStep.Confirm -> if (boxes != null) BoxConfirmSheet(boxes, step.kind, retry = step.retry, buying = false, onConfirm = onConfirm, onCancel = onCancel)
        is BoxStep.Buying -> if (boxes != null) BoxConfirmSheet(boxes, step.kind, retry = false, buying = true, onConfirm = {}, onCancel = {})
        is BoxStep.Home -> Unit
    }
}

/** 판의 몸(창 없이) — 화면 확인(캡처)도 이것을 그린다 */
@Composable
internal fun BoxShopContent(
    boxes: BoxStatus?,
    step: BoxStep,
    loading: Boolean,
    failed: Boolean,
    onAsk: (BoxKind) -> Unit,
    onReload: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = StepUpUi.colors
    BoxWithConstraints(Modifier.fillMaxSize().background(c.background).testTag("box-shop")) {
        val height = maxHeight
        Column(modifier.fillMaxSize().padding(horizontal = 16.dp)) {
            PageHeader(stringResource(Res.string.sb_box_shop), onClose, trailing = { SupPill(boxes?.balance, onClick = null) })
            if (boxes == null) {
                Column(Modifier.fillMaxWidth().padding(top = 24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    SheetBody(stringResource(if (failed && !loading) Res.string.boxes_failed else Res.string.boxes_loading))
                    if (failed && !loading) DrawButton(stringResource(Res.string.dv2_action_reload), onReload, Modifier.testTag("boxes-reload"))
                }
                return@Column
            }
            val views = listOf(boxes.buyView(BoxKind.NORMAL), boxes.buyView(BoxKind.PREMIUM)).filter { it.block != BoxBuyBlock.NOT_SELLING }
            val note = (step as? BoxStep.Home)?.note
            // 두 카드가 화면을 채운다 — 머리 · 알림을 뺀 높이를 나눈다(작은 화면 · 큰 글씨면 최소 높이로 두고 넘긴다)
            val fontScale = LocalDensity.current.fontScale.coerceAtLeast(1f)
            val free = height - 60.dp - (if (note != null) 72.dp else 0.dp) - 48.dp
            val cardHeight: Dp = if (views.isEmpty()) 0.dp else boxCardHeight((free - 14.dp * (views.size - 1)) / views.size, fontScale)
            Column(
                Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()).padding(top = 8.dp, bottom = 16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                if (note != null) BoxNoteLine(note, boxes)
                if (views.isEmpty()) SheetBody(stringResource(Res.string.boxes_block_selling))
                views.forEach { view -> ShopCard(view, onAsk, Modifier.fillMaxWidth().height(cardHeight)) }
            }
        }
    }
}

/** 상자 카드 — 왼쪽 위 무엇을 주는지 · 이름, 오른쪽 위 값 · 남은 수(또는 못 사는 까닭), 가운데 상자, 아래 "사기" */
@Composable
private fun ShopCard(view: BoxBuyView, onAsk: (BoxKind) -> Unit, modifier: Modifier) {
    val normal = view.kind == BoxKind.NORMAL
    val key = if (normal) "normal" else "premium"
    val shape = RoundedCornerShape(30.dp)
    val ink = if (normal) StageBlue else CardViolet
    Column(
        modifier.then(if (normal) Modifier.blueStage(shape) else Modifier.violetDots(shape)).padding(20.dp).testTag("boxes-buy-$key"),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}) {
                Text(
                    stringResource(if (normal) Res.string.v13_boxes_normal_reward else Res.string.v13_boxes_premium_reward),
                    style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, color = Color.White.copy(alpha = .82f)),
                )
                Text(
                    stringResource(if (normal) Res.string.boxes_normal else Res.string.boxes_premium),
                    style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.ExtraBold, fontSize = 26.sp, color = Color.White),
                    modifier = Modifier.semantics { heading() },
                )
            }
            Column(horizontalAlignment = Alignment.End, modifier = Modifier.semantics(mergeDescendants = true) {}) {
                NumText(
                    stringResource(Res.string.price_sup, supText(view.price)), 38.sp, Color.White, unitSize = 20.sp,
                    modifier = Modifier.testTag("boxes-buy-$key-price"),
                )
                val sub = when (view.block) {
                    BoxBuyBlock.LIMIT -> stringResource(if (normal) Res.string.boxes_block_limit_day else Res.string.boxes_block_limit_week)
                    BoxBuyBlock.BALANCE -> stringResource(Res.string.boxes_block_balance)
                    else -> stringResource(if (normal) Res.string.sb_left_today else Res.string.sb_left_week, (view.limit - view.bought).coerceAtLeast(0))
                }
                Text(
                    sub, textAlign = TextAlign.End,
                    style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, color = Color.White.copy(alpha = .85f)),
                    modifier = Modifier.padding(top = 2.dp).testTag("boxes-buy-$key-sub"),
                )
            }
        }
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            BoxArt(if (normal) DrawKind.FREE else DrawKind.PREMIUM, Modifier.fillMaxWidth(.82f).widthIn(max = 320.dp))
        }
        Spacer(Modifier.height(6.dp))
        StagePill(
            stringResource(Res.string.boxes_buy), { onAsk(view.kind) }, Modifier.fillMaxWidth().heightIn(min = 56.dp).testTag("boxes-buy-$key-action"),
            enabled = view.canBuy, ink = ink,
        )
    }
}

/**
 * 상자 카드 한 장의 높이 — 나눈 높이 [share] 를 300(큰 글씨면 그 배율만큼) ~ 460 안으로. 글씨가 아주 크면(× 1.53 넘게) 아래 끝이 위 끝을 넘어
 * coerceIn 이 멈추므로(IllegalArgumentException) 그때는 위 끝을 아래 끝까지 올린다 — 카드는 최소 높이로 두고 화면이 넘긴다
 */
internal fun boxCardHeight(share: Dp, fontScale: Float): Dp {
    val min = 300.dp * fontScale.coerceAtLeast(1f)
    return share.coerceIn(min, maxOf(460.dp, min))
}
