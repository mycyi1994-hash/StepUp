package com.stepup.android.ui.screens.walk

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.EmojiEvents
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.domain.CrewCard
import com.stepup.android.domain.CrewRoom
import com.stepup.android.domain.Post
import com.stepup.android.domain.RoomMode
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.RunSpinner
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.experience.feedbackClickable

/*
 * 러닝 시작(2026-12-01 시안 start-01 ~ 04) — 홈의 "러닝 시작"에서 연다. 크루를 앞에.
 *
 * 맨 위 큰 카드가 남는 높이를 다 차지한다(빈 곳은 스댕이 · 크루원 트랙 장면으로 채운다):
 *  - 내 크루의 다음 러닝이 있으면 그 러닝(크루 · 시각 · 코스 · 만나는 곳 · 오는 사람) · "참가하기"
 *  - 크루는 있는데 예정이 없으면 "예정된 크루 러닝이 없어요" · "크루 달리기 열기"
 *  - 크루가 없으면 근처 모집 중 크루 셋 · "크루 찾기"
 *  - 처음 온 사람(러닝 기록 · 크루 없음)이면 곧 출발하는 번개러닝(파란 카드) · "들어가기" — 없으면 "번개러닝 열기"
 * 아래는 열린 번개러닝 · 혼자 러닝 한 줄 · 내 기록과 크루 순위. 크루 전체 km 같은 숫자는 쓰지 않는다.
 * 값은 모두 저장소(크루 목록 · 크루 방 · 번개 글)에서 — 화면이 지어내지 않는다.
 */

/** 러닝 시작 위 카드가 보일 것 */
internal sealed interface StartCrew {
    /** 크루 · 방을 읽는 중 */
    data object Loading : StartCrew

    /** 내 크루의 다음 러닝(start-01) */
    data class Next(val crew: CrewCard, val room: CrewRoom) : StartCrew

    /**
     * 크루는 있는데 예정된 러닝이 없다(start-02) — [doneToday] 면 오늘 크루 러닝을 이미 달렸다.
     * [failed] 면 방 목록을 읽지 못했다(없는지 모른다 — "예정된 러닝이 없어요"라 하지 않는다, 뒤에서 10초마다 다시 읽는다)
     */
    data class NoRoom(val crew: CrewCard, val doneToday: Boolean = false, val failed: Boolean = false) : StartCrew

    /** 크루가 없다 — 근처 모집 중 크루(start-03) */
    data class NoCrew(val nearby: List<CrewCard>) : StartCrew

    /** 처음 온 사람 — 곧 출발하는 번개러닝(없으면 null) · 근처 크루 하나(start-04) */
    data class FirstTime(val flash: Post?, val nearby: CrewCard?) : StartCrew
}

/** 러닝 시작 화면의 누를 곳 */
internal data class RunStartActions(
    val onSolo: () -> Unit = {},
    val onRecords: () -> Unit = {},
    val onRanking: () -> Unit = {},
    /** 크루 방 — 만나서 방에 아직 들어가지 않았으면 방 화면, 아니면 대기실 */
    val onOpenRoom: (crewId: String, partyId: Long, preview: Boolean) -> Unit = { _, _, _ -> },
    /** 크루 달리기 열기 */
    val onOpenCrewRun: (crewId: String) -> Unit = {},
    /** 크루 찾기(함께 뛰기 › 크루) */
    val onFindCrew: () -> Unit = {},
    /** 번개러닝에 들어가기(참가한 뒤 대기실) */
    val onEnterFlash: (Post) -> Unit = {},
    /** 번개러닝 열기 */
    val onOpenFlash: () -> Unit = {},
    /** 크루 한 줄 — 크루 보기 */
    val onOpenCrew: (crewId: String) -> Unit = {},
    /** 이번 주 챌린지 — 코드가 있으면 그 챌린지, 없으면 목록 */
    val onChallenges: (code: String?) -> Unit = {},
)

/** 크루 보라 · 번개 파랑 카드의 면 · 아래 두께 */
private val StartBlue = Color(0xFF2458E9)
private val StartBlueDeep = Color(0xFF1A44C4)

