package com.stepup.android.ui.screens.items

import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.repo.EconomyOutcome
import com.stepup.android.domain.PointsPreview
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunButtonKind
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunTextAction
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.ExperienceEvents
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.customize.barFraction
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.first

/*
 * 스탯 포인트 나누기 시트(서버 0059) — 상세 위의 하단 시트 하나. 계산은 ShoePointsModel 의 순수 함수 — 서버가 같은 규칙으로 다시 확인한다.
 * 되돌릴 수 없어 한 번 더 확인하고, 서버가 받았다고 답한 뒤에만 "나눴어요"라고 쓴다.
 *
 * 3판(2026-12-01 신발 탭 시안 06): 남은 포인트 카드(이번에 나눈 몫은 능력치 색 점) · 줄마다 아이콘 칸 · 지금 → 나눈 뒤 · 더해질 몫 빗금 막대 ·
 * − n + · "이렇게 나누면 하루 약 +N SUP"(서버 미리보기 0119 가 값을 줄 때만 — 어림값이라 "약") · 추천대로(보조) + 저장(주 버튼 하나).
 */

/** 시트의 손잡이 — 열기 · ± · 추천대로 채우기 · 나누기(확인으로) · 확인 취소 · 보내기 · 닫기 */
data class PointsActions(
    val onOpen: () -> Unit = {},
    val onAdd: (PointStat) -> Unit = {},
    val onRemove: (PointStat) -> Unit = {},
    val onReview: () -> Unit = {},
    val onBack: () -> Unit = {},
    val onSend: () -> Unit = {},
    val onClose: () -> Unit = {},
    /** "추천대로" — 초안을 서버 추천(이미 나눈 값 + 더할 양)으로 채운다. 보내지 않는다 */
    val onRecommend: () -> Unit = {},
    /** "처음부터 추천대로" — 다시 나눌 수 있는 신발의 초안을 서버 추천(절대값)으로 바꾼다. 보내지 않는다 */
    val onRecommendAll: () -> Unit = {},
)

/** 시트 고유 이름 — 테스트 · 캡처가 지금 어느 장면인지 본다 */
fun PointsPhase.sceneTag(): String = "points-" + when (this) {
    is PointsPhase.Editing -> when (error) {
        null -> "editing"
        PointsError.OFFLINE -> "offline"
        PointsError.REJECTED -> "rejected"
        PointsError.REJECTED_NOT_RELOADED -> "rejected-stale"
        PointsError.SIGN_IN -> "sign-in"
    }
    is PointsPhase.Confirm -> "confirm"
    is PointsPhase.Sending -> "sending"
    is PointsPhase.Done -> "done"
}

/**
 * 서버에 보낸다(앱 저장소 — 같은 초안은 같은 요청 번호). 답을 받은 뒤 최신 신발로 다음 장면을 정한다.
 * 연결이 끊기면 결과를 단정하지 않는다(같은 초안으로 다시 보낼 수 있게 남긴다).
 */
suspend fun sendPoints(sending: PointsPhase.Sending): PointsPhase {
    val draft = sending.draft
    val (outcome, reloaded) = try {
        AppServices.sneakerRepository.setPointsOnServerChecked(sending.basis.shoeId, draft.efficiency, draft.comfort, draft.durability)
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        EconomyOutcome.Offline to false
    }
    val latest = try {
        AppServices.sneakerRepository.inventory.first().firstOrNull { it.id == sending.basis.shoeId }
            ?.let { pointsBasisOf(it, sending.basis.rules) }
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        null
    }
    ExperienceEvents.emit(if (outcome == EconomyOutcome.Ok) FeedbackCue.ShoeLevelUp else FeedbackCue.Error)
    return pointsAfterSend(sending, outcome, latest, reloaded)
}

@Composable
fun ShoePointsSheet(
    shoe: Sneaker,
    phase: PointsPhase,
    actions: PointsActions,
    onSignIn: (() -> Unit)?,
    /** 처음 포인트가 생긴 사람([firstPointsOf]) — 3판은 되돌릴 수 없다는 줄을 늘 보이므로 따로 쓰지 않는다 */
    @Suppress("UNUSED_PARAMETER") firstPoints: Boolean = false,
    /** 서버가 내 지난 14일 러닝으로 셈한 미리보기(0119) — 없으면 그 칸을 보이지 않는다 */
    preview: PointsPreview? = null,
) {
    val sending = phase is PointsPhase.Sending
    RunSheet(
        onDismiss = { if (!sending) actions.onClose() },
        modifier = Modifier.testTag("points-sheet"),
        dismissible = !sending,
        closeTag = "points-close",
    ) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).testTag(phase.sceneTag()),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            PointsBody(shoe, phase, actions, onSignIn, preview)
        }
    }
}

