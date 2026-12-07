package com.stepup.android.ui.screens.items

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.ShoeRules
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.StatV5Live
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunButtonKind
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunSheetText
import com.stepup.android.ui.components.ShoeArtFull
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.formatSupDown
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.screens.customize.barFraction
import java.math.BigDecimal
import java.math.RoundingMode

/** 시트 고유 이름 — 테스트 · 캡처가 지금 어느 장면인지 본다 */
fun RepairPhase.sceneTag(): String = "repair-" + when (this) {
    RepairPhase.Loading -> "loading"
    is RepairPhase.Confirm -> when {
        changed -> "changed"
        quote.free -> "free"
        else -> "confirm"
    }
    is RepairPhase.Insufficient -> if (partial != null) "partial" else "insufficient"
    is RepairPhase.NotNeeded -> "not-needed"
    is RepairPhase.Blocked -> "blocked"
    RepairPhase.LoadFailed -> "load-failed"
    RepairPhase.SignIn -> "sign-in"
    is RepairPhase.Sending -> "sending"
    is RepairPhase.Unknown -> "unknown"
    is RepairPhase.Done -> "done"
}

private fun sup(balance: Double): String = formatSupDown(balance, 2) + " SUP"

@Composable
fun careBlockText(reason: CareBlock): String = stringResource(
    when (reason) {
        CareBlock.LISTED -> Res.string.care_block_listed
        CareBlock.ON_CHAIN -> Res.string.care_block_chain
        CareBlock.LEGACY -> Res.string.care_block_legacy
        CareBlock.MISSING -> Res.string.care_block_missing
        CareBlock.OTHER -> Res.string.care_block_other
    },
)

/**
 * 수리 시트(RP01 ~ RP11) — 상세 위의 하단 시트 하나. 여는 것만으로 수리하지 않는다. 금액은 실제 잔고 · 서버 단가로 계산한
 * 견적이고, 처리 중의 "예상 잔액"은 완료된 잔고가 아니다. 닫기 · 뒤로는 서버 요청을 취소하지 않는다(처리 중이면 상세가 SD19 로 이어 보인다).
 *
 * 3판(2026-12-01 신발 탭 시안 07): 신발 둘레 고리(지금 주황 → 수리 뒤 연두) · "8분 → 31분" · 수리비 칸(무료 수리면 값에 줄을 긋고
 * "무료 수리" — 몇 시간에 한 번이라 "오늘"이라고 하지 않는다) · 주 버튼 하나.
 */
@Composable
fun ShoeRepairSheet(
    shoe: Sneaker,
    phase: RepairPhase,
    onConfirm: () -> Unit,
    onRecheck: () -> Unit,
    onReload: () -> Unit,
    onSignIn: (() -> Unit)?,
    onClose: () -> Unit,
    /** 아직 올라가지 않은 러닝이 있다 — 금액 아래 한 줄로 알린다(수리는 그대로 할 수 있다) */
    unsentRuns: Boolean = ShoeCareStore.shared.unsentRuns.collectAsState().value,
    /** 무료 수리 규칙(경제 4판 — 몇 시간에 한 번 · 다음 무료 수리 시각) */
    rules: ShoeRules = rememberShoeRules(),
) {
    RunSheet(onDismiss = onClose, modifier = Modifier.testTag("repair-sheet"), closeTag = "repair-close") {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).testTag(phase.sceneTag()),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            RepairBody(shoe, phase, onConfirm, onRecheck, onReload, onSignIn, onClose, unsentRuns, rules)
        }
    }
}

/** 다음 무료 수리 한 줄 — 무료가 남아 있지 않고 다음 시각을 알 때만 */
@Composable
private fun FreeRepairNext(rules: ShoeRules) {
    val left = freeRepairHoursLeft(rules.freeRepairNextMs, com.stepup.android.domain.epochMillis()) ?: return
    Text(stringResource(Res.string.v4s_repair_free_next, left), style = runTextStyle(14.sp, runTone().label, FontWeight.Medium),
        modifier = Modifier.testTag("repair-free-next"))
}

/**
 * 무료 수리가 아니었다면 낼 값 — 줄을 그어 보인다. 서버 규칙(shoe_rules_v4)을 받았고 5판이 아닐 때만, 서버 `economy.repair_unit_of`(0119)와
 * 같은 식([ShoeRules.repairUnit])으로 센다. 그 밖(예전 서버 · 5판 · 규칙을 아직 못 읽음)이면 null — 값을 지어내지 않고 "무료 수리"만 보인다.
 */