/**
 * 몸통 — 위 큰 카드(남는 높이) · 열린 번개러닝 · 혼자 러닝 · 내 기록 | 크루 순위.
 * 화면이 넉넉하면 큰 카드가 아래 묶음을 뺀 높이를 다 차지하고, 낮거나 글자가 크면 카드는 제 높이로 두고 전체가 넘어간다.
 */
@Composable
internal fun RunStartV3Body(
    crew: StartCrew,
    flashes: List<Post>,
    now: Long,
    actions: RunStartActions,
    modifier: Modifier = Modifier,
    entering: Long? = null,
    opening: Boolean = false,
    challenges: com.stepup.android.domain.ChallengeWeek? = null,
) {
    val density = LocalDensity.current
    var lowerPx by remember { mutableStateOf(0) }
    // 큰 카드가 제 높이로 놓였을 때 잰 높이 — 남는 높이가 이보다 넉넉하면 카드를 늘려 채운다(글자가 커도 넘치지 않게).
    // 카드 종류가 바뀌면 다시 잰다
    var wrapPx by remember(crew::class) { mutableStateOf(0) }
    BoxWithConstraints(modifier.fillMaxSize()) {
        val gap = 10.dp
        val lower = with(density) { lowerPx.toDp() }
        val room = maxHeight - lower - gap - 4.dp
        val wrap = with(density) { wrapPx.toDp() }
        val fill = lowerPx > 0 && wrapPx > 0 && room >= wrap + 16.dp
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            Spacer(Modifier.height(4.dp))
            StartCrewCard(
                crew, now, actions, entering = entering, opening = opening,
                modifier = Modifier.fillMaxWidth()
                    .then(if (fill) Modifier.height(room) else Modifier.onSizeChanged { wrapPx = it.height }),
                fill = fill,
            )
            Spacer(Modifier.height(gap))
            Column(
                Modifier.fillMaxWidth().onSizeChanged { lowerPx = it.height },
                verticalArrangement = Arrangement.spacedBy(gap),
            ) {
                if (crew is StartCrew.FirstTime) {
                    crew.nearby?.let { NearbyCrewCard(it, actions) }
                } else {
                    val shown = flashes.filter { it.id != (crew as? StartCrew.FirstTime)?.flash?.id }
                    if (shown.isNotEmpty()) FlashListCard(shown, now, if (crew is StartCrew.NoCrew) 1 else 2, actions.onEnterFlash)
                }
                SoloRow(actions.onSolo, challenges, actions.onChallenges)
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(gap)) {
                    LinkCard(stringResource(R.string.hv3_records), Icons.Outlined.BarChart, "run-menu-records", actions.onRecords, Modifier.weight(1f))
                    LinkCard(stringResource(R.string.hv3_crew_rank), Icons.Outlined.EmojiEvents, "run-menu-leaderboard", actions.onRanking, Modifier.weight(1f))
                }
            }
        }
    }
}

// ── 위 큰 카드 ─────────────────────────────────────────────────────

/** 보라(크루) · 파랑(번개) 카드 — 점무늬 면, 아래 두께 */
@Composable
private fun StartCard(face: Color, edge: Color, modifier: Modifier, tag: String, content: @Composable ColumnScope.() -> Unit) {
    val shape = RoundedCornerShape(30.dp)
    Box(modifier.testTag(tag)) {
        Box(Modifier.matchParentSize().padding(top = 10.dp).clip(shape).background(edge))
        Column(
            Modifier.fillMaxSize().padding(bottom = 10.dp).clip(shape).background(face)
                .drawBehind {
                    val dot = Color.White.copy(alpha = 0.10f)
                    val step = 26.dp.toPx()
                    val r = 2.6.dp.toPx()
                    var y = step / 2
                    var row = 0
                    while (y < size.height) {
                        var x = if (row % 2 == 0) step / 2 else step
                        while (x < size.width) {
                            drawCircle(dot, r, Offset(x, y))
                            x += step
                        }
                        y += step / 2
                        row++
                    }
                }
                .padding(start = 20.dp, end = 20.dp, top = 18.dp, bottom = 18.dp),
            content = content,
        )
    }
}

