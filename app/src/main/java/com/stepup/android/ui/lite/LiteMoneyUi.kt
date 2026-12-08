package com.stepup.android.ui.lite

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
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
import com.stepup.android.R
import com.stepup.android.data.repo.LiteRewardOutcome
import com.stepup.android.data.repo.LiteRewards
import com.stepup.android.domain.lite.LiteAdKind
import com.stepup.android.domain.lite.LiteEconomyV2
import com.stepup.android.domain.lite.LiteMoneyFormat
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/*
 * LITE 경제 2판(서버 0144) 화면 부품 — 오늘 체력 카드 · 광고(플러스면 광고 없이)로 더 받기 버튼 · 결과 한 줄.
 * 숫자는 모두 서버 값이고, 받았다는 글은 서버가 답한 뒤에만 띄운다.
 */

/**
 * 광고로 받기 — 버튼이 누르면 [claim]. 하나가 도는 동안([working]) 버튼을 막고, 끝나면 라이트 셸의 한 줄로 결과를 알린다.
 * [onDone] 은 서버가 주었을 때(다시 읽기 등).
 */
@Stable
class LiteClaimState internal constructor(
    private val scope: CoroutineScope,
    private val context: Context,
    private val notice: (String, Boolean) -> Unit,
    private val runId: String?,
    private val onDone: () -> Unit,
) {
    var working by mutableStateOf<LiteAdKind?>(null)
        private set

    fun claim(kind: LiteAdKind, run: String? = null) {
        if (working != null) return
        val activity = context.liteActivity() ?: return notice(context.getString(R.string.lmo_failed), false)
        working = kind
        scope.launch {
            val outcome = try {
                LiteRewards.forActivity(activity, runId ?: run).claim(kind, run)
            } finally {
                working = null
            }
            val (text, ok) = LiteRewardText.of(context, outcome)
            notice(text, ok)
            if (outcome is LiteRewardOutcome.Done) onDone()
        }
    }
}

@Composable
fun rememberLiteClaim(runId: String? = null, onDone: () -> Unit = {}): LiteClaimState {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val notice = LocalLiteNotice.current
    val done by rememberUpdatedState(onDone)
    return remember(scope, context, notice, runId) { LiteClaimState(scope, context, notice, runId) { done() } }
}

/** 받기 결과 → 한 줄(4개 언어) · 좋은 소식인가 */
object LiteRewardText {
    fun of(context: Context, outcome: LiteRewardOutcome): Pair<String, Boolean> = when (outcome) {
        is LiteRewardOutcome.Done -> {
            val r = outcome.result
            when {
                r.kind == LiteAdKind.DOUBLE -> context.getString(R.string.lmo_done_double, r.pointsAdded) to true
                r.pointsAdded > 0 -> context.getString(R.string.lmo_done_recover_points, r.pointsAdded) to true
                else -> context.getString(R.string.lmo_done_recover, minutes(r.staminaLeftSec)) to true
            }
        }
        LiteRewardOutcome.NoFill -> context.getString(R.string.lmo_no_fill) to false
        LiteRewardOutcome.ClosedEarly -> context.getString(R.string.lmo_closed_early) to false
        LiteRewardOutcome.Limit -> context.getString(R.string.lmo_limit) to false
        LiteRewardOutcome.Cap -> context.getString(R.string.lmo_cap) to false
        LiteRewardOutcome.NotNow -> context.getString(R.string.lmo_not_now) to false
        LiteRewardOutcome.Pending -> context.getString(R.string.lmo_pending) to false
        LiteRewardOutcome.Failed -> context.getString(R.string.lmo_failed) to false
        LiteRewardOutcome.Unavailable -> context.getString(R.string.lmo_unavailable) to false
    }

    private fun minutes(sec: Long): Long = (sec.coerceAtLeast(0) / 60).coerceAtLeast(1)
}

