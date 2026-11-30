package com.stepup.android.ui.screens.items

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import com.stepup.android.ui.experience.feedbackClickable
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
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
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunButtonKind
import com.stepup.android.ui.components.RunDivider
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.ExperienceEvents
import com.stepup.android.ui.experience.FeedbackCue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import androidx.compose.ui.text.intl.Locale

/*
 * 포인트 나누기 — 5판(서버 0130 · 대격변을 켠 뒤에만). 네 줄(효율 · 착화감 · 내구도 · 행운, ± 로 나눔) · 주 버튼 하나.
 * 값은 서버가 준 지금 값에서 서버와 같은 굽이(1 − e^(−포인트 ÷ τ))로 미리 그린다 — 보내면 서버가 같은 규칙으로 다시 확인한다.
 * 되돌릴 수 없어 한 번 더 확인하고, 서버가 받았다고 답한 뒤에만 "나눴어요"라고 쓴다(지금 시트 · 0119 와 같다).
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

private fun fmt(v: Double, digits: Int): String = if (v.isFinite()) "%.${digits}f".format(v) else "—"

private enum class V5Phase { Editing, Confirm, Sending, Done }

@Composable
fun ShoePointsSheetV5(shoe: Sneaker, basis: V5Basis, onClose: () -> Unit) {
    val t = runTone()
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
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            CareSheetTitle(
                stringResource(
                    when (phase) {
                        V5Phase.Editing -> Res.string.points_title
                        V5Phase.Confirm, V5Phase.Sending -> Res.string.points_confirm_title
                        V5Phase.Done -> Res.string.points_done_title
                    },
                ),
                shoe.nameAndNumber(),
            )
            Row(Modifier.fillMaxWidth().testTag("points-free"), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(Res.string.points_free), style = runTextStyle(16.sp, t.label, FontWeight.SemiBold))
                Spacer(Modifier.width(10.dp))
                Text("${basis.free(draft)}", style = runTextStyle(22.sp, t.cyan, FontWeight.ExtraBold), modifier = Modifier.testTag("points-free-value"))
            }
            // 표 밖 포인트(③ 보너스 · ④ · ⑤) · 피니시 한계 돌파 — 서버 값
            if (basis.v5.pointsBonus > 0) {
                Text(stringResource(Res.string.v5_bonus_line, basis.v5.pointsBonus), style = runTextStyle(14.sp, t.cyan, FontWeight.SemiBold),
                    modifier = Modifier.testTag("points-bonus"))
            }
            if (basis.v5.limitNeed != null) {
                Text(stringResource(Res.string.v5_limit_line, basis.v5.limitCount, basis.v5.limitCap), style = runTextStyle(14.sp, t.label, FontWeight.Medium),
                    modifier = Modifier.testTag("points-limit"))
            }
            V5Stat.entries.forEach { stat ->
                V5Row(basis, draft, stat, editable = phase == V5Phase.Editing,
                    onAdd = { draft = draft.with(stat, draft[stat] + 1) },
                    onRemove = { draft = draft.with(stat, draft[stat] - 1) })
            }
            Text(
                stringResource(if (phase == V5Phase.Editing) Res.string.v5_points_curve else Res.string.points_confirm_body),
                style = runTextStyle(14.sp, t.label, FontWeight.Medium), modifier = Modifier.testTag("points-note"),
            )
            if (phase == V5Phase.Editing) {
                Text(
                    stringResource(Res.string.v5_odds_open), style = runTextStyle(14.sp, t.cyan, FontWeight.Bold),
                    modifier = Modifier.clip(androidx.compose.foundation.shape.RoundedCornerShape(10.dp))
                        .feedbackClickable(role = androidx.compose.ui.semantics.Role.Button, onClick = { showOdds = true })
                        .padding(vertical = 6.dp).testTag("points-odds"),
                )
            }
            error?.let {
                Text(stringResource(it), style = runTextStyle(14.sp, t.dangerText, FontWeight.SemiBold),
                    modifier = Modifier.testTag("points-error").semantics { liveRegion = LiveRegionMode.Polite })
            }
            RunDivider()
            when (phase) {
                V5Phase.Editing -> RunButton(
                    stringResource(Res.string.points_action), { error = null; phase = V5Phase.Confirm },
                    enabled = draft != basis.saved && basis.valid(draft), modifier = Modifier.testTag("points-save"),
                )
                V5Phase.Confirm -> Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    RunButton(stringResource(Res.string.common_cancel), { phase = V5Phase.Editing }, kind = RunButtonKind.Secondary,
                        modifier = Modifier.weight(1f).testTag("points-back"))
                    RunButton(stringResource(Res.string.points_send), {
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
                            ExperienceEvents.emit(if (outcome == EconomyOutcome.Ok) FeedbackCue.Success else FeedbackCue.Error)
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
                    }, modifier = Modifier.weight(1f).testTag("points-send"))
                }
                V5Phase.Sending -> RunButton(stringResource(Res.string.points_sending), {}, busy = true, modifier = Modifier.testTag("points-send"))
                V5Phase.Done -> RunButton(stringResource(Res.string.care_done), onClose, modifier = Modifier.testTag("points-done"))
            }
        }
    }
    V5OddsHost(showOdds, basis.shoeId) { showOdds = false }
}

@Composable
private fun V5OddsHost(show: Boolean, shoeId: Long, onClose: () -> Unit) {
    if (show) LuckOddsSheet(shoeId, onClose)
}

@Composable
private fun V5Row(basis: V5Basis, draft: V5Draft, stat: V5Stat, editable: Boolean, onAdd: () -> Unit, onRemove: () -> Unit) {
    val t = runTone()
    val label = stringResource(
        when (stat) {
            V5Stat.EFFICIENCY -> Res.string.my_shoes_stat_efficiency
            V5Stat.COMFORT -> Res.string.sdv_stat_comfort
            V5Stat.DURABILITY -> Res.string.sdv_stat_durability
            V5Stat.LUCK -> Res.string.v5_stat_luck
        },
    )
    val hint = stringResource(
        when (stat) {
            V5Stat.EFFICIENCY -> Res.string.v5_hint_efficiency
            V5Stat.COMFORT -> Res.string.v5_hint_comfort
            V5Stat.DURABILITY -> Res.string.v5_hint_durability
            V5Stat.LUCK -> Res.string.v5_hint_luck
        },
    )
    val now = basis.valueText(stat, basis.saved)
    val next = basis.valueText(stat, draft)
    val tag = "points-row-" + stat.name.lowercase()
    Row(Modifier.fillMaxWidth().testTag(tag), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text("$label  ${draft[stat]}", style = runTextStyle(16.sp, t.text, FontWeight.Bold))
            Text(if (now == next) now else "$now → $next", style = runTextStyle(14.sp, if (now == next) t.label else t.cyan, FontWeight.SemiBold)
                .copy(fontFeatureSettings = "tnum"), modifier = Modifier.testTag("$tag-value"))
            Text(hint, style = runTextStyle(12.sp, t.label, FontWeight.Medium))
        }
        if (editable) {
            StepButton(Icons.Filled.Remove, stringResource(Res.string.points_remove_cd, label), basis.canRemove(draft, stat), onRemove, "$tag-remove")
            StepButton(Icons.Filled.Add, stringResource(Res.string.points_add_cd, label), basis.canAdd(draft), onAdd, "$tag-add")
        }
    }
}