@Composable
private fun StartCrewCard(
    crew: StartCrew,
    now: Long,
    actions: RunStartActions,
    entering: Long?,
    opening: Boolean,
    modifier: Modifier,
    fill: Boolean,
) {
    when (crew) {
        StartCrew.Loading -> StartCard(CrewV3.Violet, CrewV3.VioletDeep, modifier.heightIn(min = 220.dp), "run-start-crew-loading") {
            Box(Modifier.fillMaxWidth().weight(1f, fill = false).heightIn(min = 160.dp), contentAlignment = Alignment.Center) {
                RunSpinner(Modifier.size(34.dp))
            }
        }
        is StartCrew.Next -> NextRunCard(crew, actions, modifier, fill)
        is StartCrew.NoRoom -> NoRoomCard(crew, actions, modifier, fill)
        is StartCrew.NoCrew -> NoCrewCard(crew, actions, modifier, fill)
        is StartCrew.FirstTime -> FirstFlashCard(crew.flash, now, actions, modifier, fill, busy = entering != null || opening)
    }
}

/** 크루 머리 — 흰 네모 머리글자 · 크루 이름 · 오른쪽 칩 */
@Composable
private fun CrewHead(card: CrewCard, chip: String?) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier.size(30.dp).clip(RoundedCornerShape(9.dp)).background(Color.White),
            contentAlignment = Alignment.Center,
        ) { Text(card.name.take(1), style = v3Text(16.sp, CrewV3.emblem(card.bg), FontWeight.ExtraBold, 1.1f)) }
        Spacer(Modifier.width(10.dp))
        Text(
            card.name, style = v3Text(16.sp, Color.White.copy(alpha = 0.86f), FontWeight.SemiBold), maxLines = 1,
            overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
        )
        if (chip != null) WhiteChip(chip)
    }
}

@Composable
private fun WhiteChip(text: String) {
    Text(
        text, style = v3Text(14.sp, Color.White, FontWeight.Bold),
        modifier = Modifier.clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = 0.2f))
            .padding(horizontal = 12.dp, vertical = 5.dp),
    )
}

/** 큰 흰 버튼(카드 안 주 행동) — 글자는 카드 색 */
@Composable
private fun CardButton(text: String, ink: Color, onClick: () -> Unit, tag: String, enabled: Boolean = true) {
    Box(
        Modifier.fillMaxWidth().height(54.dp).clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = if (enabled) 1f else 0.6f))
            .feedbackClickable(role = Role.Button, enabled = enabled, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) { Text(text, style = v3Text(18.sp, ink, FontWeight.ExtraBold)) }
}

/** 트랙 장면 — 하늘빛 트랙 그림 위에 크루원 둘 · 스댕이 · 크루원 둘. 남는 높이를 채운다(너무 낮으면 그리지 않는다) */
@Composable
private fun CrewTrackBand(keys: List<String>, modifier: Modifier) {
    val label = stringResource(R.string.hv3_scene_cd)
    BoxWithConstraints(modifier.semantics { contentDescription = label }) {
        val h = maxHeight
        if (h < 40.dp) return@BoxWithConstraints
        // 넷 · 스댕이 · 틈이 폭 안에 들게(사람 넷 ≈ 폭의 60%, 스댕이 ≈ 25%)
        val dot = minOf(h * 0.46f, maxWidth * 0.15f).coerceIn(26.dp, 56.dp)
        val pup = minOf(h * 0.7f, maxWidth * 0.25f).coerceIn(34.dp, 90.dp)
        Box(Modifier.fillMaxSize().clip(RoundedCornerShape(22.dp))) {
            TrackFill(Modifier.fillMaxSize())
            Row(
                Modifier.align(Alignment.BottomCenter).padding(bottom = (h * 0.1f)),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                val k = (keys + listOf("a", "b", "c", "d")).take(4)
                PersonDot(k[0], dot, Modifier.offset(x = 10.dp))
                PersonDot(k[1], dot, Modifier.offset(x = 4.dp))
                PupFace(pup, ring = Color.White, ringWidth = 4.dp)
                Spacer(Modifier.width(18.dp))
                PersonDot(k[2], dot, Modifier.offset(x = (-4).dp))
                PersonDot(k[3], dot, Modifier.offset(x = (-10).dp))
            }
        }
    }
}

