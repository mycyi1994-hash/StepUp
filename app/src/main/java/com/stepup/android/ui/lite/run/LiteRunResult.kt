package com.stepup.android.ui.lite.run

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.data.local.UploadState
import com.stepup.android.data.remote.LiteRunRecorded
import com.stepup.android.domain.LiteRunLocal
import com.stepup.android.domain.LiteRunText
import com.stepup.android.domain.lite.LiteFlashRefusal
import com.stepup.android.domain.lite.LiteVoidReason
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.experience.FeedbackCue
import kotlin.math.roundToInt

/** 결과 화면의 규칙 — 포인트는 서버가 확인한 값만, 확인 전에는 "확인 중"(폰이 셈하지 않는다) */
internal object LiteResultRules {
    /**
     * 폰 DB 의 라이트 러닝 한 줄에서 포인트 칩 — 서버가 받았으면(SIGNED · OK) 그 포인트, 받지 못했으면(무효 · 거절 · 폰이 무효로 봄) 없음,
     * 그 밖(아직 올리지 못함 · 끊김 · 줄을 아직 못 읽음)은 확인 중.
     */
    fun points(uploadState: String?, verdict: String?, points: Double?): LitePoints = when {
        uploadState == UploadState.SIGNED.name && verdict == LiteRunRecorded.VERDICT_OK ->
            LitePoints.Earned((points ?: 0.0).coerceAtLeast(0.0).roundToInt())
        uploadState == UploadState.SIGNED.name || uploadState == UploadState.REJECTED.name -> LitePoints.None
        else -> LitePoints.Checking
    }

    /** 번개러닝 — 고른 거리를 다 달렸는가(시안 12 "5km 도착") */
    fun arrived(km: Double, goalKm: Double?): Boolean = goalKm != null && goalKm > 0 && km + 0.005 >= goalKm

    /** 오늘 받을 수 있는 포인트를 다 받았는가(서버 답의 오늘 포인트 · 최대) */
    fun capReached(answer: LiteRunRecorded?): Boolean = answer != null && answer.todayCap > 0 && answer.todayPoints >= answer.todayCap
}

/** 결과 화면이 그리는 값 */
internal data class LiteResultUi(
    val flash: Boolean,
    val title: String,
    val points: LitePoints,
    /** 포인트 칩 아래 한 줄 — 받지 못한 까닭 · 오늘 최대를 다 받음. 없으면 null */
    val note: String? = null,
    /** 신은 신발 레벨이 올랐으면 새 레벨 */
    val levelUp: Int? = null,
    /** 거리(km) — 모르면 null("—") */
    val km: Double?,
    val elapsedSec: Long,
    val steps: Int,
    /** 번개러닝 — 함께 출발한 사람(나 포함)의 동그라미 열쇠 */
    val faces: List<Pair<String, Boolean>> = emptyList(),
    val together: Int = 1,
)

/**
 * 라이트 러닝 끝(시안 06 혼자 · 12 번개) — 스댕이 · 제목 · 포인트(서버가 확인한 뒤에만 숫자) · 숫자 칸 · 지도(혼자) 또는 함께 달린 사람(번개) ·
 * 광고 자리(테스트 판만) · 공유 / 확인. 넘치면 가운데가 스크롤된다(아래 버튼은 늘 보인다).
 */
