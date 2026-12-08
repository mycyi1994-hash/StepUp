package com.stepup.android.ui.lite

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Tv
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.net.toUri
import com.stepup.android.R
import com.stepup.android.ads.LiteBillingImpl
import com.stepup.android.ads.LiteMoney
import com.stepup.android.ads.PlusOffer
import com.stepup.android.data.repo.LiteNoadsOutcome
import com.stepup.android.data.repo.LitePlusFlow
import com.stepup.android.data.repo.LitePlusOutcome
import com.stepup.android.domain.lite.LiteEconomyV2
import com.stepup.android.domain.lite.LiteFormat
import com.stepup.android.ui.components.LockCover
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import kotlinx.coroutines.launch
import java.time.ZoneId

/*
 * LITE 경제 2판(서버 0144) — StepUp 플러스 구독(Play 결제 → 서버 확인)과 포인트 쓰기의 "광고 없는 하루".
 * 플러스가 켜졌다 · 광고가 꺼졌다는 글은 서버가 답한 뒤에만 띄운다. 플러스는 포인트를 주지 않는다(광고로 받던 것을 광고 없이 받을 뿐).
 */

/** Play 의 플러스 상품 — 읽는 중 · 있음 · 없음(Play 밖에서 깐 앱 · 상품 없음 · 결제 라이브러리 없는 판) */
sealed interface LitePlusOffer {
    data object Loading : LitePlusOffer
    data class Ready(val offer: PlusOffer) : LitePlusOffer
    data object None : LitePlusOffer
}

/** 플러스 화면(2판) — 서버가 플러스를 알면 구독 중 · 언제까지, 아니면 Play 가격과 구독하기 */
@Composable
internal fun LitePlusScreen(economy: LiteEconomyV2, onBack: () -> Unit) {
    val context = LocalContext.current
    val notice = LocalLiteNotice.current
    val scope = rememberCoroutineScope()
    val now = remember(economy) { System.currentTimeMillis() }
    val active = economy.plus.activeAt(now)
    var offer by remember { mutableStateOf<LitePlusOffer>(if (LiteBillingImpl.available) LitePlusOffer.Loading else LitePlusOffer.None) }
    LaunchedEffect(active) {
        if (active || !LiteBillingImpl.available) return@LaunchedEffect
        offer = runCatching { LiteBillingImpl.plusOffer(context.applicationContext) }.getOrNull()
            ?.let { LitePlusOffer.Ready(it) } ?: LitePlusOffer.None
    }
    var working by remember { mutableStateOf(false) }
    LitePlusContent(
        economy = economy, offer = offer, working = working, onBack = onBack, nowMs = now,
        onBuy = buy@{
            if (working) return@buy
            val activity = context.liteActivity() ?: return@buy notice(context.getString(R.string.lmo_failed), false)
            working = true
            scope.launch {
                val outcome = try {
                    LitePlusFlow.shared.buyPlus { uid -> LiteBillingImpl.buyPlus(activity, uid) }
                } finally {
                    working = false
                }
                LitePlusText.of(context, outcome)?.let { (text, ok) -> notice(text, ok) }
            }
        },
        onManage = { openPlusManage(context) },
    )
}