/** 이름 앞 둘 + 나머지 수 — "준호, 현우 외 2명" */
@Composable
private fun startNamesLine(names: List<String>, count: Int): String? {
    val shown = names.filter { it.isNotBlank() }
    val total = maxOf(count, shown.size)
    return when {
        shown.isEmpty() -> null
        shown.size == 1 && total <= 1 -> stringResource(R.string.hv3_faces_one, shown[0])
        shown.size == 1 -> stringResource(R.string.hv3_faces_one_more, shown[0], total - 1)
        total <= 2 -> stringResource(R.string.hv3_faces_two, shown[0], shown[1])
        else -> stringResource(R.string.hv3_faces_more, shown[0], shown[1], total - 2)
    }
}

@Composable
private fun ColumnScope.BandOrGap(fill: Boolean, keys: List<String>) {
    if (fill) {
        Spacer(Modifier.height(12.dp))
        CrewTrackBand(keys, Modifier.fillMaxWidth().weight(1f))
        Spacer(Modifier.height(12.dp))
    } else {
        // 제 높이로 놓일 때(작은 화면 · 큰 글씨)는 장면 없이 — 채울 빈 곳이 없다
        Spacer(Modifier.height(16.dp))
    }
}

/** start-01 — 내 크루의 다음 러닝 */
@Composable
private fun NextRunCard(state: StartCrew.Next, actions: RunStartActions, modifier: Modifier, fill: Boolean) {
    val room = state.room
    val remote = room.mode == RoomMode.REMOTE
    StartCard(CrewV3.Violet, CrewV3.VioletDeep, modifier, "run-menu-crew") {
        CrewHead(state.crew, stringResource(if (remote) R.string.crew3_mode_remote_short else R.string.crew3_mode_meet_short))
        Spacer(Modifier.height(8.dp))
        val title = if (!remote) room.course?.let { stringResource(R.string.crew3_course_value, it.name, courseKm(it.km)) } else null
        Text(
            title ?: room.name.ifBlank { stringResource(if (remote) R.string.crew3_mode_remote else R.string.crew3_mode_meet) },
            style = v3Text(22.sp, Color.White, FontWeight.ExtraBold, 1.25f), maxLines = 2, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.semantics { heading() }.testTag("run-start-room-title"),
        )
        if (room.planAtMs > 0) {
            Row(verticalAlignment = Alignment.Bottom) {
                Text(roomClock(room.planAtMs), style = v3Number(58.sp, Color.White), modifier = Modifier.alignByBaseline())
                Spacer(Modifier.width(10.dp))
                Text(
                    stringResource(R.string.hv3_starts_on, roomDay(room.planAtMs)),
                    style = v3Text(18.sp, Color.White.copy(alpha = 0.86f), FontWeight.SemiBold), modifier = Modifier.alignByBaseline(),
                )
            }
        }
        val place = room.meetPlace?.takeIf { !remote && it.isNotBlank() }
        if (place != null) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 2.dp)) {
                Icon(Icons.Rounded.Place, contentDescription = null, tint = Color.White.copy(alpha = 0.86f), modifier = Modifier.size(20.dp))
                Spacer(Modifier.width(6.dp))
                Text(place, style = v3Text(16.sp, Color.White.copy(alpha = 0.9f), FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        if (room.memberNames.isNotEmpty()) {
            Spacer(Modifier.height(12.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    room.memberNames.take(4).forEach { PersonDot(it, 36.dp) }
                }
                Spacer(Modifier.width(14.dp))
                startNamesLine(room.memberNames, room.members)?.let {
                    Text(it, style = v3Text(16.sp, Color.White, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        if (fill) BandOrGap(true, room.memberNames) else Spacer(Modifier.height(16.dp))
        CardButton(
            stringResource(if (room.mine) R.string.hv3_enter else R.string.hv3_join), CrewV3.Violet,
            { actions.onOpenRoom(state.crew.id, room.id, room.needsPreview()) }, "run-start-join",
        )
    }
}

/** start-02 — 크루는 있는데 예정된 러닝이 없다 */
@Composable
private fun NoRoomCard(state: StartCrew.NoRoom, actions: RunStartActions, modifier: Modifier, fill: Boolean) {
    val keys = (0 until state.crew.memberCount.coerceIn(0, 5)).map { "${state.crew.id}-$it" }
    StartCard(CrewV3.Violet, CrewV3.VioletDeep, modifier, "run-menu-crew") {
        CrewHead(state.crew, null)
        Spacer(Modifier.height(12.dp))
        Text(
            stringResource(if (state.failed) R.string.hv3_rooms_failed else R.string.hv3_no_room),
            style = v3Text(22.sp, Color.White, FontWeight.ExtraBold, 1.25f),
            modifier = Modifier.semantics { heading() }.testTag(if (state.failed) "run-start-rooms-failed" else "run-start-no-room"),
        )
        // 오늘 크루 러닝을 이미 달렸다 — 아래 버튼이 흐린 까닭 한 줄
        if (state.doneToday) {
            Spacer(Modifier.height(6.dp))
            Text(
                stringResource(R.string.crew_entry_done_today), style = v3Text(15.sp, Color.White.copy(alpha = 0.86f), FontWeight.SemiBold),
                modifier = Modifier.testTag("run-start-done-today"),
            )
        }
        if (keys.isNotEmpty()) {
            Spacer(Modifier.height(14.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) { keys.forEach { PersonDot(it, 36.dp) } }
                Spacer(Modifier.width(14.dp))
                Text(
                    stringResource(R.string.crew3_members_n, state.crew.memberCount), style = v3Text(16.sp, Color.White, FontWeight.Bold),
                    maxLines = 1,
                )
            }
        }
        BandOrGap(fill, keys)
        CardButton(
            // 오늘 이미 했어도 다른 날 만나는 러닝은 열 수 있다(오늘 출발하는 랜선은 서버가 까닭과 함께 막는다)
            stringResource(R.string.crew3_open_title), CrewV3.Violet, { actions.onOpenCrewRun(state.crew.id) }, "run-start-open-crew-run",
        )
    }
}

/** start-03 — 크루가 없다: 근처 모집 중 크루 셋 */
@Composable
private fun NoCrewCard(state: StartCrew.NoCrew, actions: RunStartActions, modifier: Modifier, fill: Boolean) {
    StartCard(CrewV3.Violet, CrewV3.VioletDeep, modifier, "run-menu-crew") {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.hv3_nearby_crew), style = v3Text(15.sp, Color.White.copy(alpha = 0.86f), FontWeight.SemiBold))
                Text(
                    stringResource(R.string.hv3_find_title), style = v3Text(22.sp, Color.White, FontWeight.ExtraBold, 1.25f),
                    modifier = Modifier.semantics { heading() },
                )
            }
            PupFace(70.dp, ring = Color.White, ringWidth = 4.dp)
        }
        if (state.nearby.isNotEmpty()) {
            Spacer(Modifier.height(14.dp))
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(Color.White.copy(alpha = 0.14f))
                    .padding(horizontal = 16.dp, vertical = 4.dp),
            ) {
                state.nearby.take(3).forEachIndexed { i, card ->
                    if (i > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(Color.White.copy(alpha = 0.18f)))
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 60.dp).clip(RoundedCornerShape(14.dp))
                            .feedbackClickable(role = Role.Button) { actions.onOpenCrew(card.id) }.testTag("run-start-crew-${card.id}"),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(Modifier.size(42.dp).clip(RoundedCornerShape(12.dp)).background(Color.White), contentAlignment = Alignment.Center) {
                            Text(card.name.take(1), style = v3Text(19.sp, CrewV3.emblem(card.bg), FontWeight.ExtraBold, 1.1f))
                        }
                        Spacer(Modifier.width(14.dp))
                        Column(Modifier.weight(1f)) {
                            Text(card.name, style = v3Text(17.sp, Color.White, FontWeight.ExtraBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(
                                listOf(card.area.takeIf { it.isNotBlank() }, stringResource(R.string.crew3_members_n, card.memberCount)).joinShown(),
                                style = v3Text(14.sp, Color.White.copy(alpha = 0.8f)), maxLines = 1, overflow = TextOverflow.Ellipsis,
                            )
                        }
                        if (card.recruiting && !card.full) WhiteChip(stringResource(R.string.crew3_recruiting))
                    }
                }
            }
        }
        BandOrGap(fill, emptyList())
        CardButton(stringResource(R.string.hv3_find_crew), CrewV3.Violet, actions.onFindCrew, "run-start-find-crew")
    }
}

/** start-04 — 처음 온 사람: 곧 출발하는 번개러닝(파란 카드) */
@Composable
private fun FirstFlashCard(flash: Post?, now: Long, actions: RunStartActions, modifier: Modifier, fill: Boolean, busy: Boolean) {
    StartCard(StartBlue, StartBlueDeep, modifier, "run-start-flash") {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Bolt, contentDescription = null, tint = Color(0xFFFFD24A), modifier = Modifier.size(20.dp))
                    Spacer(Modifier.width(4.dp))
                    Text(stringResource(R.string.hv3_flash_soon), style = v3Text(15.sp, Color.White.copy(alpha = 0.88f), FontWeight.SemiBold))
                }
                Spacer(Modifier.height(4.dp))
                Text(
                    flash?.title ?: stringResource(R.string.hv3_flash_none), style = v3Text(22.sp, Color.White, FontWeight.ExtraBold, 1.25f),
                    maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.semantics { heading() },
                )
            }
            PupFace(70.dp, ring = Color.White, ringWidth = 4.dp)
        }
        if (flash != null) {
            val clock = com.stepup.android.ui.screens.community.clockLeft(flash.meetAt - now)
            Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.padding(top = 2.dp)) {
                Text(
                    clock ?: com.stepup.android.ui.screens.home.whenText(flash.meetAt),
                    style = v3Number(if (clock != null) 58.sp else 32.sp, Color.White), modifier = Modifier.alignByBaseline(),
                )
                if (clock != null) {
                    Spacer(Modifier.width(10.dp))
                    Text(stringResource(R.string.hv3_to_go), style = v3Text(18.sp, Color.White.copy(alpha = 0.86f), FontWeight.SemiBold),
                        modifier = Modifier.alignByBaseline())
                }
            }
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                val faces = flashFaces(flash)
                Row(horizontalArrangement = Arrangement.spacedBy((-8).dp)) {
                    faces.take(3).forEach { PersonDot(it, 38.dp, border = Color(0xFF8B6CFF), borderWidth = 2.dp) }
                }
                Spacer(Modifier.width(16.dp))
                Text(
                    stringResource(R.string.hv3_people, flash.joinedCount, flash.capacity.coerceAtLeast(flash.joinedCount)),
                    style = v3Text(17.sp, Color.White, FontWeight.Bold),
                )
            }
        }
        BandOrGap(fill, flash?.let { flashFaces(it) }.orEmpty())
        if (flash != null) {
            CardButton(stringResource(R.string.hv3_enter), StartBlue, { actions.onEnterFlash(flash) }, "run-start-enter-flash", enabled = !busy)
        } else {
            CardButton(stringResource(R.string.tv3_open_flash), StartBlue, actions.onOpenFlash, "run-start-open-flash", enabled = !busy)
        }
    }
}

