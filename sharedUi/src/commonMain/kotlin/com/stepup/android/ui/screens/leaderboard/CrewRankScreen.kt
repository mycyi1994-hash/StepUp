package com.stepup.android.ui.screens.leaderboard

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.ui.res.*
import com.stepup.android.domain.CrewBoard
import com.stepup.android.domain.LeaderEntry
import com.stepup.android.domain.LeaderLoad
import com.stepup.android.domain.LeaderboardMath
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.RunPage
import com.stepup.android.ui.components.RunSpinner
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.walk.CrewV3
import com.stepup.android.ui.screens.walk.crewV3Ink
import com.stepup.android.ui.screens.walk.v3Number
import com.stepup.android.ui.screens.walk.v3Text

/*
 * 크루 순위(2026-12-01 시안 ranking-01) — 러닝 시작의 "크루 순위" · 함께 뛰기의 순위.
 *
 * 위 트랙 장면에서 이번 주 크루들이 달린 거리만큼 트랙 위에 선다(우리 크루는 크게 · 보라). 장면 위 "이번 주"와 우리 크루 순위 ·
 * 바로 앞 크루까지 남은 거리 한 줄, 아래 순위 목록(우리 크루는 보라 테두리). 값은 서버 weekly_crew_board 그대로 — 순위를 다시 세지 않는다.
 * 크루 전체 거리를 큰 숫자로 내세우지 않는다(목록 줄의 km 는 순위의 근거라 둔다).
 * 시안의 "지난주" 칸은 서버가 지난주 순위를 주지 않아 두지 않았다. 개인 순위는 머리 오른쪽 "개인 순위"로(예전 리더보드 화면).
 */

@Composable
fun CrewRankScreen(
    onBack: () -> Unit,
    onPersonal: (() -> Unit)? = null,
    viewModel: LeaderboardViewModel = viewModel(),
) {
    LaunchedEffect(viewModel) { viewModel.open(LeaderBoardKind.CREW) }
    val crew by viewModel.crew.collectAsStateWithLifecycle()
    val more by viewModel.more.collectAsStateWithLifecycle()
    CrewRankContent(
        state = crew, onBack = onBack, onPersonal = onPersonal,
        onRetry = { viewModel.retry(LeaderBoardKind.CREW) },
        onMore = { viewModel.loadMore(LeaderBoardKind.CREW) },
        loadingMore = LeaderBoardKind.CREW in more,
    )
}

