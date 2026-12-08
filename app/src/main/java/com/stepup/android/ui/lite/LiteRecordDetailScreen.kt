package com.stepup.android.ui.lite

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.data.remote.LiteCall
import com.stepup.android.data.repo.LiteRepository
import com.stepup.android.domain.lite.LiteFormat
import com.stepup.android.domain.lite.LiteRun
import com.stepup.android.domain.lite.LiteSplits
import com.stepup.android.domain.toGeoPoints
import com.stepup.android.ui.components.LiveRouteMap
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import java.time.ZoneId

/** 기록 하나 — 불러오는 중 · 받음 · 못 읽음 */
sealed interface LiteRunLoad {
    data object Loading : LiteRunLoad
    data class Ready(val run: LiteRun) : LiteRunLoad
    data object Failed : LiteRunLoad
}

/**
 * 기록 상세(시안 15) — 머리는 시작 날짜 · 시각, 파란 카드(종류 · 거리 · 시간 · 페이스 · 걸음 · 작은 지도), km 구간 막대,
 * 남은 자리를 채우는 스댕이 그림, 아래 공유 · 확인. 포인트가 쌓이지 않은 러닝(VOID)은 서버가 준 까닭 한 문장을 카드로.
 */
@Composable
fun LiteRecordDetailScreen(id: String, onBack: () -> Unit) {
    var load by remember(id) { mutableStateOf<LiteRunLoad>(LiteRunLoad.Loading) }
    var tries by remember { mutableIntStateOf(0) }
    LaunchedEffect(id, tries) {
        // 다시 읽기(더 받은 뒤)는 지금 화면을 두고 바꾼다 — 처음만 "불러오는 중"
        if (load !is LiteRunLoad.Ready || tries == 0) load = LiteRunLoad.Loading
        load = when (val r = LiteRepository.shared.run(id)) {
            is LiteCall.Ok -> LiteRunLoad.Ready(r.value)
            else -> LiteRunLoad.Failed
        }
    }
    var sharing by rememberSaveable { mutableStateOf(false) }
    // 경제 2판 — 오늘 러닝이면 광고(플러스면 광고 없이)로 더 받기. 받은 뒤 이 러닝을 다시 읽는다(서버가 정한 포인트 · 남은 버튼)
    val me by rememberLiteMe()
    val economy = me?.economy
    val claim = rememberLiteClaim(runId = id.takeIf { it.isNotBlank() }) { tries++ }
    val ready = (load as? LiteRunLoad.Ready)?.run
    val money = if (economy != null && ready != null && !ready.void && (ready.canRecover || ready.canDouble || ready.uncountedSec > 0)) {
        LiteRunMoney.of(
            ready.countedSec, ready.uncountedSec, ready.canRecover, ready.canDouble, ready.doubleBonus, economy, System.currentTimeMillis(),
        )
    } else {
        null
    }
    LiteRecordDetailContent(
        load, onBack = onBack, onShare = { sharing = true }, onRetry = { tries++ },
        money = money?.let { m ->
            {
                LiteRunMoneyBlock(
                    m, working = claim.working,
                    onRecover = { claim.claim(com.stepup.android.domain.lite.LiteAdKind.RECOVER, id) },
                    onDouble = { claim.claim(com.stepup.android.domain.lite.LiteAdKind.DOUBLE, id) },
                )
            }
        },
    )
    val run = (load as? LiteRunLoad.Ready)?.run
    if (sharing && run != null) {
        // 공유는 PRO 러닝 공유와 같은 시트(지도 · 기록 카드) — 포인트 · SUP 는 적지 않는다
        com.stepup.android.ui.screens.walk.RunShareSheet(
            km = run.km, elapsedSec = run.activeSec, startedAt = run.startedAt, steps = run.steps.toInt().coerceAtLeast(0),
            track = run.route.toGeoPoints(), shoe = null, onDismiss = { sharing = false },
        )
    }
}