internal fun freeRepairListPrice(shoe: Sneaker, quote: RepairQuote, rules: ShoeRules, v5On: Boolean): BigDecimal? {
    if (!quote.free || !quote.absolute || !rules.fromServer || v5On) return null
    val server = shoe.server?.takeIf { it.upgradable && it.hasDurabilityMax } ?: return null
    val unit = rules.repairUnit(server.efficiencyBps, shoe.rarity.id, server.points.efficiency.coerceAtLeast(0), server.points.durability.coerceAtLeast(0))
    if (!unit.isFinite() || unit <= 0.0) return null
    val perPoint = BigDecimal.valueOf(unit).setScale(6, RoundingMode.HALF_UP)
    return quote.points.multiply(perPoint).setScale(4, RoundingMode.HALF_UP).takeIf { it.signum() > 0 }
}

@Composable
internal fun ColumnScope.RepairBody(
    shoe: Sneaker,
    phase: RepairPhase,
    onConfirm: () -> Unit,
    onRecheck: () -> Unit,
    onReload: () -> Unit,
    onSignIn: (() -> Unit)?,
    onClose: () -> Unit,
    unsentRuns: Boolean,
    rules: ShoeRules,
) {
    val t = runTone()
    val c = StepUpUi.colors
    // 금액을 보이는 장면의 한 줄 — 서버가 그 러닝을 받으면 닳은 만큼 금액이 바뀐다. 금액은 지금 서버 값 그대로 둔다
    val unsentNote: @Composable () -> Unit = {
        if (unsentRuns) {
            Text(stringResource(Res.string.care_repair_unsent_runs), style = runTextStyle(14.sp, t.cyan, FontWeight.SemiBold),
                modifier = Modifier.testTag("repair-unsent-runs").semantics { liveRegion = LiveRegionMode.Polite })
        }
    }
    val title = stringResource(Res.string.care_repair_title)
    val subtitle = shoe.nameAndNumber()
    // 마지막으로 확인한 남은 · 최대 내구도(1 = 10m) — 견적이 없는 장면(읽는 중 · 실패 · 가득 · 완료)에 보인다
    val lastNow = durabilityLeft(shoe)
    val lastMax = durabilityMax(shoe)
    // 최대 내구도를 아는 신발은 달릴 수 있는 분으로 보인다(경제 4판) — 분 = 내구도 ÷ (5 × 효율 포인트 배수)(서버 0119)
    val knowsMax = shoe.server?.hasDurabilityMax == true
    val minutes: ((Int) -> Double)? = { units: Int -> lifeMinutes(shoe, units, rules) }.takeIf { knowsMax }
    val v5On = StatV5Live.state.collectAsState().value?.on == true
    when (phase) {
        RepairPhase.Loading -> {
            CareSheetTitle(title, subtitle)
            RepairHero(shoe, lastNow, lastMax, if (lastNow < lastMax) lastMax else null, minutes)
            Text(stringResource(Res.string.care_repair_loading), style = runTextStyle(14.sp, t.label, FontWeight.Medium),
                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
            RepairCostCard {
                RepairRow(stringResource(Res.string.care_balance), plain("— SUP"), "repair-balance")
                RepairRow(stringResource(Res.string.care_after_repair), plain("— SUP"), "repair-after")
            }
            RunButton(stringResource(Res.string.care_repair_checking_cost), {}, busy = true, modifier = Modifier.testTag("repair-confirm"))
        }
        is RepairPhase.Confirm -> {
            CareSheetTitle(title, subtitle)
            if (phase.changed) {
                Text(stringResource(Res.string.care_repair_changed), style = runTextStyle(14.sp, t.cyan, FontWeight.SemiBold),
                    modifier = Modifier.testTag("repair-changed").semantics { liveRegion = LiveRegionMode.Polite })
            }
            RepairHero(shoe, phase.quote.durabilityNow, phase.quote.durabilityMax, phase.quote.targetNow,
                minutes.takeIf { phase.quote.absolute })
            RepairCostCard {
                RepairCostRow(phase.quote, freeRepairListPrice(shoe, phase.quote, rules, v5On))
                RepairRow(stringResource(Res.string.care_balance), numberText(sup(phase.balance), 17.sp, c.label), "repair-balance")
                RepairRow(stringResource(Res.string.care_after_repair),
                    numberText(sup(balanceAfter(phase.balance, phase.quote.cost)), 17.sp, c.label), "repair-after")
            }
            if (!phase.quote.free) FreeRepairNext(rules)
            unsentNote()
            RunButton(
                if (phase.quote.free) stringResource(Res.string.v4s_repair_free_action)
                else stringResource(Res.string.care_repair_action, formatSupExact(phase.quote.cost)),
                onConfirm,
                modifier = Modifier.testTag("repair-confirm"),
            )
            if (phase.changed) {
                RunButton(stringResource(Res.string.common_cancel), onClose, kind = RunButtonKind.Secondary,
                    modifier = Modifier.testTag("repair-cancel"))
            }
        }
        is RepairPhase.Insufficient -> {
            CareSheetTitle(title, subtitle)
            if (phase.changed) {
                Text(stringResource(Res.string.care_repair_changed), style = runTextStyle(14.sp, t.cyan, FontWeight.SemiBold),
                    modifier = Modifier.testTag("repair-changed").semantics { liveRegion = LiveRegionMode.Polite })
            }
            val partial = phase.partial
            RepairHero(shoe, phase.quote.durabilityNow, phase.quote.durabilityMax, (partial ?: phase.quote).targetNow,
                minutes.takeIf { phase.quote.absolute })
            RepairCostCard {
                RepairCostRow(phase.quote, null)
                RepairRow(stringResource(Res.string.care_balance), numberText(sup(phase.balance), 17.sp, c.label), "repair-balance")
            }
            Text(
                stringResource(Res.string.care_short, formatSupExact(repairShortfall(phase.quote, phase.balance))),
                style = runTextStyle(15.sp, t.dangerText, FontWeight.Bold), modifier = Modifier.testTag("repair-short"),
            )
            FreeRepairNext(rules)
            unsentNote()
            if (partial != null) {
                // 막다른 길 대신 — 가진 SUP 만큼만 고친다(가득은 SUP 를 모은 뒤에)
                Text(
                    stringResource(Res.string.v4s_repair_partial_body, formatMinutes(shoe, partial.points.toInt(), rules)),
                    style = runTextStyle(14.sp, t.text, FontWeight.SemiBold), modifier = Modifier.testTag("repair-partial-note"),
                )
                RunButton(
                    stringResource(Res.string.v4s_repair_partial_action, formatSupExact(partial.cost)), onConfirm,
                    modifier = Modifier.testTag("repair-confirm"),
                )
            } else {
                RunButton(
                    stringResource(Res.string.care_repair_action, formatSupExact(phase.quote.cost)), {}, enabled = false,
                    modifier = Modifier.testTag("repair-confirm"),
                )
            }
            RunButton(stringResource(Res.string.common_close), onClose, kind = RunButtonKind.Secondary,
                modifier = Modifier.testTag("repair-dismiss"))
        }
        is RepairPhase.NotNeeded -> {
            CareSheetTitle(title, subtitle)
            RepairHero(shoe, lastNow, lastMax, null, minutes)
            RunSheetText(stringResource(Res.string.care_repair_not_needed_title), body = null,
                note = stringResource(Res.string.care_repair_not_needed_body))
            unsentNote()
            RunButton(stringResource(Res.string.common_close), onClose, modifier = Modifier.testTag("repair-dismiss"))
        }
        is RepairPhase.Blocked -> {
            Spacer(Modifier.height(12.dp))
            RunSheetText(stringResource(Res.string.care_repair_blocked_title), note = careBlockText(phase.reason))
            Spacer(Modifier.height(8.dp))
            RunButton(stringResource(Res.string.common_close), onClose, modifier = Modifier.testTag("repair-dismiss"))
        }
        RepairPhase.LoadFailed -> {
            RunSheetText(stringResource(Res.string.care_repair_load_failed_title), body = subtitle,
                note = stringResource(Res.string.care_repair_load_failed_body))
            RepairHero(shoe, lastNow, lastMax, null, minutes)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                RunButton(stringResource(Res.string.common_close), onClose, kind = RunButtonKind.Secondary,
                    modifier = Modifier.weight(1f).testTag("repair-dismiss"))
                RunButton(stringResource(Res.string.sdv_reload), onReload, modifier = Modifier.weight(1f).testTag("repair-reload"))
            }
        }
        RepairPhase.SignIn -> {
            Spacer(Modifier.height(12.dp))
            RunSheetText(stringResource(Res.string.care_sign_in_title), note = stringResource(Res.string.care_sign_in_repair))
            Spacer(Modifier.height(8.dp))
            if (onSignIn != null) {
                RunButton(stringResource(Res.string.care_sign_in), onSignIn, modifier = Modifier.testTag("repair-sign-in"))
            }
            RunButton(stringResource(Res.string.common_close), onClose, kind = RunButtonKind.Secondary,
                modifier = Modifier.testTag("repair-dismiss"))
        }
        is RepairPhase.Sending -> {
            CareSheetTitle(title, subtitle)
            RepairHero(shoe, phase.quote.durabilityNow, phase.quote.durabilityMax, phase.quote.targetNow,
                minutes.takeIf { phase.quote.absolute })
            Text(stringResource(Res.string.care_repair_sending_note), style = runTextStyle(14.sp, t.label, FontWeight.Medium),
                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
            RepairCostCard {
                RepairRow(stringResource(Res.string.care_balance_before), numberText(sup(phase.balance), 17.sp, c.label), "repair-before")
                RepairRow(stringResource(Res.string.care_repair_cost), numberText(formatSupExact(phase.quote.cost) + " SUP", 17.sp, c.label), "repair-cost")
                RepairRow(stringResource(Res.string.care_balance_expected),
                    numberText(sup(balanceAfter(phase.balance, phase.quote.cost)), 17.sp, c.label), "repair-expected")
            }
            RunButton(stringResource(Res.string.care_repairing), {}, busy = true, modifier = Modifier.testTag("repair-confirm"))
            RunButton(stringResource(Res.string.care_check_later), onClose, kind = RunButtonKind.Secondary,
                modifier = Modifier.testTag("repair-later"))
        }
        is RepairPhase.Unknown -> {
            CareSheetTitle(stringResource(Res.string.care_repair_unknown_title), null)
            Text(
                stringResource(if (phase.accepted) Res.string.care_repair_unknown_accepted else Res.string.care_repair_unknown_body),
                style = runTextStyle(16.sp, t.cyan, FontWeight.SemiBold),
            )
            Text(stringResource(Res.string.care_repair_unknown_note), style = runTextStyle(14.sp, t.label, FontWeight.Medium))
            CareInfoRow(stringResource(Res.string.care_repair_state), stringResource(Res.string.care_needs_check), "repair-state")
            val observed = phase.observed
            if (observed != null) {
                Text(
                    if (observed >= 100.0) stringResource(Res.string.care_repair_observed_full)
                    else stringResource(Res.string.care_repair_observed_short, durabilityText(shoe, rules)),
                    style = runTextStyle(14.sp, t.text, FontWeight.Medium),
                    modifier = Modifier.testTag("repair-observed").semantics { liveRegion = LiveRegionMode.Polite },
                )
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                RunButton(stringResource(Res.string.care_later), onClose, kind = RunButtonKind.Secondary,
                    modifier = Modifier.weight(1f).testTag("repair-later"))
                RunButton(stringResource(Res.string.care_check_result), onRecheck, busy = phase.checking,
                    modifier = Modifier.weight(1f).testTag("repair-recheck"))
            }
        }
        is RepairPhase.Done -> {
            CareSheetTitle(stringResource(Res.string.care_repair_done_title), subtitle)
            RepairHero(shoe, lastNow, lastMax, null, minutes)
            Text(
                stringResource(
                    when {
                        phase.quote.partial -> Res.string.v4s_repair_partial_done
                        phase.quote.free -> Res.string.v4s_repair_free_done
                        else -> Res.string.care_repair_done_body
                    },
                ),
                style = runTextStyle(16.sp, t.text, FontWeight.SemiBold),
                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
            )
            RepairCostCard {
                RepairRow(stringResource(Res.string.care_repair_cost), numberText(formatSupExact(phase.quote.cost) + " SUP", 17.sp, c.label), "repair-spent")
                RepairRow(stringResource(Res.string.care_balance_left), numberText(sup(phase.balance), 17.sp, c.label), "repair-left")
            }
            RunButton(stringResource(Res.string.care_done), onClose, modifier = Modifier.testTag("repair-done"))
        }
    }
}

private fun plain(text: String) = AnnotatedString(text)

/**
 * 신발 둘레 고리 + "8분 → 31분" — 고리는 지금 남은 몫(주황, 가득이면 연두) 위로 수리 뒤 몫(연두). [to] 가 없으면(가득 · 완료 · 실패) 지금 값만.
 * 최대 내구도를 모르는 예전 신발이면 분 대신 남은 / 최대 점.
 */
@Composable
internal fun RepairHero(shoe: Sneaker, now: Int, max: Int, to: Int?, minutesOf: ((Int) -> Double)?) {
    val c = StepUpUi.colors
    val green = repairAfterGreen(c.dark)
    val shown = now.coerceIn(0, maxOf(max, 0))
    val nowF = barFraction(shown.toDouble(), max.toDouble())
    val toF = to?.let { barFraction(it.toDouble(), max.toDouble()) }
    val unit = stringResource(Res.string.v4s_unit_min_suffix)
    val fmt = { units: Int -> if (minutesOf != null) formatMinutes(minutesOf(units)) + unit else formatCount(units) }
    val nowColor = if (toF != null && toF > nowF) RepairNowOrange else green
    val value = buildAnnotatedString {
        appendNumber(fmt(shown), 34.sp, if (to != null) RepairNowOrange else c.label, unitScale = .5f)
        if (to != null) {
            withStyle(SpanStyle(color = c.secondaryLabel, fontSize = 24.sp)) { append("  →  ") }
            appendNumber(fmt(to), 34.sp, green, unitScale = .5f)
        } else {
            appendNumber(" / " + fmt(max), 22.sp, c.secondaryLabel, unitScale = .6f)
        }
    }
    val label = stringResource(Res.string.sdv_stat_durability)
    Column(
        Modifier.fillMaxWidth().semantics(mergeDescendants = true) { contentDescription = "$label ${value.text}" }.testTag("repair-durability"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.size(196.dp), contentAlignment = Alignment.Center) {
            CareRing(nowF, toF, SolidColor(nowColor), SolidColor(green.copy(alpha = .55f)), Modifier.size(196.dp), stroke = 13.dp)
            Box(Modifier.size(150.dp).clip(CircleShape).background(c.fillSecondary), contentAlignment = Alignment.Center) {
                ShoeArtThumbnail(shoe, Modifier.size(width = 128.dp, height = 96.dp), failedTint = c.tertiaryLabel, sample = ShoeArtFull)
            }
        }
        Spacer(Modifier.height(10.dp))
        Text(value, maxLines = 1, modifier = Modifier.testTag("repair-durability-value"))
    }
}

/** 금액 칸 — 옅은 회색 면에 이름 | 값 줄 */
@Composable
private fun RepairCostCard(content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(StepUpUi.colors.fillSecondary)
            .padding(horizontal = 18.dp, vertical = 8.dp),
        content = content,
    )
}