/** 시트 본문 — 시트 밖(화면 캡처 검사)에서도 그린다 */
@Composable
internal fun ColumnScope.PointsBody(
    shoe: Sneaker,
    phase: PointsPhase,
    actions: PointsActions,
    onSignIn: (() -> Unit)?,
    preview: PointsPreview?,
) {
    val t = runTone()
    val basis = phase.basis
    val draft = phase.draft
    // 효율 포인트가 닳는 속도를 올리는 규칙이면 가득에서 달리는 분을 확인 장면에 따로 보인다(효율로 줄고 내구도로 는다)
    val lifeMoves = basis.rules.stats.effWearExp > 0.0
    val ends = remember(basis, shoe.id) { PointsBarEnds.of(shoe, basis) }
    when (phase) {
        is PointsPhase.Editing -> {
            // 미리보기는 서버가 본 값이 이 시트의 값과 같을 때만 쓴다(낡은 사본이면 숨긴다)
            val live = preview?.takeIf { basis.accepts(it) }
            CareSheetTitle(stringResource(Res.string.sv3c_points_title), null)
            PointsFreeCard(basis, draft)
            PointsRows(basis, draft, ends, editable = true, actions = actions)
            pointsDayGain(basis, draft, live)?.let { PointsDayGainLine(it) }
            Text(pointsNote(basis), style = runTextStyle(13.sp, t.label, FontWeight.Medium), modifier = Modifier.testTag("points-note"))
            val error = phase.error
            if (error != null) {
                Text(
                    stringResource(
                        when (error) {
                            PointsError.OFFLINE -> Res.string.points_error_offline
                            PointsError.REJECTED -> Res.string.points_error_rejected
                            PointsError.REJECTED_NOT_RELOADED -> Res.string.fix_points_error_not_reloaded
                            PointsError.SIGN_IN -> Res.string.points_error_sign_in
                        },
                    ),
                    style = runTextStyle(14.sp, if (error == PointsError.OFFLINE) t.cyan else t.dangerText, FontWeight.SemiBold),
                    modifier = Modifier.testTag("points-error").semantics { liveRegion = LiveRegionMode.Polite },
                )
            }
            when {
                error == PointsError.SIGN_IN && onSignIn != null ->
                    RunButton(stringResource(Res.string.care_sign_in), onSignIn, modifier = Modifier.testTag("points-sign-in"))
                error == PointsError.OFFLINE && phase.send() != null ->
                    RunButton(stringResource(Res.string.points_retry), actions.onSend, modifier = Modifier.testTag("points-retry"))
                else -> PointsButtons(basis, draft, live, actions)
            }
        }
        is PointsPhase.Confirm, is PointsPhase.Sending -> {
            CareSheetTitle(stringResource(Res.string.points_confirm_title), shoe.nameAndNumber())
            PointsRows(basis, draft, ends, editable = false, actions = actions)
            if (lifeMoves) LifeLine(basis, draft, showChange = true)
            Text(
                when {
                    basis.lowers(draft) -> stringResource(Res.string.points_confirm_respec)
                    // 서버 0119 — 되돌릴 수 없지만 5레벨마다 한 번 다시 나눌 수 있다고 함께 말한다
                    respecEveryOf(basis.rules) > 0 -> finalNote(basis.rules)
                    else -> stringResource(Res.string.points_confirm_body)
                },
                style = runTextStyle(15.sp, t.text, FontWeight.SemiBold), modifier = Modifier.testTag("points-confirm-note"),
            )
            if (phase is PointsPhase.Sending) {
                RunButton(stringResource(Res.string.points_sending), {}, busy = true, modifier = Modifier.testTag("points-send"))
            } else {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    RunButton(stringResource(Res.string.common_cancel), actions.onBack, kind = RunButtonKind.Secondary,
                        modifier = Modifier.weight(1f).testTag("points-back"))
                    RunButton(stringResource(Res.string.points_send), actions.onSend, modifier = Modifier.weight(1f).testTag("points-send"))
                }
            }
        }
        is PointsPhase.Done -> {
            CareSheetTitle(stringResource(Res.string.points_done_title), shoe.nameAndNumber())
            PointsFreeCard(basis, draft, done = true)
            PointsRows(basis, draft, ends, editable = false, actions = actions, showChange = false)
            if (lifeMoves) LifeLine(basis, draft, showChange = false)
            RunButton(stringResource(Res.string.care_done), actions.onClose, modifier = Modifier.testTag("points-done"))
        }
    }
}

