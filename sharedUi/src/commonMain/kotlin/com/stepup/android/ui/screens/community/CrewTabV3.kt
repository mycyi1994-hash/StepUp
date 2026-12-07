package com.stepup.android.ui.screens.community

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.data.repo.CrewSyncState
import com.stepup.android.domain.CrewCard
import com.stepup.android.domain.CrewRole
import com.stepup.android.domain.CrewRooms
import com.stepup.android.domain.CrewRules
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunSpinner
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.components.rememberCurrentLocation
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.community.crew.CrewListViewModel
import com.stepup.android.ui.screens.walk.CrewChoice
import com.stepup.android.ui.screens.walk.CrewChoiceSheet
import com.stepup.android.ui.screens.walk.CrewEmblem
import com.stepup.android.ui.screens.walk.CrewNoRooms
import com.stepup.android.ui.screens.walk.CrewUpcomingRooms
import com.stepup.android.ui.screens.walk.CrewV3
import com.stepup.android.ui.screens.walk.CrewV3Card
import com.stepup.android.ui.screens.walk.FaceStack
import com.stepup.android.ui.screens.walk.PersonDot
import com.stepup.android.ui.screens.walk.PupFace
import com.stepup.android.ui.screens.walk.TrackScene
import com.stepup.android.ui.screens.walk.crewV3Ink
import com.stepup.android.ui.screens.walk.faceStackWidth
import com.stepup.android.ui.screens.walk.needsPreview
import com.stepup.android.ui.screens.walk.v3Text
import kotlinx.coroutines.delay

/*
 * 함께 뛰기 › 크루 탭(2026-12-01 시안 crew-01 · crew-07 · meet-19).
 *
 * - 크루가 없으면 크루 찾기(crew-01): 스댕이 띠 · 범위 칩(내 동네 근처 · 전국 · 모집 중) · 크루 줄 → "크루 만들기".
 * - 크루가 있으면 내 크루(crew-07): 크루 머리(오른쪽 "다른 크루 찾기") · 예정 러닝(첫 방은 큰 카드) → "크루 달리기 열기".
 *   크루가 여럿이면 크루 머리의 ⌄ 로 고른다. "다른 크루 찾기"는 같은 탭에서 크루 찾기로 바뀐다(위 "내 크루"로 돌아온다).
 *
 * 크루 색은 서버의 크루 바탕 번호(image_bg)를 크루 색으로 읽는다. "주로 모이는 곳 · 이번 주 몇 번" 같은 서버에 없는 값은 두지 않는다.
 */

/** 크루 탭의 범위 칩 — 내 동네 근처(반경) · 전국 · 모집 중(켜고 끄기) */
private const val NEAR_RADIUS_KM = 5

/**
 * 함께 뛰기 탭의 "크루" 칸 — 부르는 쪽은 아래 다섯 길만 잇는다(데이터는 이 안에서 저장소로 읽는다).
 *
 * @param onOpenCrew 크루 찾기 목록의 크루 — 가입 전이면 크루 보기(CrewRoutes.detail), 내 크루면 크루 홈
 * @param onOpenCrewHome 내 크루 머리 — 크루 홈(openCrewHome)
 * @param onCreateCrew 크루 만들기(CrewRoutes.draft(CREATE))
 * @param onOpenRun 크루 달리기 열기(Routes.crewRoomNew(crewId))
 * @param onOpenRoom 예정 러닝의 방 — preview 면 방 화면(CrewRoutes.room), 아니면 대기실(Routes.room). `navController.openCrewRoom` 를 그대로 넘기면 된다
 */