/** 플러스 화면 그림 — 상태 없는 것(화면 캡처 검사가 바로 그린다) */
@Composable
fun LitePlusContent(
    economy: LiteEconomyV2,
    offer: LitePlusOffer,
    working: Boolean,
    onBack: () -> Unit = {},
    onBuy: () -> Unit = {},
    onManage: () -> Unit = {},
    nowMs: Long = System.currentTimeMillis(),
    zone: ZoneId = ZoneId.of("Asia/Seoul"),
) {
    val c = Lite.colors
    val active = economy.plus.activeAt(nowMs)
    Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.navigationBars).testTag("lite-plus")) {
        LiteHeader(stringResource(R.string.lsh_noads_title), onBack)
        LiteFillColumn(Modifier.weight(1f)) {
            LitePupScene(Modifier.fillMaxWidth().weight(1f).heightIn(min = 160.dp), focus = .42f, radius = 26.dp)
            Spacer(Modifier.height(12.dp))
            val shape = RoundedCornerShape(22.dp)
            Column(
                Modifier.fillMaxWidth().clip(shape).background(c.panel, shape).border(2.dp, c.blue.copy(alpha = .45f), shape)
                    .padding(18.dp).testTag("lite-plus-plan"),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.lsh_plus_name), style = liteText(18.sp, c.text, FontWeight.Bold), modifier = Modifier.weight(1f))
                    when {
                        active -> PlanChip(stringResource(R.string.lmo_plus_active), Modifier.testTag("lite-plus-active"))
                        offer is LitePlusOffer.Ready -> Text(
                            stringResource(R.string.lmo_plus_price, offer.offer.priceText),
                            style = liteText(15.sp, c.text, FontWeight.Bold), modifier = Modifier.testTag("lite-plus-price"),
                        )
                        else -> Unit
                    }
                }
                Column(Modifier.padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(R.string.lmo_plus_benefit_ads, R.string.lmo_plus_benefit_instant, R.string.lmo_plus_benefit_stamina).forEach { line ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.size(20.dp).clip(CircleShape).background(c.blue), contentAlignment = Alignment.Center) {
                                Icon(Icons.Rounded.Check, null, tint = Color.White, modifier = Modifier.size(14.dp))
                            }
                            Spacer(Modifier.width(8.dp))
                            Text(stringResource(line), style = liteText(14.sp, c.text, FontWeight.SemiBold))
                        }
                    }
                }
                val note = when {
                    active -> economy.plus.untilMs?.let { stringResource(R.string.lmo_plus_until, liteDay(it, zone)) }
                    offer == LitePlusOffer.None -> stringResource(R.string.lmo_plus_store_only)
                    else -> null
                }
                if (note != null) {
                    Text(
                        note, style = liteText(13.sp, c.label, FontWeight.Medium, 1.4f),
                        modifier = Modifier.padding(top = 12.dp).testTag("lite-plus-note"),
                    )
                }
            }
            Spacer(Modifier.height(12.dp))
            when {
                active -> LitePrimaryButton(stringResource(R.string.lmo_plus_manage), onManage, Modifier.testTag("lite-plus-manage"))
                offer is LitePlusOffer.Ready -> LitePrimaryButton(
                    stringResource(if (working) R.string.lmo_working else R.string.lsh_subscribe),
                    onClick = { if (!working) onBuy() }, modifier = Modifier.testTag("lite-plus-buy"),
                )
                else -> Unit
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

@Composable
private fun PlanChip(text: String, modifier: Modifier = Modifier) {
    val c = Lite.colors
    Box(modifier.clip(CircleShape).background(c.pointSoft).padding(horizontal = 10.dp, vertical = 5.dp)) {
        Text(text, style = liteText(12.sp, c.pointText, FontWeight.Bold, 1.1f))
    }
}

/** 12월 31일(언어마다 모양은 글자 자원) */
@Composable
private fun liteDay(millis: Long, zone: ZoneId): String {
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0] ?: java.util.Locale.getDefault()
    val pattern = stringResource(R.string.lmo_day_pattern)
    return remember(millis, pattern, locale, zone) {
        runCatching {
            java.time.format.DateTimeFormatter.ofPattern(pattern, locale).format(java.time.Instant.ofEpochMilli(millis).atZone(zone))
        }.getOrDefault("")
    }
}

/** Play 의 구독 관리 화면(해지 · 결제 수단) — 못 열면 조용히 */
private fun openPlusManage(context: Context) {
    val url = "https://play.google.com/store/account/subscriptions?sku=${LiteMoney.PLUS_PRODUCT}&package=${context.packageName}"
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, url.toUri()).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

/** 플러스 결과 → 한 줄 · 좋은 소식인가. 사용자가 닫은 결제 창은 아무 말 없이 */
object LitePlusText {
    fun of(context: Context, outcome: LitePlusOutcome): Pair<String, Boolean>? = when (outcome) {
        is LitePlusOutcome.Active -> context.getString(R.string.lmo_plus_started) to true
        LitePlusOutcome.Cancelled -> null
        LitePlusOutcome.OtherAccount -> context.getString(R.string.lmo_plus_other_account) to false
        LitePlusOutcome.NotFound -> context.getString(R.string.lmo_plus_not_found) to false
        LitePlusOutcome.Checking -> context.getString(R.string.lmo_plus_checking) to false
        LitePlusOutcome.Failed -> context.getString(R.string.lmo_failed) to false
        LitePlusOutcome.Unavailable -> context.getString(R.string.lmo_plus_store_only) to false
    }
}

/** 광고 없는 하루 결과 → 한 줄 · 좋은 소식인가 */
object LiteNoadsText {
    fun of(context: Context, outcome: LiteNoadsOutcome): Pair<String, Boolean> = when (outcome) {
        is LiteNoadsOutcome.Bought -> context.getString(R.string.lmo_noads_bought) to true
        LiteNoadsOutcome.Short -> context.getString(R.string.lmo_noads_short) to false
        LiteNoadsOutcome.Already -> context.getString(R.string.lmo_noads_already) to true
        LiteNoadsOutcome.Failed -> context.getString(R.string.lmo_failed) to false
        LiteNoadsOutcome.Unavailable -> context.getString(R.string.lmo_unavailable) to false
    }
}