/** 막대 끝 — 효율 · 착화감은 그 등급에서 가장 잘 뽑힌 새 신발과 한 곳에 다 넣은 값 가운데 큰 것, 내구도(분)는 한 곳에 다 넣은 값 */
internal data class PointsBarEnds(val efficiency: Double, val comfort: Double, val durability: Double) {
    companion object {
        fun of(shoe: Sneaker, basis: PointsBasis): PointsBarEnds {
            val all = basis.total.coerceAtLeast(0)
            return PointsBarEnds(
                efficiency = maxOf(efficiencyBarEnd(shoe, basis.rules), basis.efficiencyIndex(PointsDraft(efficiency = all))),
                comfort = maxOf(comfortBarEnd(shoe, basis.rules), basis.comfortIndex(PointsDraft(comfort = all))),
                durability = basis.lifeMinutes(PointsDraft(durability = all)),
            )
        }
    }
}

/** 남은 포인트 카드 — 이번에 나눈 몫(서버 값보다 늘린 만큼)은 능력치 색 점, 남은 몫은 빈 고리 */
@Composable
private fun PointsFreeCard(basis: PointsBasis, draft: PointsDraft, done: Boolean = false) {
    val added = if (done) emptyList() else PointStat.entries.flatMap { stat ->
        List((draft[stat] - basis.saved[stat]).coerceAtLeast(0)) { stat.care() }
    }
    val free = basis.free(draft)
    RemainingPointsCard(
        stringResource(Res.string.points_free), free, of = if (done) 0 else added.size + free,
        added = added, modifier = Modifier.testTag("points-free"),
    )
}

internal fun PointStat.care(): CareStat = when (this) {
    PointStat.EFFICIENCY -> CareStat.EFFICIENCY
    PointStat.COMFORT -> CareStat.COMFORT
    PointStat.DURABILITY -> CareStat.DURABILITY
}

@Composable
private fun PointsRows(
    basis: PointsBasis,
    draft: PointsDraft,
    ends: PointsBarEnds,
    editable: Boolean,
    actions: PointsActions,
    showChange: Boolean = true,
) {
    val unit = stringResource(Res.string.v4s_unit_min_suffix)
    Column(Modifier.fillMaxWidth()) {
        PointStat.entries.forEachIndexed { i, stat ->
            if (i > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(StepUpUi.colors.separator))
            val label = stringResource(
                when (stat) {
                    PointStat.EFFICIENCY -> Res.string.my_shoes_stat_efficiency
                    PointStat.COMFORT -> Res.string.sdv_stat_comfort
                    PointStat.DURABILITY -> Res.string.sdv_stat_durability
                },
            )
            // 효율 · 착화감은 지수(100 = 기준), 내구도는 가득 찼을 때 달리는 분(서버 0119 — 효율 포인트만큼 빨리 닳아 그만큼 짧아진다)
            val (nowValue, nextValue, end) = when (stat) {
                PointStat.EFFICIENCY -> Triple(basis.efficiencyIndex(basis.saved), basis.efficiencyIndex(draft), ends.efficiency)
                PointStat.COMFORT -> Triple(basis.comfortIndex(basis.saved), basis.comfortIndex(draft), ends.comfort)
                PointStat.DURABILITY -> Triple(basis.lifeMinutes(basis.saved), basis.lifeMinutes(draft), ends.durability)
            }
            val fmt = { v: Double -> if (stat == PointStat.DURABILITY) formatMinutes(v) + unit else formatIndex(v) }
            val now = fmt(nowValue)
            val next = fmt(nextValue)
            val key = stat.name.lowercase()
            PointsRowV3(
                stat = stat.care(), label = label,
                now = if (showChange) now else next, next = next,
                // 내구도(분)는 효율 포인트로도 바뀐다 — 보이는 값이 달라지면 화살표로
                changed = showChange && (draft[stat] != basis.saved[stat] || now != next),
                nowFraction = barFraction(if (showChange) nowValue else nextValue, end),
                afterFraction = barFraction(nextValue, end),
                count = draft[stat], editable = editable,
                canAdd = basis.canAdd(draft, stat), canRemove = basis.canRemove(draft, stat),
                onAdd = { actions.onAdd(stat) }, onRemove = { actions.onRemove(stat) },
                rowTag = "points-row-$key", valueTag = "points-value-$key", addTag = "points-add-$key",
                removeTag = "points-remove-$key", countTag = "points-count-$key",
            )
        }
    }
}

