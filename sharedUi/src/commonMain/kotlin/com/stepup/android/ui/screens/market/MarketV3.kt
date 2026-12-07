package com.stepup.android.ui.screens.market

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.data.remote.ModelKey
import com.stepup.android.data.remote.QuoteRow
import com.stepup.android.domain.MarketFeature
import com.stepup.android.domain.ShoeTier
import com.stepup.android.domain.tier
import com.stepup.android.ui.components.DetailPage
import com.stepup.android.ui.components.ShoeGradeBadge
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.formatSupDown
import com.stepup.android.ui.components.label
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.items.careCard
import com.stepup.android.ui.screens.items.numberText
import com.stepup.android.ui.screens.items.shoeName
import com.stepup.android.ui.theme.StepUpFonts

/*
 * 신발 거래소 3판(2026-12-01 신발 탭 시안 18) — 머리 "신발 거래소" + 거래 가능 SUP, 거래 멈춤 띠(방석 스댕이 — MarketFeature.TRADING 이
 * false 일 때), 등급 칩(전체 + 시세판에 있는 등급), 모델마다 마지막 거래 값(서버 시세판 `market_quotes_v2`). 판매 버튼은 없다 —
 * 모델을 누르면 그 장(MarketModelScreen — 거래 멈춤이면 그 화면도 사고팔기를 막는다). 올린 매물 · 입찰이 남아 있으면 아래에서 거둔다.
 */
@Composable
fun MarketBoardScreen(
    board: MarketBoard,
    message: MarketMessage?,
    onBack: () -> Unit,
    onOpenModel: (ModelKey) -> Unit,
    onCancelListing: (Long) -> Unit,
    onCancelBid: (Long) -> Unit,
    onRetry: () -> Unit,
    onConsumeMessage: () -> Unit,
) {
    val c = StepUpUi.colors
    var tierKey by rememberSaveable { mutableStateOf<String?>(null) }
    val tiers = board.quotes.map { previewSneaker(it.key).tier }.distinct().sortedBy { it.ordinal }
    val shown = tierKey?.let { key -> board.quotes.filter { previewSneaker(it.key).tier.key == key } } ?: board.quotes
    val listed = board.mine?.sneakers.orEmpty().filter { it.status == "LISTED" && it.listingId != null }
    val bids = board.mine?.bids.orEmpty()
    DetailPage(
        title = stringResource(Res.string.sv3c_market_title),
        onBack = onBack,
        trailing = {
            if (!board.loading && board.problem == null) SupBalancePill(board.tradable)
        },
    ) {
        if (message != null) {
            item(key = "message") {
                Box(Modifier.padding(bottom = 12.dp).feedbackClickable(onClick = onConsumeMessage)) { MarketMessageBar(message) }
            }
        }
        if (!MarketFeature.TRADING) {
            item(key = "paused") { PausedBanner(reclaim = listed.isNotEmpty() || bids.isNotEmpty()) }
        }
        when {
            board.problem != null -> item(key = "problem") {
                MarketProblemNote(board.problem, Modifier.padding(top = 16.dp), onRetry = onRetry)
            }
            board.loading -> item(key = "loading") {
                Text(stringResource(Res.string.feed_loading), color = c.secondaryLabel, fontSize = 15.sp, fontFamily = StepUpFonts.sans,
                    modifier = Modifier.padding(top = 20.dp))
            }
            else -> {
                if (tiers.size > 1) {
                    item(key = "chips") {
                        Row(
                            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(top = 16.dp, bottom = 4.dp),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            GradeChip(stringResource(Res.string.sv3c_market_all), tierKey == null, "market-chip-all") { tierKey = null }
                            tiers.forEach { t -> GradeChip(t.label(), tierKey == t.key, "market-chip-${t.key}") { tierKey = t.key } }
                        }
                    }
                }
                if (shown.isEmpty()) {
                    item(key = "empty") {
                        Text(stringResource(Res.string.market_quotes_empty), color = c.secondaryLabel, fontSize = 15.sp, fontFamily = StepUpFonts.sans,
                            modifier = Modifier.padding(top = 20.dp))
                    }
                }
                shown.forEach { quote ->
                    item(key = "quote-${quote.key}") {
                        Spacer(Modifier.height(12.dp))
                        QuoteRowV3(quote, onClick = { onOpenModel(quote.key) })
                    }
                }
                if (listed.isNotEmpty() || bids.isNotEmpty()) {
                    item(key = "mine-title") {
                        Text(stringResource(Res.string.market_section_mine), style = StepUpUi.type.section, color = c.label,
                            modifier = Modifier.padding(top = 26.dp, bottom = 2.dp))
                    }
                    listed.forEach { row ->
                        item(key = "listed-${row.id}") {
                            Spacer(Modifier.height(10.dp))
                            MineRow(
                                key = ModelKey(row.faction, row.rarity, row.variant), name = board.ownShoes[row.id]?.shoeName(),
                                price = row.listingPrice, action = stringResource(Res.string.market_cancel_listing),
                                onAction = { row.listingId?.let(onCancelListing) }, tag = "market-listed-${row.id}",
                            )
                        }
                    }
                    bids.forEach { row ->
                        item(key = "bid-${row.id}") {
                            Spacer(Modifier.height(10.dp))
                            MineRow(
                                key = row.key, name = null, price = row.price, action = stringResource(Res.string.market_cancel_bid),
                                onAction = { onCancelBid(row.id) }, tag = "market-bid-${row.id}",
                            )
                        }
                    }
                }
            }
        }
    }
}