@Composable
internal fun LiteRunResultContent(
    ui: LiteResultUi,
    map: (@Composable BoxScope.() -> Unit)?,
    onShare: () -> Unit,
    onDone: () -> Unit,
    /** 경제 2판 — 덮은 · 덮지 못한 몫과 광고(플러스면 광고 없이)로 더 받기. 1판이면 null */
    money: (@Composable () -> Unit)? = null,
    /** [money] 의 대략 높이(광고 자리를 그만큼 줄인다) */
    moneyHeight: androidx.compose.ui.unit.Dp = 0.dp,
) {
    val c = StepUpUi.colors
    BackHandler { onDone() }
    Column(Modifier.fillMaxSize().background(c.background).statusBarsPadding().navigationBarsPadding().testTag("lite-run-result")) {
        androidx.compose.foundation.layout.BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
        // 광고 자리는 남는 자리를 채운다(시안 06 · 12) — 위의 그림 · 제목 · 칩 · 숫자 칸(· 지도)의 대략 높이를 빼고, 넘치면 스크롤
        val above = if (ui.flash) 470.dp else 600.dp
        val extra = (if (ui.note != null) 26.dp else 0.dp) + (if (ui.levelUp != null) 28.dp else 0.dp) +
            (if (!ui.flash && map == null) (-180).dp else 0.dp) + (if (money != null) moneyHeight else 0.dp)
        val adHeight = (maxHeight - above - extra).coerceIn(110.dp, 320.dp)
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.height(if (ui.flash) 34.dp else 38.dp))
            LitePupCircle(if (ui.flash) 130.dp else 150.dp)
            Spacer(Modifier.height(if (ui.flash) 12.dp else 14.dp))
            Text(
                ui.title, style = liteText(22.sp, c.label, FontWeight.Bold), textAlign = TextAlign.Center,
                modifier = Modifier.semantics { heading() }.testTag("lite-run-result-title"),
            )
            Spacer(Modifier.height(10.dp))
            LitePointsChip(ui.points)
            ui.note?.let { note ->
                Spacer(Modifier.height(8.dp))
                Text(
                    note, style = liteText(13.sp, c.secondaryLabel, FontWeight.Medium), textAlign = TextAlign.Center,
                    modifier = Modifier.padding(horizontal = 12.dp).testTag("lite-run-result-note"),
                )
            }
            ui.levelUp?.let { level ->
                Spacer(Modifier.height(8.dp))
                // 이름 + 상태는 한 줄에 글 둘(가운뎃점으로 잇지 않는다)
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.testTag("lite-run-result-level")) {
                    Text(stringResource(R.string.lite_run_level_up), style = liteText(14.sp, c.label))
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(R.string.lite_run_level, level), style = liteNumber(16.sp, c.primary))
                }
            }
            if (money != null) {
                Spacer(Modifier.height(10.dp))
                money()
            }
            if (ui.flash) {
                Spacer(Modifier.height(16.dp))
                LiteFaces(ui.faces, 44.dp, max = 6, ring = 3.dp)
                Spacer(Modifier.height(6.dp))
                Text(
                    pluralStringResource(R.plurals.lite_run_together, ui.together, ui.together), style = liteText(14.sp, c.secondaryLabel),
                    modifier = Modifier.testTag("lite-run-result-together"),
                )
            }
            Spacer(Modifier.height(if (ui.flash) 20.dp else 22.dp))
            val km = stringResource(R.string.lite_run_km)
            val time = LiteStat(stringResource(R.string.lite_run_time), LiteRunText.clock(ui.elapsedSec), tag = "lite-run-result-time")
            val pace = LiteStat(
                stringResource(R.string.lite_run_pace), ui.km?.let { LiteRunText.pace(it, ui.elapsedSec) } ?: "—", tag = "lite-run-result-pace",
            )
            LiteStats(
                if (ui.flash) {
                    listOf(time, pace, LiteStat(stringResource(R.string.lite_run_steps), "%,d".format(ui.steps), tag = "lite-run-result-steps"))
                } else {
                    listOf(
                        LiteStat(
                            stringResource(R.string.lite_run_distance), ui.km?.let { LiteRunText.km(it) } ?: "—", km.takeIf { ui.km != null },
                            tag = "lite-run-result-distance",
                        ),
                        time, pace,
                    )
                },
            )
            if (!ui.flash && map != null) {
                Spacer(Modifier.height(10.dp))
                LiteMapFrame(Modifier.fillMaxWidth().height(170.dp).testTag("lite-run-result-map"), content = map)
            }
            Spacer(Modifier.height(10.dp))
            LiteAdSlot(height = adHeight)
            Spacer(Modifier.height(12.dp))
        }
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            LiteOutlineButton(stringResource(R.string.lite_run_share), onShare, Modifier.weight(1f).testTag("lite-run-share"))
            PrimaryButton(
                stringResource(R.string.lite_run_done), onDone, Modifier.weight(1.6f).heightIn(min = 56.dp).testTag("lite-run-done"),
                arrow = false,
            )
        }
    }
}

/** 파란 테 알약(시안 .qsec2) — 흰 바탕 · 파란 글 */
@Composable
internal fun LiteOutlineButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(28.dp)
    Box(
        modifier.heightIn(min = 52.dp).pressable(onClick = onClick, cue = FeedbackCue.Tap).clip(shape).background(c.card)
            .border(2.dp, c.primary, shape),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = liteText(16.sp, c.primary, FontWeight.Bold), maxLines = 1)
    }
}

/**
 * 포인트를 받지 못한 까닭 — 폰이 무효로 본 것은 이 앱의 글, 서버가 무효로 본 까닭(lite_record_run reason — 한국어 한 문장)은 아는 까닭만
 * 이 앱의 글로 옮긴다([LiteVoidReason] — 4개 언어). 모르는 까닭 · 서버가 요청을 거절한 것(오류 낱말)은 같은 일반 글로 둔다.
 */
@Composable
internal fun liteVoidReason(uploadError: String, verdictReason: String): String = when (uploadError) {
    LiteRunLocal.VOID_MOCK -> stringResource(R.string.lite_run_void_mock)
    LiteRunLocal.VOID_SIMULATED, LiteRunLocal.VOID_CHECK -> stringResource(R.string.lite_run_void_check)
    else -> liteServerVoidText(verdictReason)
}

/** 서버가 무효로 본 까닭(서버 글) → 화면 글. 모르면 "기록을 확인할 수 없는 러닝이에요" — 라이트 기록 상세도 쓴다 */
@Composable
internal fun liteServerVoidText(serverReason: String?): String = stringResource(
    when (LiteVoidReason.of(serverReason)) {
        LiteVoidReason.Kind.CLOCK -> R.string.lite_run_void_clock
        LiteVoidReason.Kind.TOO_LONG -> R.string.lite_run_void_long
        LiteVoidReason.Kind.BEFORE_SIGNUP -> R.string.lite_run_void_signup
        LiteVoidReason.Kind.STEPS -> R.string.lite_run_void_steps
        LiteVoidReason.Kind.SPEED -> R.string.lite_run_void_speed
        LiteVoidReason.Kind.OVERLAP -> R.string.lite_run_void_overlap
        null -> R.string.lite_run_void_check
    },
)

/** 번개를 열거나 들어갈 때 서버가 받지 않은 까닭 → 화면 글의 자원(서버 글을 그대로 보이지 않는다). [fallback] 은 모르는 거절의 글 */
@androidx.annotation.StringRes
internal fun liteFlashRefusalRes(serverReason: String?, @androidx.annotation.StringRes fallback: Int): Int =
    when (LiteFlashRefusal.of(serverReason)) {
        LiteFlashRefusal.FULL -> R.string.lite_flash_full
        LiteFlashRefusal.PAST -> R.string.lite_flash_past
        LiteFlashRefusal.GONE -> R.string.lite_flash_gone
        LiteFlashRefusal.TOO_OFTEN -> R.string.lite_flash_too_often
        LiteFlashRefusal.OTHER -> fallback
    }