@Composable
internal fun CrewRankContent(
    state: LeaderLoad<CrewBoard>,
    onBack: () -> Unit,
    onPersonal: (() -> Unit)?,
    onRetry: () -> Unit,
    onMore: () -> Unit,
    loadingMore: Boolean,
) {
    val ink = crewV3Ink()
    RunPage(
        onBack = onBack,
        modifier = Modifier.testTag("crew-rank"),
        crumb = stringResource(Res.string.hv3_rank_title),
        trailing = onPersonal?.let { open ->
            {
                Text(
                    stringResource(Res.string.hv3_rank_personal), style = v3Text(15.sp, ink.sub, FontWeight.Bold),
                    modifier = Modifier.clip(RoundedCornerShape(12.dp)).feedbackClickable(role = Role.Button, onClick = open)
                        .padding(horizontal = 10.dp, vertical = 12.dp).testTag("crew-rank-personal"),
                )
            }
        },
        scroll = false,
        contentPadding = PaddingValues(0.dp),
    ) {
        val board = (state as? LeaderLoad.Ready)?.value
        LazyColumn(
            Modifier.weight(1f).fillMaxWidth().testTag("crew-rank-list"),
            contentPadding = PaddingValues(start = StepUpUi.Gutter, end = StepUpUi.Gutter, top = 6.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item(key = "scene") { RankTrackCard(board) }
            when (state) {
                LeaderLoad.Loading -> item(key = "loading") {
                    Box(Modifier.fillMaxWidth().padding(vertical = 36.dp).testTag("lb-loading"), contentAlignment = Alignment.Center) {
                        RunSpinner(Modifier.size(32.dp))
                    }
                }
                is LeaderLoad.Failed -> item(key = "failed") {
                    RankStateCard(
                        stringResource(Res.string.lb_failed_title), if (state.offline) stringResource(Res.string.lb_failed_offline) else null,
                        stringResource(Res.string.lb_retry), onRetry, "lb-failed",
                    )
                }
                LeaderLoad.SignedOut -> item(key = "signed-out") {
                    RankStateCard(stringResource(Res.string.lb_signed_out_title), stringResource(Res.string.lb_signed_out_body), null, null, "lb-signed-out")
                }
                LeaderLoad.Unavailable -> item(key = "unavailable") {
                    RankStateCard(
                        stringResource(Res.string.lb_unavailable_title), stringResource(Res.string.lb_unavailable_body),
                        stringResource(Res.string.lb_retry), onRetry, "lb-unavailable",
                    )
                }
                is LeaderLoad.Ready -> {
                    val rows = rankRows(state.value)
                    items(rows, key = { "crew-${it.id}" }) { RankRow(it) }
                    if (state.value.total > state.value.top.size && state.value.top.size < LeaderboardViewModel.MAX_TOP) {
                        item(key = "more") {
                            Box(
                                Modifier.fillMaxWidth().heightIn(min = 52.dp).clip(RoundedCornerShape(16.dp))
                                    .feedbackClickable(enabled = !loadingMore, onClick = onMore).testTag("lb-crew-more"),
                                contentAlignment = Alignment.Center,
                            ) {
                                if (loadingMore) RunSpinner(Modifier.size(22.dp))
                                else Text(stringResource(Res.string.lb_more), style = v3Text(15.sp, ink.sub, FontWeight.Bold))
                            }
                        }
                    }
                }
            }
        }
    }
}

/** 목록 — 상위 크루, 우리 크루가 그 밖이면 끝에 한 줄 */
internal fun rankRows(board: CrewBoard): List<LeaderEntry> {
    val mine = board.mine?.takeIf { it.rank != null }
    return if (mine == null || board.top.any { it.id == mine.id }) board.top else board.top + mine
}

/** 바로 앞 순위 크루 — 같은 집계의 상위 · 앞뒤 목록에서. 1위이거나 모르면 null */
internal fun aheadOf(board: CrewBoard): LeaderEntry? {
    val rank = board.mine?.rank ?: return null
    if (rank <= 1) return null
    return (board.nearby + board.top).firstOrNull { it.rank == rank - 1 }
}

/** 트랙 장면 카드 — 위 "이번 주" · 우리 크루 한 줄, 트랙 위 크루들(거리만큼), 아래 우리 크루까지 찬 막대 */
@Composable
private fun RankTrackCard(board: CrewBoard?) {
    val shape = RoundedCornerShape(28.dp)
    val mine = board?.mine
    val ahead = board?.let { aheadOf(it) }
    val line: String? = when {
        board == null -> null
        mine?.rank == null -> if (mine != null || board.top.isEmpty()) stringResource(Res.string.hv3_rank_none) else null
        mine.rank == 1 -> stringResource(Res.string.hv3_rank_first, mine.name)
        ahead != null -> {
            val gap = LeaderboardMath.gapToNext(mine.metric, ahead.metric) ?: 0.0
            if (gap <= 0.0) stringResource(Res.string.hv3_rank_mine_tied, mine.rank, ahead.rank ?: (mine.rank - 1))
            else stringResource(Res.string.hv3_rank_mine, mine.rank, ahead.rank ?: (mine.rank - 1), LeaderboardMath.gapKm(gap).removeSuffix(".0"))
        }
        else -> null
    }
    val dark = crewV3Ink().dark
    Box(
        Modifier.fillMaxWidth().height(300.dp).clip(shape).stepUpRim(shape, RimKind.Photo).testTag("crew-rank-scene"),
    ) {
        com.stepup.android.ui.screens.walk.TrackFill(Modifier.fillMaxSize())
        Column(Modifier.padding(start = 22.dp, top = 20.dp, end = 22.dp)) {
            Text(
                stringResource(Res.string.hv3_rank_week), style = v3Text(24.sp, if (dark) Color.White else Color(0xFF10192C), FontWeight.ExtraBold, 1.2f),
                modifier = Modifier.semantics { heading() },
            )
            if (line != null) {
                Text(line, style = v3Text(16.sp, if (dark) Color(0xFFB7C8FF) else Color(0xFF2458E9), FontWeight.Bold), maxLines = 2, modifier = Modifier.testTag("crew-rank-gap"))
            }
        }
        val runners = board?.let { sceneCrews(it) }.orEmpty()
        if (runners.isNotEmpty()) TrackRunners(runners, Modifier.fillMaxWidth().align(Alignment.BottomCenter).padding(bottom = 26.dp))
    }
}

/** 장면에 세울 크루 — 상위 다섯, 우리 크루가 그 밖이면 우리 크루도 */
private fun sceneCrews(board: CrewBoard): List<LeaderEntry> {
    val top = board.top.filter { it.rank != null }.take(5)
    val mine = board.mine?.takeIf { it.rank != null }
    return if (mine == null || top.any { it.id == mine.id }) top else top + mine
}

/** 트랙 위 크루들 — 가장 많이 달린 크루가 오른쪽 끝, 나머지는 거리 비율만큼. 아래 막대는 우리 크루까지 보라로 찬다 */
@Composable
private fun TrackRunners(crews: List<LeaderEntry>, modifier: Modifier) {
    BoxWithConstraints(modifier.height(132.dp)) {
        val small = 50.dp
        val big = 64.dp
        val pad = 6.dp
        val span = maxWidth - pad * 2 - big
        val max = crews.maxOf { it.metric }.coerceAtLeast(0.001)
        val min = crews.minOf { it.metric }
        // 거리 비율로 자리 — 가장 적은 크루도 왼쪽 끝에 붙지 않게 바닥 0.12
        val raw = crews.map { e ->
            val f = if (max - min < 1e-6) 1f else (0.12f + 0.88f * ((e.metric - min) / (max - min)).toFloat())
            e to (span * f)
        }.sortedBy { it.second }
        // 겹침 줄이기 — 이웃한 둘은 (두 칸 너비의 반 + 4dp) 만큼 띄운다. 오른쪽 끝을 넘으면 끝에서부터 당긴다
        fun slot(e: LeaderEntry): Dp = maxOf(if (e.isMe) big else small, 56.dp)
        val placed = mutableListOf<Pair<LeaderEntry, Dp>>()
        raw.forEach { (e, x) ->
            val prev = placed.lastOrNull()
            val need = prev?.let { it.second + (slot(it.first) + slot(e)) / 2 + 4.dp }
            placed += e to (if (need != null && x < need) need else x)
        }
        val shifted = placed.toMutableList()
        if (shifted.isNotEmpty() && shifted.last().second > span) {
            shifted[shifted.lastIndex] = shifted.last().first to span
            for (i in shifted.lastIndex - 1 downTo 0) {
                val next = shifted[i + 1]
                val limit = next.second - (slot(next.first) + slot(shifted[i].first)) / 2 - 4.dp
                if (shifted[i].second > limit) shifted[i] = shifted[i].first to maxOf(limit, 0.dp)
            }
        }
        val mineX = shifted.firstOrNull { it.first.isMe }?.second
        // 아래 막대
        Box(
            Modifier.align(Alignment.BottomStart).padding(horizontal = pad).fillMaxWidth().height(14.dp)
                .clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = 0.75f)),
        )
        if (mineX != null) {
            Box(
                Modifier.align(Alignment.BottomStart).padding(start = pad).width(mineX + big / 2).height(14.dp)
                    .clip(RoundedCornerShape(50)).background(CrewV3.Violet),
            )
        }
        // 우리 크루를 맨 위에 그린다
        shifted.sortedBy { it.first.isMe }.forEach { (e, x) ->
            val size = if (e.isMe) big else small
            val left = pad + x + (big - size) / 2
            Column(
                Modifier.offset(x = left - 6.dp, y = 0.dp).width(size + 12.dp).align(Alignment.BottomStart)
                    .padding(bottom = 22.dp)
                    .semantics(mergeDescendants = true) { contentDescription = "${e.rank}. ${e.name} ${LeaderboardMath.km(e.metric)}km" }
                    .testTag("crew-rank-runner-${e.id}"),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                val face = CrewV3.emblem(e.tint).let { if (e.isMe) CrewV3.Violet else it }
                val r = RoundedCornerShape(size * 0.26f)
                Box(
                    Modifier.size(size).clip(r).background(Color.White).padding(3.dp).clip(RoundedCornerShape(size * 0.22f)).background(face),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(e.mark.take(1), style = v3Text((size.value * 0.4f).sp, Color.White, FontWeight.ExtraBold, 1.1f))
                }
                Spacer(Modifier.height(6.dp))
                Text(
                    stringResource(Res.string.hv3_km, kmShort(e.metric)),
                    style = v3Text(12.sp, if (e.isMe) Color.White else Color(0xFF10192C), FontWeight.Bold, 1.1f),
                    maxLines = 1, softWrap = false,
                    modifier = Modifier.wrapContentWidth(unbounded = true).clip(RoundedCornerShape(8.dp))
                        .background(if (e.isMe) CrewV3.Violet else Color.White).padding(horizontal = 6.dp, vertical = 3.dp),
                )
            }
        }
    }
}