/** 인원 수만 아는 번개의 얼굴 열쇠 — 연 사람 이름부터 */
private fun flashFaces(post: Post): List<String> =
    (0 until post.joinedCount.coerceAtLeast(1)).map { if (it == 0) post.author else "${post.id}-$it" }

// ── 아래 묶음 ──────────────────────────────────────────────────────

@Composable
private fun WhiteCard(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(24.dp)
    Column(modifier.fillMaxWidth().clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface), content = content)
}

/** 열린 번개러닝(start-01 ~ 03 아래) — 머리 · 개수 · 방 줄(앞 [max] 개) */
@Composable
private fun FlashListCard(flashes: List<Post>, now: Long, max: Int, onEnter: (Post) -> Unit) {
    val c = StepUpUi.colors
    WhiteCard(Modifier.testTag("run-start-flashes")) {
        Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 12.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.hv3_flash_list), style = v3Text(16.sp, c.label, FontWeight.ExtraBold), modifier = Modifier.weight(1f))
            Text(stringResource(R.string.hv3_count, flashes.size), style = v3Text(16.sp, c.secondaryLabel, FontWeight.SemiBold))
        }
        Box(Modifier.padding(horizontal = 20.dp).fillMaxWidth().height(1.dp).background(c.separator))
        flashes.take(max).forEachIndexed { i, post ->
            if (i > 0) Box(Modifier.padding(horizontal = 20.dp).fillMaxWidth().height(1.dp).background(c.separator))
            FlashRow(post, now) { onEnter(post) }
        }
    }
}