/**
 * 포인트 쓰기의 "광고 없는 하루" 칸(2판) — 값([price] P)을 보이고 누르면 확인 창. 이미 꺼져 있으면 그 까닭 한 줄([doneText] — 플러스 · 오늘 광고 없음).
 */
data class LiteNoadsTile(val price: Int, val doneText: Int?, val working: Boolean) {
    companion object {
        /** 2판이고 값이 있을 때만 — 아니면 예전처럼 잠근 칸 */
        fun of(economy: LiteEconomyV2?, nowMs: Long, working: Boolean = false): LiteNoadsTile? {
            val e = economy ?: return null
            if (e.noadsPrice <= 0) return null
            val done = when {
                e.plus.activeAt(nowMs) -> R.string.lmo_noads_plus
                e.noadsAt(nowMs) -> R.string.lmo_noads_today
                else -> null
            }
            return LiteNoadsTile(e.noadsPrice, done, working)
        }
    }
}

/** 열린 상품 칸 — 아이콘 · 이름 · 값(또는 이미 꺼져 있다는 한 줄) */
@Composable
internal fun NoadsItemCard(tile: LiteNoadsTile, onClick: () -> Unit, modifier: Modifier) {
    val c = Lite.colors
    val name = stringResource(R.string.lsh_item_noads)
    val price = "${LiteFormat.count(tile.price.toLong())}${stringResource(R.string.lsh_point_unit)}"
    val status = tile.doneText?.let { stringResource(it) } ?: if (tile.working) stringResource(R.string.lmo_working) else price
    val enabled = tile.doneText == null && !tile.working
    LiteCard(
        modifier.feedbackClickable(enabled = enabled, onClick = onClick)
            .semantics(mergeDescendants = true) { contentDescription = "$name $status" },
    ) {
        Column(Modifier.padding(16.dp)) {
            Box(Modifier.size(44.dp).clip(RoundedCornerShape(12.dp)).background(c.pointSoft), contentAlignment = Alignment.Center) {
                Icon(Icons.Outlined.Tv, null, tint = c.point, modifier = Modifier.size(22.dp))
            }
            Text(name, style = liteText(15.sp, c.text, FontWeight.SemiBold), maxLines = 2, modifier = Modifier.padding(top = 12.dp))
            Spacer(Modifier.height(8.dp))
            Box(
                Modifier.heightIn(min = 28.dp).clip(CircleShape).background(if (tile.doneText != null) c.inset else c.pointSoft)
                    .padding(horizontal = 10.dp, vertical = 4.dp).testTag("lite-noads-status"),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    status, style = if (tile.doneText == null && !tile.working) liteNum(15.sp, c.pointText) else liteText(12.sp, c.label, FontWeight.Bold, 1.1f),
                )
            }
        }
    }
}

/** 광고 없는 하루 확인 창 — "N 포인트로 오늘 밤 12시까지 광고를 끌까요?" · 쓰기 · 취소 */
@Composable
internal fun LiteNoadsDialog(price: Int, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    // 잠금 화면 덮개가 덮고 있으면 창을 띄우지 않는다(LockCover)
    if (LockCover.hidesWindows()) return
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        LiteNoadsCard(price, onConfirm, onDismiss)
    }
}

@Composable
fun LiteNoadsCard(price: Int, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    val c = Lite.colors
    val shape = RoundedCornerShape(28.dp)
    Column(
        Modifier.padding(horizontal = 24.dp).widthIn(max = 380.dp).fillMaxWidth()
            .clip(shape).background(c.panel, shape).border(2.dp, c.text.copy(alpha = if (c.dark) .25f else .9f), shape)
            .padding(start = 24.dp, end = 24.dp, top = 26.dp, bottom = 12.dp).testTag("lite-noads-confirm"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            stringResource(R.string.lsh_item_noads),
            style = liteText(22.sp, c.text, FontWeight.Bold, 1.3f), textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(8.dp))
        Text(
            stringResource(R.string.lmo_noads_ask, price),
            style = liteText(15.sp, c.label, FontWeight.SemiBold, 1.45f), textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(20.dp))
        Box(
            Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(CircleShape).background(c.point)
                .feedbackClickable(onClick = onConfirm).testTag("lite-noads-yes"),
            contentAlignment = Alignment.Center,
        ) {
            Text(stringResource(R.string.lmo_noads_use), style = liteText(18.sp, Color.White, FontWeight.Bold))
        }
        Box(
            Modifier.fillMaxWidth().heightIn(min = 48.dp).feedbackClickable(cue = FeedbackCue.Back, onClick = onDismiss)
                .testTag("lite-noads-no"),
            contentAlignment = Alignment.Center,
        ) {
            Text(stringResource(R.string.lsh_cancel), style = liteText(15.sp, c.label, FontWeight.SemiBold))
        }
    }
}