@Composable
internal fun CrewTabV3(
    onOpenCrew: (crewId: String) -> Unit,
    onOpenCrewHome: (crewId: String) -> Unit,
    onCreateCrew: () -> Unit,
    onOpenRun: (crewId: String) -> Unit,
    onOpenRoom: (crewId: String, partyId: Long, preview: Boolean) -> Unit,
    modifier: Modifier = Modifier,
    viewModel: CrewListViewModel = viewModel(factory = CrewListViewModel.Factory),
) {
    val all by viewModel.cards.collectAsStateWithLifecycle()
    val visible by viewModel.visible.collectAsStateWithLifecycle()
    val sync by viewModel.sync.collectAsStateWithLifecycle()
    val radius by viewModel.radius.collectAsStateWithLifecycle()
    val region by viewModel.region.collectAsStateWithLifecycle()
    val hereName by viewModel.hereName.collectAsStateWithLifecycle()
    val here = rememberCurrentLocation()
    LaunchedEffect(here) { viewModel.setHere(here) }
    androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
        viewModel.refreshOnResume()
        onPauseOrDispose {}
    }
    val mine = all.filter { it.role == CrewRole.MEMBER || it.role == CrewRole.OWNER }
    // 함께 뛰기 머리의 찾기 칸(같은 뷰모델의 search) — 글자가 있으면 내 크루까지 이름 · 동네 · 소개로 거른 찾기 목록을 보인다
    val search by viewModel.search.collectAsStateWithLifecycle()
    val searching = search.isNotBlank()
    var picked by rememberSaveable { mutableStateOf<String?>(null) }
    var finding by rememberSaveable { mutableStateOf(false) }
    var recruitingOnly by rememberSaveable { mutableStateOf(false) }
    var choosing by rememberSaveable { mutableStateOf(false) }
    val crew = mine.firstOrNull { it.id == picked } ?: mine.firstOrNull()

    // 내 크루의 예정 러닝 — 보이는 동안 10초마다 다시 읽는다(인원이 바뀐다)
    var rooms by remember(crew?.id) { mutableStateOf<CrewRooms?>(null) }
    var roomsFailed by remember(crew?.id) { mutableStateOf(false) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(crew?.id, finding) {
        val id = crew?.id ?: return@LaunchedEffect
        if (finding) return@LaunchedEffect
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                when (val result = AppServices.crewRepository.rooms(id)) {
                    is ServerResult.Ok -> { rooms = result.value; roomsFailed = false }
                    else -> if (rooms == null) roomsFailed = true
                }
                delay(10_000)
            }
        }
    }

    val loading = all.isEmpty() && (sync == CrewSyncState.Loading || sync == CrewSyncState.Idle)
    // "다른 크루 찾기"에서 시스템 뒤로 — 탭을 떠나지 않고 내 크루로 돌아온다(찾기 칸에 글자가 있으면 바깥이 찾기를 닫는다)
    com.stepup.android.ui.components.SystemBackHandler(enabled = finding && crew != null && !searching) { finding = false }
    if (crew != null && !finding && !searching) {
        CrewTabMine(
            crew = crew, multi = mine.size > 1, rooms = rooms, roomsFailed = roomsFailed,
            onHome = { onOpenCrewHome(crew.id) },
            onChoose = { choosing = true },
            onFind = { finding = true },
            onOpenRun = { onOpenRun(crew.id) },
            onOpenRoom = { room -> onOpenRoom(crew.id, room.id, room.needsPreview()) },
            modifier = modifier,
        )
    } else {
        // 찾는 중이면 내 크루도 함께(누르면 크루 홈) — 아니면 가입 전 크루만
        val list = visible.filter { searching || it.role == CrewRole.VISITOR || it.role == CrewRole.PENDING }
            .filter { !recruitingOnly || (it.recruiting && !it.full) }
        CrewTabFind(
            crews = list, loading = loading, failed = sync is CrewSyncState.Failed && all.isEmpty(),
            area = region?.name ?: hereName, near = radius != CrewRules.NATIONWIDE, recruitingOnly = recruitingOnly,
            onNear = { viewModel.apply(NEAR_RADIUS_KM) },
            onNationwide = { viewModel.apply(CrewRules.NATIONWIDE) },
            onRecruiting = { recruitingOnly = !recruitingOnly },
            onOpen = onOpenCrew,
            onCreate = onCreateCrew,
            onMine = if (crew != null && !searching) ({ finding = false }) else null,
            onRetry = viewModel::refresh,
            modifier = modifier,
        )
    }
    if (choosing) {
        CrewChoiceSheet(
            crews = mine.map { CrewChoice(it.id, it.name, it.name.take(1), it.memberCount, it.bg) },
            selected = crew?.id.orEmpty(),
            onPick = { picked = it; choosing = false },
            onDismiss = { choosing = false },
        )
    }
}