/**
 * 메인의 오늘 체력 카드 — 남은 분 · 막대, 덮지 못한 러닝이 있으면 한 줄, 거의 다 썼고 회복이 남았으면 "광고 보고 체력 10분"
 * (플러스면 "체력 10분 바로 받기"). 회복을 다 받았으면 한 줄.
 */
@Composable
fun LiteStaminaCard(economy: LiteEconomyV2, working: Boolean, onRecover: () -> Unit, modifier: Modifier = Modifier, nowMs: Long = System.currentTimeMillis()) {
    val c = Lite.colors
    val s = economy.stamina
    val leftText = stringResource(R.string.lmo_stamina_left, s.leftMinutes)
    val title = stringResource(R.string.lmo_stamina_title)
    LiteCard(modifier.fillMaxWidth().testTag("lite-stamina")) {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
            Row(
                Modifier.fillMaxWidth().semantics(mergeDescendants = true) { contentDescription = "$title $leftText" },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(title, style = liteText(14.sp, c.label, FontWeight.SemiBold), modifier = Modifier.weight(1f))
                Text(leftText, style = liteText(16.sp, c.text, FontWeight.Bold), modifier = Modifier.testTag("lite-stamina-left"))
            }
            Box(Modifier.padding(top = 8.dp).fillMaxWidth().height(8.dp).clip(CircleShape).background(c.adFill)) {
                if (s.leftShare > 0f) Box(Modifier.fillMaxHeight().fillMaxWidth(s.leftShare).clip(CircleShape).background(c.point))
            }
            val pending = economy.pending
            when {
                pending != null -> Note(stringResource(R.string.lmo_pending_line, pending.uncountedMinutes), "lite-stamina-pending")
                s.leftSec <= 0 -> Note(stringResource(R.string.lmo_stamina_empty), "lite-stamina-empty")
            }
            if (economy.offersRecover) {
                Spacer(Modifier.height(10.dp))
                val plus = economy.plus.activeAt(nowMs)
                LiteRewardButton(
                    text = stringResource(if (plus) R.string.lmo_recover_plus else R.string.lmo_recover_ad, s.recoverMinutes),
                    onClick = onRecover, working = working, filled = false, tag = "lite-stamina-recover",
                )
            } else if (s.low && s.recoversLeft <= 0) {
                Note(stringResource(R.string.lmo_recover_done_all), "lite-stamina-done")
            }
        }
    }
}

@Composable
private fun Note(text: String, tag: String) {
    Text(
        text, style = liteText(13.sp, Lite.colors.label, FontWeight.Medium, 1.4f),
        modifier = Modifier.padding(top = 8.dp).testTag(tag),
    )
}

/** 러닝 결과 · 기록 상세의 더 받기 — 그 러닝의 서버 값 */
data class LiteRunMoney(
    /** 체력이 덮은 · 덮지 못한 시간(초) */
    val countedSec: Long,
    val uncountedSec: Long,
    val canRecover: Boolean,
    val canDouble: Boolean,
    val doubleBonus: Int,
    /** 한 번 회복하는 분 */
    val recoverMinutes: Long,
    /** 플러스 — 광고 없이 바로 */
    val plus: Boolean,
) {
    val any: Boolean get() = canRecover || canDouble

    companion object {
        /** 러닝의 서버 값 + 오늘 남은 횟수 — 남은 횟수가 없거나 2배로 더 받을 것이 0 이면 그 버튼을 두지 않는다 */
        fun of(
            countedSec: Long,
            uncountedSec: Long,
            canRecover: Boolean,
            canDouble: Boolean,
            doubleBonus: Int,
            economy: LiteEconomyV2,
            nowMs: Long,
        ): LiteRunMoney = LiteRunMoney(
            countedSec = countedSec,
            uncountedSec = uncountedSec,
            canRecover = canRecover && economy.stamina.recoversLeft > 0,
            canDouble = canDouble && doubleBonus > 0 && economy.stamina.doublesLeft > 0,
            doubleBonus = doubleBonus,
            recoverMinutes = economy.stamina.recoverMinutes,
            plus = economy.plus.activeAt(nowMs),
        )
    }
}