/** 한 줄 — 아이콘 칸 · 이름 · 지금(→ 나눈 뒤) · 빗금 막대 · − n +. [editable] 이 아니면 ± 없이 나눈 수만 */
@Composable
internal fun PointsRowV3(
    stat: CareStat,
    label: String,
    now: String,
    next: String,
    changed: Boolean,
    nowFraction: Float,
    afterFraction: Float,
    count: Int,
    editable: Boolean,
    canAdd: Boolean,
    canRemove: Boolean,
    onAdd: () -> Unit,
    onRemove: () -> Unit,
    rowTag: String,
    valueTag: String,
    addTag: String,
    removeTag: String,
    countTag: String,
) {
    val c = StepUpUi.colors
    val color = careStatColor(stat, c.dark)
    val value = buildAnnotatedString {
        appendNumber(now, 16.sp, c.secondaryLabel, weight = FontWeight.SemiBold)
        if (changed) {
            withStyle(SpanStyle(color = color, fontSize = 15.sp, fontWeight = FontWeight.Bold)) { append("  →  ") }
            appendNumber(next, 17.sp, color)
        }
    }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 78.dp).padding(vertical = 10.dp).testTag(rowTag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StatTile(stat)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(9.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(label, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label, maxLines = 1)
                Spacer(Modifier.width(8.dp))
                Text(value, maxLines = 1, modifier = Modifier.testTag(valueTag))
            }
            HatchedBar(nowFraction, afterFraction, color, Modifier.fillMaxWidth().height(10.dp))
        }
        Spacer(Modifier.width(8.dp))
        PointStepper(
            count = count, color = color, canRemove = canRemove, canAdd = canAdd, onRemove = onRemove, onAdd = onAdd,
            removeCd = stringResource(Res.string.points_remove_cd, label), addCd = stringResource(Res.string.points_add_cd, label),
            countCd = stringResource(Res.string.points_count_cd, label, count),
            removeTag = removeTag, addTag = addTag, countTag = countTag, editable = editable,
        )
    }
}

/**
 * "이렇게 나누면 하루 약 +N SUP" — 서버 미리보기의 능력치마다 포인트 1 의 값(내 지난 14일 러닝)에 이번에 더한 포인트를 곱한 합.
 * 빼는 포인트가 있거나(다시 나누기 — 미리보기는 더하는 값만 안다) · 더한 능력치의 값이 없거나 · 0 이면 null(줄을 숨긴다)
 */
internal fun pointsDayGain(basis: PointsBasis, draft: PointsDraft, preview: PointsPreview?): String? {
    if (preview == null || basis.lowers(draft)) return null
    var sum = 0.0
    for (stat in PointStat.entries) {
        val added = draft[stat] - basis.saved[stat]
        if (added <= 0) continue
        // 착화감이 상한에 닿았으면 더해도 늘지 않는다
        if (stat == PointStat.COMFORT && preview.comfortCapped) continue
        val per = when (stat) {
            PointStat.EFFICIENCY -> preview.perPoint.efficiency
            PointStat.COMFORT -> preview.perPoint.comfort
            PointStat.DURABILITY -> preview.perPoint.durability
        } ?: return null
        if (!per.isFinite()) return null
        sum += per * added
    }
    return if (sum >= 0.005) formatApproxSup(sum) else null
}

/** 회색 칸 한 줄 — 왼쪽 "이렇게 나누면 하루 약", 오른쪽 "+1.2 SUP" */
@Composable
internal fun PointsDayGainLine(sup: String) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(c.fillSecondary)
            .padding(horizontal = 18.dp, vertical = 16.dp).semantics(mergeDescendants = true) {}.testTag("points-day-gain"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(stringResource(Res.string.sv3c_points_day), color = c.secondaryLabel, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
            modifier = Modifier.weight(1f))
        Text(numberText("+$sup SUP", 24.sp, c.accentText))
    }
}