// ── 내 크루(crew-07) ────────────────────────────────────────────────

@Composable
internal fun CrewTabMine(
    crew: CrewCard,
    multi: Boolean,
    rooms: CrewRooms?,
    roomsFailed: Boolean,
    onHome: () -> Unit,
    onChoose: () -> Unit,
    onFind: () -> Unit,
    onOpenRun: () -> Unit,
    onOpenRoom: (com.stepup.android.domain.CrewRoom) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = crewV3Ink()
    val done = rooms?.doneToday == true
    Column(modifier.fillMaxSize().testTag("crew3-tab-mine")) {
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
            Row(Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                Row(
                    Modifier.weight(1f).clip(RoundedCornerShape(16.dp)).feedbackClickable(role = Role.Button, onClick = onHome)
                        .testTag("crew3-tab-home"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    CrewEmblem(crew.name.take(1), CrewV3.emblem(crew.bg), 52.dp)
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f, fill = false)) {
                        Text(crew.name, style = v3Text(20.sp, ink.label, FontWeight.ExtraBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(stringResource(Res.string.crew3_members_n, crew.memberCount), style = v3Text(15.sp, ink.sub))
                    }
                }
                if (multi) {
                    Box(
                        Modifier.size(44.dp).clip(CircleShape).feedbackClickable(role = Role.Button, onClick = onChoose)
                            .testTag("crew3-tab-choose"),
                        contentAlignment = Alignment.Center,
                    ) { Icon(Icons.Filled.ExpandMore, stringResource(Res.string.crew3_crew_pick_title), tint = ink.sub, modifier = Modifier.size(24.dp)) }
                }
                Text(
                    stringResource(Res.string.crew3_find_other), style = v3Text(16.sp, ink.violetText, FontWeight.ExtraBold),
                    modifier = Modifier.clip(RoundedCornerShape(12.dp)).feedbackClickable(role = Role.Button, onClick = onFind)
                        .padding(horizontal = 6.dp, vertical = 10.dp).testTag("crew3-tab-find"),
                )
            }
            when {
                rooms == null && !roomsFailed -> Box(Modifier.fillMaxWidth().padding(top = 80.dp), contentAlignment = Alignment.Center) {
                    RunSpinner(Modifier.size(36.dp))
                }
                rooms == null -> Text(stringResource(Res.string.crew5_rooms_failed), style = v3Text(16.sp, ink.sub), modifier = Modifier.padding(top = 24.dp))
                com.stepup.android.ui.screens.walk.upcomingRooms(rooms.rooms).isEmpty() -> CrewNoRooms()
                else -> CrewUpcomingRooms(rooms.rooms, crew.point, onOpenRoom)
            }
            if (done) {
                Text(stringResource(Res.string.crew5_rooms_done_today), style = v3Text(14.sp, ink.sub), modifier = Modifier.padding(top = 12.dp, start = 4.dp))
            }
            Spacer(Modifier.height(12.dp))
        }
        Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 12.dp)) {
            PrimaryButton(
                // 오늘 이미 했어도 다른 날 만나는 러닝은 열 수 있다(오늘 출발하는 랜선은 서버가 까닭과 함께 막는다)
                stringResource(Res.string.crew3_open_title), onOpenRun,
                modifier = Modifier.fillMaxWidth().testTag("crew3-tab-open-run"),
            )
        }
    }
}