/**
 * 더 받기 묶음 — 덮은 · 덮지 못한 몫 한 줄, 그 아래 버튼. 둘 다 받을 수 있으면 체력 회복이 큰 버튼(덮지 못한 몫이 포인트가 된다),
 * 2배는 테두리 버튼. 받을 것이 없으면 한 줄만.
 */
@Composable
fun LiteRunMoneyBlock(money: LiteRunMoney, working: LiteAdKind?, onRecover: () -> Unit, onDouble: () -> Unit, modifier: Modifier = Modifier) {
    val c = Lite.colors
    Column(modifier.fillMaxWidth().testTag("lite-run-money"), horizontalAlignment = Alignment.CenterHorizontally) {
        if (money.uncountedSec > 0) {
            val line = if (money.countedSec >= 60) {
                stringResource(
                    R.string.lmo_result_split, money.countedSec / 60, LiteMoneyFormat.minutesUp(money.uncountedSec),
                )
            } else {
                stringResource(R.string.lmo_result_all_uncounted)
            }
            Text(
                line, style = liteText(13.sp, c.label, FontWeight.Medium, 1.4f), textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = 12.dp).testTag("lite-run-uncounted"),
            )
        }
        if (money.any) {
            Spacer(Modifier.height(10.dp))
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (money.canRecover) {
                    LiteRewardButton(
                        text = stringResource(if (money.plus) R.string.lmo_result_more_plus else R.string.lmo_result_more_ad, money.recoverMinutes),
                        onClick = onRecover, working = working == LiteAdKind.RECOVER, enabled = working == null,
                        filled = true, tag = "lite-run-recover",
                    )
                }
                if (money.canDouble) {
                    LiteRewardButton(
                        text = stringResource(if (money.plus) R.string.lmo_result_double_plus else R.string.lmo_result_double_ad, money.doubleBonus),
                        onClick = onDouble, working = working == LiteAdKind.DOUBLE, enabled = working == null,
                        filled = !money.canRecover, tag = "lite-run-double",
                    )
                }
            }
        }
    }
}

/**
 * 더 받기 버튼 — 큰 것(초록 면 · 흰 글)과 작은 것(흰 면 · 초록 테). 도는 동안은 "광고를 불러오고 있어요"로 바뀌고 누를 수 없다.
 * 앱의 파란 주 버튼(러닝 시작 · 확인)과 겹치지 않게 포인트 초록을 쓴다.
 */
@Composable
fun LiteRewardButton(text: String, onClick: () -> Unit, working: Boolean, filled: Boolean, tag: String, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val c = Lite.colors
    val shape = RoundedCornerShape(26.dp)
    val on = enabled && !working
    val label = if (working) stringResource(R.string.lmo_working) else text
    val fg = if (filled) Color.White else c.pointText
    Box(
        modifier.fillMaxWidth().heightIn(min = if (filled) 52.dp else 46.dp).clip(shape)
            .background(if (filled) c.point.copy(alpha = if (on) 1f else .55f) else c.panel, shape)
            .then(if (filled) Modifier else Modifier.border(2.dp, c.point.copy(alpha = if (on) 1f else .45f), shape))
            .feedbackClickable(enabled = on, cue = FeedbackCue.Tap, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 10.dp).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, style = liteText(if (filled) 16.sp else 15.sp, fg, FontWeight.Bold), textAlign = TextAlign.Center)
    }
}

/** 화면의 Activity — 광고 · 결제 창을 띄울 곳 */
internal fun Context.liteActivity(): Activity? {
    var c: Context? = this
    while (c is ContextWrapper) {
        if (c is Activity) return c
        c = c.baseContext
    }
    return null
}