/** 장면 · 목록의 km — 10km 넘으면 정수(142km), 아래는 한 자리 */
private fun kmShort(km: Double): String =
    if (km >= 10.0) "${com.stepup.android.domain.formatFixed((kotlin.math.floor(km)).toDouble(), 0)}" else LeaderboardMath.km(km)

/** 순위 한 줄 — 순위 · 크루 색 머리글자 · 이름 · km. 우리 크루는 보라 테두리 · 옅은 보라 면 */
@Composable
private fun RankRow(e: LeaderEntry) {
    val ink = crewV3Ink()
    val shape = RoundedCornerShape(22.dp)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 84.dp).clip(shape)
            .background(if (e.isMe) ink.violetSoft else ink.card)
            .then(if (e.isMe) Modifier.border(1.5.dp, CrewV3.Violet, shape) else Modifier.stepUpRim(shape, RimKind.Surface))
            .padding(horizontal = 20.dp, vertical = 12.dp).testTag(if (e.isMe) "crew-rank-mine" else "crew-rank-row-${e.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            e.rank?.toString() ?: "-", style = v3Number(20.sp, if (e.isMe) ink.violetText else ink.faint),
            modifier = Modifier.width(34.dp),
        )
        val face = CrewV3.emblem(e.tint).let { if (e.isMe) CrewV3.Violet else it }
        Box(Modifier.size(52.dp).clip(RoundedCornerShape(14.dp)).background(face), contentAlignment = Alignment.Center) {
            Text(e.mark.take(1), style = v3Text(20.sp, Color.White, FontWeight.ExtraBold, 1.1f))
        }
        Spacer(Modifier.width(16.dp))
        Text(
            e.name, style = v3Text(17.sp, ink.label, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        Spacer(Modifier.width(8.dp))
        Text(stringResource(Res.string.hv3_km, kmShort(e.metric)), style = v3Number(22.sp, ink.label), maxLines = 1)
    }
}

/** 불러오지 못함 · 로그인 · 순위 없음 — 지어낸 숫자 대신 */
@Composable
private fun RankStateCard(title: String, body: String?, action: String?, onAction: (() -> Unit)?, tag: String) {
    val ink = crewV3Ink()
    val shape = RoundedCornerShape(22.dp)
    Column(
        Modifier.fillMaxWidth().clip(shape).background(ink.card).stepUpRim(shape, RimKind.Surface).padding(22.dp).testTag(tag),
    ) {
        Text(title, style = v3Text(18.sp, ink.label, FontWeight.Bold))
        if (body != null) Text(body, style = v3Text(15.sp, ink.sub), modifier = Modifier.padding(top = 4.dp))
        if (action != null && onAction != null) {
            Text(
                action, style = v3Text(16.sp, ink.violetText, FontWeight.ExtraBold),
                modifier = Modifier.padding(top = 10.dp).clip(RoundedCornerShape(12.dp)).feedbackClickable(role = Role.Button, onClick = onAction)
                    .padding(vertical = 8.dp, horizontal = 2.dp).testTag("$tag-retry"),
            )
        }
    }
}
