package com.stepup.android.ui.screens.items

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.repo.EconomyOutcome
import com.stepup.android.domain.ShoeV5
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunButtonKind
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.ExperienceEvents
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/*
 * 포인트 나누기 — 5판(서버 0130 · 대격변을 켠 뒤에만). 네 줄(효율 · 착화감 · 내구도 · 행운, ± 로 나눔) · 주 버튼 하나.
 * 값은 서버가 준 지금 값에서 서버와 같은 굽이(1 − e^(−포인트 ÷ τ))로 미리 그린다 — 보내면 서버가 같은 규칙으로 다시 확인한다.
 * 되돌릴 수 없어 한 번 더 확인하고, 서버가 받았다고 답한 뒤에만 "나눴어요"라고 쓴다(지금 시트 · 0119 와 같다).
 * 3판 모양(2026-12-01 시안 06)은 4판 시트와 같은 부품(남은 포인트 카드 · [PointsRowV3]). 5판에는 하루 미리보기가 없다(0119 미리보기는 4판 셈) —
 * 그 줄과 추천 버튼은 없다.
 */

enum class V5Stat { EFFICIENCY, COMFORT, DURABILITY, LUCK }

/** 나눈 뒤의 합계(넷) */
data class V5Draft(val efficiency: Int, val comfort: Int, val durability: Int, val luck: Int) {
    val sum: Int get() = efficiency + comfort + durability + luck
    operator fun get(s: V5Stat): Int = when (s) {
        V5Stat.EFFICIENCY -> efficiency
        V5Stat.COMFORT -> comfort
        V5Stat.DURABILITY -> durability
        V5Stat.LUCK -> luck
    }
    fun with(s: V5Stat, v: Int): V5Draft = when (s) {
        V5Stat.EFFICIENCY -> copy(efficiency = v)
        V5Stat.COMFORT -> copy(comfort = v)
        V5Stat.DURABILITY -> copy(durability = v)
        V5Stat.LUCK -> copy(luck = v)
    }
}

/** 시트가 시작하는 값 — 받은 포인트 · 나눈 포인트(넷) · 다시 나누기 · 5판 값 */
data class V5Basis(val shoeId: Long, val total: Int, val saved: V5Draft, val respec: Boolean, val v5: ShoeV5) {
    fun free(d: V5Draft): Int = total - d.sum
    fun floor(s: V5Stat): Int = if (respec) 0 else saved[s]
    fun canAdd(d: V5Draft): Boolean = free(d) > 0
    fun canRemove(d: V5Draft, s: V5Stat): Boolean = d[s] > floor(s)
    fun valid(d: V5Draft): Boolean = free(d) >= 0 && V5Stat.entries.all { d[it] >= floor(it) }

    /** 화면 값 — 효율 "× 1.21" · 착화감 "+5.1%" · 내구도 "× 1.05" · 행운 "14" */
    fun valueText(s: V5Stat, d: V5Draft): String = when (s) {
        V5Stat.EFFICIENCY -> "× " + fmt(v5.efficiencyMultAt(saved.efficiency, d.efficiency), 2)
        V5Stat.COMFORT -> "+" + fmt(v5.comfortPctAt(d.comfort), 1) + "%"
        V5Stat.DURABILITY -> "× " + fmt(v5.durabilityMultAt(d.durability), 2)
        V5Stat.LUCK -> fmt(v5.luckAt(d.luck), 1)
    }

    /**
     * 막대 길이(0 ~ 1) — 굽이가 끝까지 찬 값(1 − e^−∞ = 1)이 막대 끝. 효율 · 내구도는 (1 + B × 굽이) ÷ (1 + B),
     * 착화감은 (기본 + B × 굽이 × 100) ÷ (기본 + B × 100), 행운은 0 ~ 100
     */
    fun fraction(s: V5Stat, d: V5Draft): Float {
        val b = v5.b.coerceAtLeast(0.0)
        val f = when (s) {
            V5Stat.EFFICIENCY, V5Stat.DURABILITY -> (1 + b * v5.curve(d[s])) / (1 + b)
            V5Stat.COMFORT -> (v5.comfortPctAt(d.comfort) / (v5.comfortBasePct + b * 100)).takeIf { it.isFinite() } ?: 0.0
            V5Stat.LUCK -> v5.luckAt(d.luck) / 100.0
        }
        return if (f.isFinite()) f.coerceIn(0.0, 1.0).toFloat() else 0f
    }