/** 거래에 쓸 수 있는 SUP(서버 원장) — 파란 원 S · 숫자 · SUP */
@Composable
private fun SupBalancePill(amount: Double) {
    val c = StepUpUi.colors
    Row(
        Modifier.clip(CircleShape).background(c.fill).padding(start = 6.dp, end = 14.dp, top = 6.dp, bottom = 6.dp)
            .testTag("market-balance"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(28.dp).clip(CircleShape).background(c.primary), contentAlignment = Alignment.Center) {
            Text("S", color = Color.White, fontSize = 14.sp, fontFamily = StepUpFonts.numbers, fontWeight = FontWeight.Bold)
        }
        Spacer(Modifier.width(8.dp))
        Text(numberText(formatSupDown(amount, 2) + " SUP", 17.sp, c.label, unitScale = .9f), maxLines = 1)
    }
}

/** 거래 멈춤 띠 — 옅은 노란 면 · 방석 위 스댕이 · "지금은 거래를 쉬고 있어요" */
@Composable
private fun PausedBanner(reclaim: Boolean) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(24.dp)
    val bg = if (c.dark) Color(0xFF2A2214) else Color(0xFFFFF6E3)
    val line = if (c.dark) Color(0xFF6B5524) else Color(0xFFF2CC7A)
    val sub = if (c.dark) Color(0xFFE5C27A) else Color(0xFF9A6B12)
    Row(
        Modifier.fillMaxWidth().clip(shape).background(bg).border(1.5.dp, line, shape)
            .padding(horizontal = 16.dp, vertical = 14.dp).semantics(mergeDescendants = true) {}.testTag("market-paused"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(78.dp).clip(CircleShape).background(Color.White).border(2.dp, line, CircleShape), contentAlignment = Alignment.Center) {
            Image(painterResource(Res.drawable.pup_soon_cushion), null, Modifier.size(74.dp).clip(CircleShape), contentScale = ContentScale.Crop,
                alignment = androidx.compose.ui.BiasAlignment(0.66f, 0f))
        }
        Spacer(Modifier.width(16.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(stringResource(Res.string.market_trading_paused_short), style = StepUpUi.type.rowTitle.copy(fontSize = 18.sp), color = c.label)
            if (reclaim) {
                Text(stringResource(Res.string.sv3c_market_reclaim), color = sub, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, fontFamily = StepUpFonts.sans)
            }
        }
    }
}

/** 등급 칩 — 고르면 짙은 알약(흰 글), 아니면 흰 알약 · 옅은 선 */
@Composable
private fun GradeChip(text: String, selected: Boolean, tag: String, onClick: () -> Unit) {
    val c = StepUpUi.colors
    Box(
        Modifier.heightIn(min = 44.dp).clip(CircleShape)
            .background(if (selected) c.segmentThumb else c.card)
            .border(1.dp, if (selected) c.segmentThumb else c.separator, CircleShape)
            .feedbackClickable(role = Role.Tab, onClick = onClick)
            .semantics { this.selected = selected }
            .padding(horizontal = 20.dp).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, color = if (selected) c.segmentOn else c.secondaryLabel, fontSize = 16.sp, fontWeight = FontWeight.Bold, fontFamily = StepUpFonts.sans)
    }
}

/** 모델 한 줄 — 그림 · 이름 · 등급, 오른쪽 마지막 거래 값(없으면 "거래 없음") */
@Composable
private fun QuoteRowV3(quote: QuoteRow, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val key = quote.key
    val tier: ShoeTier = previewSneaker(key).tier
    Row(
        Modifier.fillMaxWidth().heightIn(min = 104.dp).careCard(26.dp)
            .feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 12.dp).testTag("market-quote-${key.modelId ?: key.variant}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.width(100.dp).height(76.dp).clip(RoundedCornerShape(18.dp)).background(c.fillSecondary), contentAlignment = Alignment.Center) {
            MarketShoeThumb(key, Modifier.width(94.dp).height(68.dp))
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(modelName(key), style = StepUpUi.type.rowTitle.copy(fontSize = 18.sp), color = c.label, maxLines = 2, overflow = TextOverflow.Ellipsis)
            ShoeGradeBadge(tier, decorative = true)
        }
        Spacer(Modifier.width(8.dp))
        Column(horizontalAlignment = Alignment.End) {
            val last = quote.lastPrice
            if (last != null) {
                Text(numberText(formatSupDown(last, 2) + " SUP", 21.sp, c.label, unitScale = .7f), maxLines = 1)
                Text(stringResource(Res.string.sv3c_market_last), color = c.tertiaryLabel, fontSize = 13.sp, fontFamily = StepUpFonts.sans,
                    fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 2.dp))
            } else {
                Text(stringResource(Res.string.sv3c_market_no_trade), color = c.tertiaryLabel, fontSize = 14.sp, fontFamily = StepUpFonts.sans,
                    fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

/** 내가 올린 매물 · 걸어 둔 입찰 — 그림 · 이름 · 값, 오른쪽 거두기 */
@Composable
private fun MineRow(key: ModelKey, name: String?, price: Double?, action: String, onAction: () -> Unit, tag: String) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 84.dp).careCard(22.dp).padding(horizontal = 12.dp, vertical = 10.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        MarketShoeThumb(key, Modifier.width(84.dp).height(58.dp))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(name ?: modelName(key), style = StepUpUi.type.rowTitle, color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (price != null) Text(numberText(formatSupDown(price, 2) + " SUP", 17.sp, c.secondaryLabel, unitScale = .75f), maxLines = 1)
        }
        Text(
            action, color = c.accentText, fontSize = 14.sp, fontWeight = FontWeight.Bold, fontFamily = StepUpFonts.sans,
            modifier = Modifier.clip(CircleShape).background(c.fill).feedbackClickable(role = Role.Button, onClick = onAction)
                .padding(horizontal = 14.dp, vertical = 9.dp).testTag("$tag-cancel"),
        )
    }
}