// ── 크루 찾기(crew-01) ──────────────────────────────────────────────

@Composable
internal fun CrewTabFind(
    crews: List<CrewCard>,
    loading: Boolean,
    failed: Boolean,
    area: String?,
    near: Boolean,
    recruitingOnly: Boolean,
    onNear: () -> Unit,
    onNationwide: () -> Unit,
    onRecruiting: () -> Unit,
    onOpen: (String) -> Unit,
    onCreate: () -> Unit,
    onMine: (() -> Unit)?,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = crewV3Ink()
    Column(modifier.fillMaxSize().testTag("crew3-tab-find")) {
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
            if (onMine != null) {
                Row(Modifier.fillMaxWidth().padding(top = 6.dp), horizontalArrangement = Arrangement.End) {
                    Text(
                        stringResource(Res.string.crew3_my_crew), style = v3Text(16.sp, ink.violetText, FontWeight.ExtraBold),
                        modifier = Modifier.clip(RoundedCornerShape(12.dp)).feedbackClickable(role = Role.Button, onClick = onMine)
                            .padding(horizontal = 6.dp, vertical = 10.dp).testTag("crew3-tab-mine-back"),
                    )
                }
            } else {
                Spacer(Modifier.height(14.dp))
            }
            FindBanner()
            Spacer(Modifier.height(14.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilterChip(
                    stringResource(Res.string.crew3_near, area ?: stringResource(Res.string.crew3_here)), near, onNear, "crew3-filter-near",
                    lead = { Icon(Icons.Rounded.Place, contentDescription = null, tint = if (near) Color.White else ink.label, modifier = Modifier.size(18.dp)) },
                )
                FilterChip(stringResource(Res.string.crew3_nationwide), !near, onNationwide, "crew3-filter-nation")
                FilterChip(stringResource(Res.string.crew3_recruiting), recruitingOnly, onRecruiting, "crew3-filter-recruiting")
            }
            Spacer(Modifier.height(14.dp))
            when {
                loading -> Box(Modifier.fillMaxWidth().padding(top = 48.dp), contentAlignment = Alignment.Center) { RunSpinner(Modifier.size(36.dp)) }
                failed -> CrewV3Card(onClick = onRetry) {
                    Text(stringResource(Res.string.crew3_find_failed), style = v3Text(17.sp, ink.label, FontWeight.Bold), modifier = Modifier.padding(22.dp))
                }
                crews.isEmpty() -> CrewV3Card(Modifier.testTag("crew3-find-empty")) {
                    Text(stringResource(if (near) Res.string.crew3_find_empty_near else Res.string.crew3_find_empty), style = v3Text(17.sp, ink.label, FontWeight.Bold),
                        modifier = Modifier.padding(22.dp))
                }
                else -> CrewV3Card {
                    crews.forEachIndexed { i, card ->
                        if (i > 0) Box(Modifier.padding(horizontal = 20.dp).fillMaxWidth().height(1.dp).background(ink.line))
                        CrewFindRow(card) { onOpen(card.id) }
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
        }
        Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 12.dp)) {
            PrimaryButton(stringResource(Res.string.crew3_make), onCreate, modifier = Modifier.fillMaxWidth().testTag("crew3-tab-create"))
        }
    }
}

/** 크루 찾기 띠 — 트랙 그림 위 한 줄과 스댕이 · 크루원 얼굴 */
@Composable
private fun FindBanner() {
    val ink = crewV3Ink()
    Box(Modifier.fillMaxWidth().height(176.dp).clip(RoundedCornerShape(24.dp))) {
        TrackScene(Modifier.fillMaxSize())
        Text(
            stringResource(Res.string.crew3_find_banner), style = v3Text(23.sp, Color(0xFF10192C), FontWeight.ExtraBold, 1.35f),
            modifier = Modifier.padding(start = 22.dp, top = 20.dp),
        )
        Row(Modifier.align(Alignment.BottomEnd).padding(end = 6.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            PersonDot("a", 50.dp, Modifier.offset(x = 14.dp))
            PersonDot("b", 50.dp, Modifier.offset(x = 8.dp))
            PupFace(86.dp, ring = Color.White, ringWidth = 4.dp)
            PersonDot("c", 50.dp, Modifier.offset(x = (-8).dp))
        }
        if (ink.dark) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.05f)))
    }
}