    companion object {
        /** 나눌 수 있는 5판 신발이면 그 값 — 서버 포인트(셋)는 지금 시트와 같은 곳에서, 행운은 5판 값에서 */
        fun of(shoe: Sneaker, v5: ShoeV5): V5Basis? {
            val server = shoe.server ?: return null
            if (!server.hasDurabilityMax || !server.upgradable || server.points.total <= 0) return null
            val p = server.points
            return V5Basis(shoe.id, p.total, V5Draft(p.efficiency, p.comfort, p.durability, v5.pointsLuck), p.respec, v5)
        }
    }
}

private fun fmt(v: Double, digits: Int): String = if (v.isFinite()) com.stepup.android.domain.formatFixed(v, digits) else "—"

internal enum class V5Phase { Editing, Confirm, Sending, Done }

internal fun V5Stat.care(): CareStat = when (this) {
    V5Stat.EFFICIENCY -> CareStat.EFFICIENCY
    V5Stat.COMFORT -> CareStat.COMFORT
    V5Stat.DURABILITY -> CareStat.DURABILITY
    V5Stat.LUCK -> CareStat.LUCK
}

@Composable
fun ShoePointsSheetV5(shoe: Sneaker, basis: V5Basis, onClose: () -> Unit) {
    val scope = rememberCoroutineScope()
    var draft by remember(basis.shoeId) { mutableStateOf(basis.saved) }
    var phase by remember(basis.shoeId) { mutableStateOf(V5Phase.Editing) }
    var error by remember(basis.shoeId) { mutableStateOf<org.jetbrains.compose.resources.StringResource?>(null) }
    var showOdds by remember(basis.shoeId) { mutableStateOf(false) }
    val sending = phase == V5Phase.Sending
    RunSheet(
        onDismiss = { if (!sending) onClose() },
        modifier = Modifier.testTag("points-sheet"),
        dismissible = !sending,
        closeTag = "points-close",
    ) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).testTag("points-v5-" + phase.name.lowercase()),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            V5PointsBody(
                shoe, basis, draft, phase, error,
                onAdd = { stat -> draft = draft.with(stat, draft[stat] + 1) },
                onRemove = { stat -> draft = draft.with(stat, draft[stat] - 1) },
                onReview = { error = null; phase = V5Phase.Confirm },
                onBack = { phase = V5Phase.Editing },
                onSend = {
                    phase = V5Phase.Sending
                    scope.launch {
                        val outcome = try {
                            AppServices.sneakerRepository.setPointsV5OnServerChecked(
                                basis.shoeId, draft.efficiency, draft.comfort, draft.durability, draft.luck,
                            ).first
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (_: Exception) {
                            EconomyOutcome.Offline
                        }
                        ExperienceEvents.emit(if (outcome == EconomyOutcome.Ok) FeedbackCue.ShoeLevelUp else FeedbackCue.Error)
                        if (outcome == EconomyOutcome.Ok) {
                            runCatching { AppServices.statV5.refresh() }
                            phase = V5Phase.Done
                        } else {
                            error = when (outcome) {
                                EconomyOutcome.Offline -> Res.string.points_error_offline
                                EconomyOutcome.SignInRequired -> Res.string.points_error_sign_in
                                else -> Res.string.points_error_rejected
                            }
                            phase = V5Phase.Editing
                        }
                    }
                },
                onClose = onClose,
                onOdds = { showOdds = true },
            )
        }
    }
    V5OddsHost(showOdds, basis.shoeId) { showOdds = false }
}