/** 기록 상세 — 상태 없는 그림 */
@Composable
fun LiteRecordDetailContent(
    load: LiteRunLoad,
    onBack: () -> Unit = {},
    onShare: () -> Unit = {},
    onRetry: () -> Unit = {},
    zone: ZoneId = ZoneId.systemDefault(),
    map: Boolean = true,
    /** 경제 2판 — 오늘 러닝의 더 받기(1판 · 지난 러닝이면 null) */
    money: (@Composable () -> Unit)? = null,
) {
    val c = Lite.colors
    val run = (load as? LiteRunLoad.Ready)?.run
    Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.navigationBars).testTag("lite-record")) {
        LiteHeader(run?.let { liteDate(it.startedAt, zone) } ?: stringResource(R.string.lsh_records_title), onBack)
        LiteFillColumn(Modifier.weight(1f)) {
            when (load) {
                LiteRunLoad.Loading -> NoteCard(stringResource(R.string.lsh_records_loading))
                LiteRunLoad.Failed -> NoteCard(stringResource(R.string.lsh_record_failed), stringResource(R.string.lsh_retry), onRetry)
                is LiteRunLoad.Ready -> {
                    Hero(load.run, map)
                    if (money != null) {
                        Spacer(Modifier.height(12.dp))
                        money()
                    }
                    val splits = remember(load.run.id) { LiteSplits.of(load.run.route) }
                    if (splits.isNotEmpty()) {
                        Spacer(Modifier.height(10.dp))
                        SplitsCard(splits)
                    }
                    val reason = load.run.reason
                    if (load.run.void) {
                        Spacer(Modifier.height(10.dp))
                        LiteCard(Modifier.fillMaxWidth().testTag("lite-record-void")) {
                            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(stringResource(R.string.lsh_void_title), style = liteText(15.sp, c.text, FontWeight.Bold))
                                // 서버 까닭(한국어 한 문장)은 아는 것만 이 앱의 글로 — 모르면 일반 글(4개 언어)
                                if (!reason.isNullOrBlank()) {
                                    Text(
                                        com.stepup.android.ui.lite.run.liteServerVoidText(reason),
                                        style = liteText(14.sp, c.label, FontWeight.SemiBold, 1.45f),
                                    )
                                }
                            }
                        }
                    }
                }
            }
            Spacer(Modifier.height(10.dp))
            LitePupScene(Modifier.fillMaxWidth().weight(1f).heightIn(min = 100.dp))
            Spacer(Modifier.height(12.dp))
            Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlineButton(stringResource(R.string.lsh_share), onShare, enabled = run != null, modifier = Modifier.weight(1f).testTag("lite-record-share"))
                FilledButton(stringResource(R.string.lsh_ok), onBack, Modifier.weight(1.6f).testTag("lite-record-ok"))
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

/** 파란 카드 — 종류 · 큰 거리 km · 시간 · 페이스 · 걸음, 오른쪽 작은 지도(경로가 없으면 스댕이) */
@Composable
private fun Hero(run: LiteRun, map: Boolean) {
    val shape = RoundedCornerShape(26.dp)
    val kind = stringResource(if (run.flash) R.string.lsh_kind_flash else R.string.lsh_kind_solo)
    Box(Modifier.fillMaxWidth().heightIn(min = 132.dp).clip(shape).liteStripes(Lite.colors.blue).testTag("lite-record-hero")) {
        Column(Modifier.padding(start = 20.dp, top = 18.dp, bottom = 18.dp, end = 132.dp).semantics(mergeDescendants = true) {}) {
            Text(kind, style = liteText(13.sp, Color.White.copy(alpha = .85f), FontWeight.SemiBold))
            Row(Modifier.padding(top = 4.dp), verticalAlignment = Alignment.Bottom) {
                Text(LiteFormat.km2(run.km), style = liteNum(46.sp, Color.White), modifier = Modifier.alignByBaseline())
                Text(stringResource(R.string.lsh_km), style = liteText(16.sp, Color.White, FontWeight.SemiBold), modifier = Modifier.padding(start = 4.dp).alignByBaseline())
            }
            Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Text(LiteFormat.duration(run.activeSec), style = liteNum(15.sp, Color.White))
                run.paceSecPerKm?.let { Text(LiteFormat.pace(it), style = liteNum(15.sp, Color.White)) }
                Row(verticalAlignment = Alignment.Bottom) {
                    Text(LiteFormat.count(run.steps), style = liteNum(15.sp, Color.White), modifier = Modifier.alignByBaseline())
                    Text(stringResource(R.string.lsh_steps_unit), style = liteText(11.sp, Color.White, FontWeight.SemiBold), modifier = Modifier.padding(start = 2.dp).alignByBaseline())
                }
            }
        }
        val thumb = RoundedCornerShape(18.dp)
        Box(
            Modifier.align(Alignment.CenterEnd).padding(end = 16.dp).size(100.dp).clip(thumb)
                .background(Color.White).border(3.dp, Color.White, thumb),
        ) {
            val route = remember(run.id) { run.route.toGeoPoints() }
            if (map && route.size >= 2) {
                LiveRouteMap(points = route, modifier = Modifier.fillMaxSize().clip(thumb), seed = run.id.hashCode())
            } else {
                LitePup(Modifier.fillMaxSize(), shape = thumb)
            }
        }
    }
}

/** km 구간 — "1km [막대] 6′20″", 빠른 구간일수록 막대가 길다 */
@Composable
private fun SplitsCard(splits: List<Long>) {
    val c = Lite.colors
    val fastest = splits.filter { it > 0 }.minOrNull() ?: return
    LiteCard(Modifier.fillMaxWidth().testTag("lite-record-splits")) {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
            splits.forEachIndexed { index, sec ->
                Row(Modifier.fillMaxWidth().heightIn(min = 34.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.lsh_split_km, index + 1), style = liteNum(14.sp, c.label), modifier = Modifier.width(40.dp))
                    Box(Modifier.weight(1f).height(10.dp).clip(CircleShape).background(c.adFill)) {
                        val share = if (sec > 0) (fastest.toFloat() / sec * 0.9f).coerceIn(0.08f, 0.9f) else 0.08f
                        Box(Modifier.fillMaxHeight().fillMaxWidth(share).clip(CircleShape).background(c.blue))
                    }
                    Text(LiteFormat.pace(sec), style = liteNum(15.sp, c.text), modifier = Modifier.width(56.dp).padding(start = 10.dp))
                }
            }
        }
    }
}

/** 공유 — 흰 면 · 파란 테(시안 .qsec2) */
@Composable
internal fun OutlineButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val c = Lite.colors
    val shape = RoundedCornerShape(28.dp)
    Box(
        modifier.heightIn(min = 54.dp).clip(shape).background(c.panel, shape).border(2.dp, if (enabled) c.blue else c.line, shape)
            .feedbackClickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = liteText(16.sp, if (enabled) c.blue else c.muted, FontWeight.Bold))
    }
}

/** 확인 — 파란 면 · 가운데 글(넘어가지 않는 주 버튼이라 화살표 없음) */
@Composable
internal fun FilledButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val c = Lite.colors
    val shape = RoundedCornerShape(28.dp)
    Box(
        modifier.heightIn(min = 54.dp).clip(shape).background(c.blue, shape).border(2.dp, Color.White.copy(alpha = .5f), shape)
            .feedbackClickable(cue = FeedbackCue.Tap, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = liteText(16.sp, Color.White, FontWeight.Bold))
    }
}