@Composable
private fun FlashRow(post: Post, now: Long, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val clock = com.stepup.android.ui.screens.community.clockLeft(post.meetAt - now)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp).feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 8.dp).testTag("run-start-flash-${post.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(44.dp).clip(RoundedCornerShape(13.dp)).background(StartBlue), contentAlignment = Alignment.Center) {
            Icon(Icons.Rounded.Bolt, contentDescription = null, tint = Color.White, modifier = Modifier.size(24.dp))
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(post.title, style = v3Text(16.sp, c.label, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                stringResource(R.string.hv3_people, post.joinedCount, post.capacity.coerceAtLeast(post.joinedCount)),
                style = v3Text(14.sp, c.secondaryLabel),
            )
        }
        Spacer(Modifier.width(8.dp))
        Column(horizontalAlignment = Alignment.End) {
            Text(clock ?: com.stepup.android.ui.screens.home.whenText(post.meetAt), style = v3Number(19.sp, c.accentText), maxLines = 1)
            if (clock != null) Text(stringResource(R.string.hv3_to_go), style = v3Text(13.sp, c.secondaryLabel))
        }
    }
}

/** 근처 크루 한 줄(start-04 아래) — 머리 "근처 크루 · 크루 찾기 ›" */
@Composable
private fun NearbyCrewCard(card: CrewCard, actions: RunStartActions) {
    val c = StepUpUi.colors
    WhiteCard(Modifier.testTag("run-start-nearby")) {
        Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 12.dp, top = 6.dp, bottom = 2.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.hv3_nearby_crew), style = v3Text(17.sp, c.label, FontWeight.ExtraBold), modifier = Modifier.weight(1f))
            Row(
                Modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp)).feedbackClickable(role = Role.Button, onClick = actions.onFindCrew)
                    .padding(horizontal = 8.dp).testTag("run-start-find-crew"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(stringResource(R.string.hv3_find_crew), style = v3Text(15.sp, c.secondaryLabel, FontWeight.SemiBold))
                Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = c.tertiaryLabel, modifier = Modifier.size(20.dp))
            }
        }
        Box(Modifier.padding(horizontal = 20.dp).fillMaxWidth().height(1.dp).background(c.separator))
        Row(
            Modifier.fillMaxWidth().heightIn(min = 68.dp).feedbackClickable(role = Role.Button) { actions.onOpenCrew(card.id) }
                .padding(horizontal = 20.dp, vertical = 8.dp).testTag("run-start-crew-${card.id}"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            CrewEmblem(card.name.take(1), CrewV3.emblem(card.bg), 44.dp)
            Spacer(Modifier.width(16.dp))
            Column(Modifier.weight(1f)) {
                Text(card.name, style = v3Text(17.sp, c.label, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(
                    listOf(card.area.takeIf { it.isNotBlank() }, stringResource(R.string.crew3_members_n, card.memberCount)).joinShown(),
                    style = v3Text(14.sp, c.secondaryLabel), maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
            }
            if (card.recruiting && !card.full) {
                Text(stringResource(R.string.crew3_recruiting), style = v3Text(15.sp, crewV3Ink().violetText, FontWeight.Bold))
            }
        }
    }
}

/** 혼자 러닝 한 줄 — 누르면 지금의 혼자 러닝 흐름(권한 안내 → 출발 전 확인) */
@Composable
private fun SoloRow(
    onClick: () -> Unit,
    challenges: com.stepup.android.domain.ChallengeWeek? = null,
    onChallenges: (String?) -> Unit = {},
) {
    // 2026-12-09 테스터 "혼자 러닝 버튼도 작다" — 줄을 키우고(58 → 76) 아이콘 · 글자도 크게, 끝 화살표는 파란 원
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(24.dp)
    // 챌린지 줄(2026-12-11 시안 01 · 05)은 혼자 러닝과 한 카드 — 혼자 러닝 기록만 세므로
    Column(Modifier.fillMaxWidth().clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface)) {
        SoloRowTop(onClick)
        if (challenges != null && challenges.challenges.isNotEmpty()) {
            com.stepup.android.ui.screens.challenge.ChallengeStartLine(challenges, onChallenges)
        }
    }
}

@Composable
private fun SoloRowTop(onClick: () -> Unit) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 76.dp)
            .feedbackClickable(role = Role.Button, onClick = onClick).padding(start = 16.dp, end = 12.dp, top = 10.dp, bottom = 10.dp)
            .testTag("run-menu-free"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(48.dp).clip(RoundedCornerShape(14.dp)).background(c.primary.copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center,
        ) { Icon(Icons.AutoMirrored.Filled.DirectionsRun, contentDescription = null, tint = c.accentText, modifier = Modifier.size(28.dp)) }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.hv3_solo), style = v3Text(20.sp, c.label, FontWeight.ExtraBold), maxLines = 1)
            Text(stringResource(R.string.hv3_solo_sub), style = v3Text(14.sp, c.secondaryLabel), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(8.dp))
        com.stepup.android.ui.components.ArrowCircle(circle = c.primary, arrow = c.onPrimary, size = 40.dp)
    }
}