@Composable
private fun RepairRow(label: String, value: AnnotatedString, tag: String) {
    val c = StepUpUi.colors
    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).testTag(tag), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = runTextStyle(15.sp, c.secondaryLabel, FontWeight.Medium), modifier = Modifier.weight(1f))
        Spacer(Modifier.width(10.dp))
        Text(value, maxLines = 1, modifier = Modifier.testTag("$tag-value"))
    }
}

/** 수리비 줄 — 무료면 낼 값(알 때만)에 줄을 긋고 "무료 수리" */
@Composable
private fun RepairCostRow(quote: RepairQuote, listPrice: BigDecimal?) {
    val c = StepUpUi.colors
    val green = repairAfterGreen(c.dark)
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("repair-cost-line"), verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(Res.string.care_repair_cost), style = runTextStyle(15.sp, c.secondaryLabel, FontWeight.Medium), modifier = Modifier.weight(1f))
        if (quote.free) {
            if (listPrice != null) {
                Text(
                    numberText(formatSupExact(listPrice.setScale(2, RoundingMode.HALF_UP)) + " SUP", 15.sp, c.tertiaryLabel, weight = FontWeight.SemiBold),
                    style = androidx.compose.ui.text.TextStyle(textDecoration = TextDecoration.LineThrough),
                    maxLines = 1, modifier = Modifier.testTag("repair-list-price"),
                )
                Spacer(Modifier.width(10.dp))
            }
            Text(
                stringResource(Res.string.sv3c_repair_free),
                style = runTextStyle(15.sp, green, FontWeight.ExtraBold),
                modifier = Modifier.clip(CircleShape).background(green.copy(alpha = .14f)).padding(horizontal = 12.dp, vertical = 5.dp)
                    .testTag("repair-free-left"),
            )
        } else {
            Text(numberText(formatSupExact(quote.cost) + " SUP", 19.sp, c.label), maxLines = 1, modifier = Modifier.testTag("repair-cost-line-value"))
        }
    }
}