/** 추천대로(보조 — 서버 추천이 있을 때만) + 저장(주 버튼, 한 번 더 확인으로). 둘 다 있으면 "처음부터 추천대로" 글자 버튼을 위에 */
@Composable
private fun ColumnScope.PointsButtons(basis: PointsBasis, draft: PointsDraft, preview: PointsPreview?, actions: PointsActions) {
    val add = basis.recommended(preview)
    // 처음부터 나눈 추천이 남은 포인트만 나눈 추천과 같으면 버튼 하나면 된다
    val all = basis.recommendedAll(preview)?.takeIf { it != add }
    if (add != null && all != null) {
        RunTextAction(stringResource(Res.string.ers_points_recommend_all), actions.onRecommendAll, enabled = all != draft,
            modifier = Modifier.align(Alignment.End).testTag("points-recommend-all"))
    }
    val canSave = basis.changed(draft) && basis.valid(draft)
    Row(Modifier.fillMaxWidth().padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        val recommend = add ?: all
        if (recommend != null) {
            OutlineAction(
                stringResource(Res.string.sv3c_points_recommend),
                if (add != null) actions.onRecommend else actions.onRecommendAll,
                enabled = recommend != draft,
                modifier = Modifier.weight(.42f).testTag(if (add != null) "points-recommend" else "points-recommend-all"),
            )
        }
        PrimaryButton(
            stringResource(Res.string.sv3c_points_save), actions.onReview, Modifier.weight(.58f).testTag("points-save"), arrow = false,
            state = if (canSave) ButtonState.Idle else ButtonState.Disabled,
        )
    }
}

/** 테두리만 있는 보조 버튼(파란 선 · 파란 글) — 시안 06 "추천대로" */
@Composable
fun StepButton(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    description: String,
    enabled: Boolean,
    onClick: () -> Unit,
    tag: String,
) {
internal fun OutlineAction(text: String, onClick: () -> Unit, enabled: Boolean = true, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val color = if (enabled) c.accentText else c.onDisabled
    Box(
        modifier.heightIn(min = StepUpUi.ButtonHeight).clip(CircleShape).background(c.card)
            .border(2.dp, color, CircleShape)
            .feedbackClickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = StepUpUi.type.button, color = color, maxLines = 1)
    }
}

/**
 * "가득에서 31분 → 29분" — 이 배분으로 신발이 가득에서 달리는 분(서버 0119: 최대 내구도 ÷ (5 × 효율 포인트 배수)). 효율에 넣으면 줄고
 * 내구도에 넣으면 는다. [showChange] 가 아니면(완료) 나눈 뒤 값만
 */
@Composable
private fun LifeLine(basis: PointsBasis, draft: PointsDraft, showChange: Boolean) {
    val t = runTone()
    val now = formatMinutes(basis.lifeMinutes(basis.saved))
    val next = formatMinutes(basis.lifeMinutes(draft))
    val moved = showChange && now != next
    Text(
        if (moved) stringResource(Res.string.ers_points_life_change, now, next) else stringResource(Res.string.ers_points_life, next),
        style = runTextStyle(14.sp, if (moved) t.text else t.label, if (moved) FontWeight.SemiBold else FontWeight.Medium)
            .copy(fontFeatureSettings = "tnum"),
        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }.testTag("points-life"),
    )
}

/** 되돌릴 수 없다는 한 줄 — 서버 0119 부터는 5레벨마다 한 번 다시 나눌 수 있다고 함께 말한다(예전 서버 · 규칙을 못 읽었으면 예전 글) */
@Composable
private fun finalNote(rules: com.stepup.android.domain.ShoeRules): String {
    val every = respecEveryOf(rules)
    return if (every > 0) stringResource(Res.string.ers_points_note_final, every) else stringResource(Res.string.points_note_final)
}

/** 나누는 장면의 안내 — 다시 나누기가 남았으면 "다시 나누기 1번 · 5레벨마다 한 번", 아니면 되돌릴 수 없다는 한 줄 */
@Composable
private fun pointsNote(basis: PointsBasis): String {
    val every = respecEveryOf(basis.rules)
    return when {
        !basis.respec -> finalNote(basis.rules)
        every > 0 -> stringResource(Res.string.ers_points_note_respec, every)
        else -> stringResource(Res.string.points_note_respec)
    }
}