@Composable
private fun FilterChip(label: String, on: Boolean, onClick: () -> Unit, tag: String, lead: (@Composable () -> Unit)? = null) {
    val ink = crewV3Ink()
    val shape = RoundedCornerShape(50)
    Row(
        Modifier.heightIn(min = 44.dp).clip(shape).background(if (on) (if (ink.dark) ink.violet else Color(0xFF10192C)) else ink.card)
            .border(1.dp, if (on) Color.Transparent else ink.line, shape)
            .feedbackClickable(role = Role.Checkbox, onClick = onClick).semantics { selected = on }
            .padding(horizontal = 16.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (lead != null) {
            lead()
            Spacer(Modifier.width(6.dp))
        }
        Text(label, style = v3Text(15.sp, if (on) Color.White else ink.label, FontWeight.Bold), maxLines = 1)
    }
}

/** 크루 한 줄 — 크루 색 첫 글자 · 이름 · 모집 중 · 동네 · 크루원 · 이번 주 거리 · 얼굴 */
@Composable
private fun CrewFindRow(card: CrewCard, onClick: () -> Unit) {
    val ink = crewV3Ink()
    Row(
        Modifier.fillMaxWidth().heightIn(min = 96.dp).feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 14.dp).testTag("crew-card-${card.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CrewEmblem(card.name.take(1), CrewV3.emblem(card.bg), 56.dp)
        Spacer(Modifier.width(16.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(card.name, style = v3Text(18.sp, ink.label, FontWeight.ExtraBold), maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false))
                if (card.recruiting && !card.full) {
                    Spacer(Modifier.width(8.dp))
                    Text(stringResource(Res.string.crew3_recruiting), style = v3Text(12.sp, ink.violetText, FontWeight.Bold),
                        modifier = Modifier.clip(RoundedCornerShape(50)).background(ink.violetSoft).padding(horizontal = 9.dp, vertical = 3.dp))
                }
                if (card.role == CrewRole.PENDING) {
                    Spacer(Modifier.width(8.dp))
                    Text(stringResource(Res.string.crew3_applied), style = v3Text(12.sp, ink.sub, FontWeight.Bold),
                        modifier = Modifier.clip(RoundedCornerShape(50)).background(ink.line).padding(horizontal = 9.dp, vertical = 3.dp))
                }
            }
            Spacer(Modifier.height(4.dp))
            Text(
                listOf(
                    card.area.takeIf { it.isNotBlank() },
                    stringResource(Res.string.crew3_members_n, card.memberCount),
                    if (card.weekKm >= 0.1) stringResource(Res.string.crew3_week_km, CrewRules.km(card.weekKm)) else null,
                ).joinShown(),
                style = v3Text(14.sp, ink.sub), maxLines = 2, overflow = TextOverflow.Ellipsis,
            )
        }
        Spacer(Modifier.width(8.dp))
        Column(horizontalAlignment = Alignment.End) {
            val faces = (0 until card.memberCount.coerceAtMost(3)).map { "${card.id}-$it" }
            FaceStack(faces, 28.dp, Modifier.width(faceStackWidth(faces.size, 28.dp)), max = 3)
            Spacer(Modifier.height(6.dp))
            Text(card.memberCount.toString(), style = v3Text(13.sp, ink.sub, FontWeight.Bold))
        }
    }
}