/** 시트 본문 — 시트 밖(화면 캡처 검사)에서도 그린다 */
@Composable
internal fun ColumnScope.V5PointsBody(
    shoe: Sneaker,
    basis: V5Basis,
    draft: V5Draft,
    phase: V5Phase,
    error: Int?,
    onAdd: (V5Stat) -> Unit,
    onRemove: (V5Stat) -> Unit,
    onReview: () -> Unit,
    onBack: () -> Unit,
    onSend: () -> Unit,
    onClose: () -> Unit,
    onOdds: () -> Unit,
) {
    val t = runTone()
    val c = StepUpUi.colors
    val editing = phase == V5Phase.Editing
    CareSheetTitle(
        when (phase) {
            V5Phase.Editing -> stringResource(Res.string.sv3c_points_title)
            V5Phase.Confirm, V5Phase.Sending -> stringResource(Res.string.points_confirm_title)
            V5Phase.Done -> stringResource(Res.string.points_done_title)
        },
        if (editing) null else shoe.nameAndNumber(),
    )
    val added = if (phase == V5Phase.Done) emptyList() else V5Stat.entries.flatMap { s ->
        List((draft[s] - basis.saved[s]).coerceAtLeast(0)) { s.care() }
    }
    val free = basis.free(draft)
    if (phase != V5Phase.Confirm && phase != V5Phase.Sending) {
        RemainingPointsCard(
            stringResource(Res.string.points_free), free, of = if (phase == V5Phase.Done) 0 else added.size + free,
            added = added, modifier = Modifier.testTag("points-free"),
        )
    }
    // 표 밖 포인트(③ 보너스 · ④ · ⑤) · 피니시 한계 돌파 — 서버 값
    if (editing && (basis.v5.pointsBonus > 0 || basis.v5.limitNeed != null)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            if (basis.v5.pointsBonus > 0) {
                Text(stringResource(Res.string.v5_bonus_line, basis.v5.pointsBonus), style = runTextStyle(14.sp, c.accentText, FontWeight.SemiBold),
                    modifier = Modifier.testTag("points-bonus"))
            }
            if (basis.v5.limitNeed != null) {
                Text(stringResource(Res.string.v5_limit_line, basis.v5.limitCount, basis.v5.limitCap), style = runTextStyle(14.sp, t.label, FontWeight.Medium),
                    modifier = Modifier.testTag("points-limit"))
            }
        }
    }
    Column(Modifier.fillMaxWidth()) {
        V5Stat.entries.forEachIndexed { i, stat ->
            if (i > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(c.separator))
            val label = stringResource(
                when (stat) {
                    V5Stat.EFFICIENCY -> Res.string.my_shoes_stat_efficiency
                    V5Stat.COMFORT -> Res.string.sdv_stat_comfort
                    V5Stat.DURABILITY -> Res.string.sdv_stat_durability
                    V5Stat.LUCK -> Res.string.v5_stat_luck
                },
            )
            val showSaved = phase != V5Phase.Done
            val now = basis.valueText(stat, if (showSaved) basis.saved else draft)
            val next = basis.valueText(stat, draft)
            val tag = "points-row-" + stat.name.lowercase()
            PointsRowV3(
                stat = stat.care(), label = label, now = now, next = next, changed = showSaved && now != next,
                nowFraction = basis.fraction(stat, if (showSaved) basis.saved else draft), afterFraction = basis.fraction(stat, draft),
                count = draft[stat], editable = editing,
                canAdd = basis.canAdd(draft), canRemove = basis.canRemove(draft, stat),
                onAdd = { onAdd(stat) }, onRemove = { onRemove(stat) },
                rowTag = tag, valueTag = "$tag-value", addTag = "$tag-add", removeTag = "$tag-remove", countTag = "$tag-count",
            )
        }
    }
    Text(
        stringResource(if (editing) Res.string.v5_points_curve else Res.string.points_confirm_body),
        style = runTextStyle(13.sp, t.label, FontWeight.Medium), modifier = Modifier.testTag("points-note"),
    )
    if (editing) {
        Text(
            stringResource(Res.string.v5_odds_open), style = runTextStyle(14.sp, c.accentText, FontWeight.Bold),
            modifier = Modifier.clip(RoundedCornerShape(10.dp))
                .feedbackClickable(role = Role.Button, onClick = onOdds)
                .padding(vertical = 6.dp).testTag("points-odds"),
        )
    }
    error?.let {
        Text(stringResource(it), style = runTextStyle(14.sp, t.dangerText, FontWeight.SemiBold),
            modifier = Modifier.testTag("points-error").semantics { liveRegion = LiveRegionMode.Polite })
    }
    when (phase) {
        V5Phase.Editing -> PrimaryButton(
            stringResource(Res.string.sv3c_points_save), onReview, Modifier.fillMaxWidth().testTag("points-save"), arrow = false,
            state = if (draft != basis.saved && basis.valid(draft)) ButtonState.Idle else ButtonState.Disabled,
        )
        V5Phase.Confirm -> Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            RunButton(stringResource(Res.string.common_cancel), onBack, kind = RunButtonKind.Secondary,
                modifier = Modifier.weight(1f).testTag("points-back"))
            RunButton(stringResource(Res.string.points_send), onSend, modifier = Modifier.weight(1f).testTag("points-send"))
        }
        V5Phase.Sending -> RunButton(stringResource(Res.string.points_sending), {}, busy = true, modifier = Modifier.testTag("points-send"))
        V5Phase.Done -> RunButton(stringResource(Res.string.care_done), onClose, modifier = Modifier.testTag("points-done"))
    }
}

@Composable
private fun V5OddsHost(show: Boolean, shoeId: Long, onClose: () -> Unit) {
    if (show) LuckOddsSheet(shoeId, onClose)
}