/** 내 기록 · 크루 순위 — 반 칸씩 */
@Composable
private fun LinkCard(title: String, icon: ImageVector, tag: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(22.dp)
    Row(
        modifier.heightIn(min = 54.dp).clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface)
            .feedbackClickable(role = Role.Button, onClick = onClick).padding(start = 18.dp, end = 12.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, tint = c.accentText, modifier = Modifier.size(22.dp))
        Spacer(Modifier.width(10.dp))
        Text(title, style = v3Text(16.sp, c.label, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = c.tertiaryLabel, modifier = Modifier.size(20.dp))
    }
}

/**
 * 트랙 그림(사람 없는 아래쪽 — 하늘빛 트랙 · 풀숲, 어두운 테마는 밤 풀밭)을 칸 비율대로 잘라 채운다(늘이지 않는다).
 * 러닝 시작의 크루 장면 · 크루 순위 장면이 쓴다.
 */
@Composable
internal fun TrackFill(modifier: Modifier) {
    val dark = crewV3Ink().dark
    val image = androidx.compose.ui.graphics.ImageBitmap.imageResource(if (dark) R.drawable.home_pup_night else R.drawable.home_pup_track)
    androidx.compose.foundation.Canvas(modifier) {
        // 그림 아래 1230 px 부터(스댕이 발 아래) 안에서 칸 비율에 맞게 가운데를 고른다
        val top = 1230.coerceAtMost(image.height - 1)
        val regionH = image.height - top
        val aspect = (size.width / size.height.coerceAtLeast(1f)).coerceAtLeast(0.01f)
        var srcW = (regionH * aspect).toInt()
        var srcH = regionH
        if (srcW > image.width) {
            srcW = image.width
            srcH = (image.width / aspect).toInt().coerceIn(1, image.height)
        }
        val x = (image.width - srcW) / 2
        val y = if (srcH <= regionH) top + (regionH - srcH) / 2 else (image.height - srcH).coerceAtLeast(0)
        drawImage(
            image, srcOffset = androidx.compose.ui.unit.IntOffset(x, y), srcSize = androidx.compose.ui.unit.IntSize(srcW.coerceAtLeast(1), srcH),
            dstSize = androidx.compose.ui.unit.IntSize(size.width.toInt().coerceAtLeast(1), size.height.toInt().coerceAtLeast(1)),
        )
    }
}
