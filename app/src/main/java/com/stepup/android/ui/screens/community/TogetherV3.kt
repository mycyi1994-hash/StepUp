package com.stepup.android.ui.screens.community

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.data.repo.BoardSyncState
import com.stepup.android.domain.Post
import com.stepup.android.domain.UrgentQuestPhase
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.guide.GuideTour
import com.stepup.android.ui.guide.guideTarget
import kotlinx.coroutines.delay
import java.util.UUID

/*
 * 함께 뛰기 리디자인(2026-12-01, docs/redesign/together-2026-12-01) — 위 탭 셋(번개러닝 · 크루 · 커뮤니티)과 번개러닝 목록.
 *
 *   머리: 큰 제목 "함께 뛰기" + 오른쪽 찾기 원(누르면 그 자리에 찾기 칸 — 번개러닝 · 크루 · 이야기를 이름 · 글로 거른다).
 *   번개러닝(flash-01): 가장 먼저 출발하는 방을 파란 카드로(남은 시간 · 연 사람 · 인원 · 흰 "들어가기"), 그 아래 다른 방 목록,
 *   맨 아래 주 버튼 "번개러닝 열기" — 입력 없이 방을 연다(서버 0132 flash_open_quick, 없으면 예전 번개 글쓰기).
 *   찬 방을 누르면 들어가지 않고 아래에 한 줄 알림(flash-04).
 */

/** 함께 뛰기 위 탭 — 번개러닝 · 크루 · 커뮤니티 · 채팅(2026-12-02) */
internal const val TOGETHER_TAB_FLASH = 0
internal const val TOGETHER_TAB_CREW = 1
internal const val TOGETHER_TAB_COMMUNITY = 2
internal const val TOGETHER_TAB_CHAT = 3

/** 사람 얼굴 대신 쓰는 색 동그라미(사진은 서버에 없다) — 이름(또는 순서)으로 고른다 */
private val FaceColors = listOf(
    Color(0xFFCFE0FF), Color(0xFFFFDCC2), Color(0xFFCDEFD9), Color(0xFFE6D9FF), Color(0xFFFFEDB3), Color(0xFFFFD3DD),
)

internal fun faceColor(key: String): Color = FaceColors[Math.floorMod(key.hashCode(), FaceColors.size)]

/** 머리 — 큰 제목과 찾기 원. 찾는 중이면 그 자리에 찾기 칸과 닫기 */
@Composable
internal fun TogetherHeaderV3(
    searching: Boolean,
    query: String,
    onQuery: (String) -> Unit,
    onSearch: () -> Unit,
    onCloseSearch: () -> Unit,
) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(start = StepUpUi.TitleGutter, end = 14.dp, top = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (!searching) {
            Text(
                stringResource(R.string.community_together),
                style = StepUpUi.type.largeTitle.copy(fontSize = 30.sp), color = c.label,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            HeaderCircle(Icons.Filled.Search, stringResource(R.string.tv3_search), onSearch, Modifier.testTag("together-search"))
        } else {
            val focus = remember { FocusRequester() }
            LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
            val shape = RoundedCornerShape(24.dp)
            Row(
                Modifier.weight(1f).heightIn(min = 48.dp).clip(shape).background(c.fill).stepUpRim(shape, RimKind.Control)
                    .padding(horizontal = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(Icons.Filled.Search, null, tint = c.secondaryLabel, modifier = Modifier.size(20.dp))
                Spacer(Modifier.width(10.dp))
                Box(Modifier.weight(1f)) {
                    if (query.isEmpty()) {
                        Text(stringResource(R.string.tv3_search_hint), style = StepUpUi.type.body, color = c.tertiaryLabel, maxLines = 1)
                    }
                    BasicTextField(
                        value = query,
                        onValueChange = { onQuery(it.replace('\n', ' ').take(40)) },
                        singleLine = true,
                        textStyle = StepUpUi.type.body.copy(color = c.label),
                        cursorBrush = SolidColor(c.primary),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                        modifier = Modifier.fillMaxWidth().focusRequester(focus).testTag("together-search-field"),
                    )
                }
            }
            Spacer(Modifier.width(8.dp))
            HeaderCircle(Icons.Filled.Close, stringResource(R.string.tv3_search_close), onCloseSearch, Modifier.testTag("together-search-close"))
        }
    }
}

/** 머리의 회색 원 버튼(52) */
@Composable
private fun HeaderCircle(icon: androidx.compose.ui.graphics.vector.ImageVector, label: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Box(
        modifier.size(52.dp).clip(CircleShape).background(c.fill).stepUpRim(CircleShape, RimKind.Control)
            .pressable(onClick = onClick).semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, null, tint = c.label, modifier = Modifier.size(24.dp))
    }
}

/**
 * 위 탭 넷 — 글자 탭(고른 탭은 굵게 · 아래 굵은 줄), 아래 화면 폭 구분선.
 * [chatUnread] 가 있으면 "채팅" 옆에 빨간 수(채팅 탭을 보는 동안은 목록 줄이 수를 보이므로 두지 않는다).
 * 좁은 화면 · 큰 글씨에서는 탭 줄을 옆으로 넘겨 본다.
 */
@Composable
internal fun TogetherTabsV3(selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier, chatUnread: Int = 0) {
    val c = StepUpUi.colors
    val items = listOf(
        stringResource(R.string.tv3_tab_flash),
        stringResource(R.string.tv3_tab_crew),
        stringResource(R.string.tv3_tab_community),
        stringResource(R.string.tv3_tab_chat),
    )
    // 예전 세그먼트의 꼬리표를 그대로 둔다(모집 중 칸이 번개러닝 칸이 됐다) — 화면 검사 · 안내가 같은 칸을 집는다
    val tags = listOf("community-tab-meetups", "community-tab-crews", "community-tab-stories", "community-tab-chat")
    Column(modifier.fillMaxWidth()) {
        Row(
            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = StepUpUi.TitleGutter),
            horizontalArrangement = Arrangement.spacedBy(24.dp),
        ) {
            items.forEachIndexed { i, label ->
                val on = i == selected
                val badge = if (i == TOGETHER_TAB_CHAT && !on && chatUnread > 0) chatUnread else 0
                val unreadLabel = if (badge > 0) pluralStringResource(R.plurals.tv3_tab_chat_unread, badge, badge) else null
                Box(
                    Modifier.heightIn(min = 48.dp).pressable(cue = com.stepup.android.ui.experience.FeedbackCue.Select, role = Role.Tab) {
                        if (!on) onSelect(i)
                    }.semantics {
                        this.selected = on
                        if (unreadLabel != null) stateDescription = unreadLabel
                    }.testTag(tags[i]),
                    contentAlignment = Alignment.BottomCenter,
                ) {
                    Row(verticalAlignment = Alignment.Top) {
                        Text(
                            label,
                            style = StepUpUi.type.section.copy(fontSize = 19.sp, fontWeight = if (on) FontWeight.ExtraBold else FontWeight.SemiBold),
                            color = if (on) c.label else c.secondaryLabel, maxLines = 1,
                            modifier = Modifier.padding(bottom = 11.dp).drawBehind {
                                if (on) {
                                    val h = 3.dp.toPx()
                                    drawRoundRect(
                                        c.label, topLeft = Offset(0f, size.height + 11.dp.toPx() - h),
                                        size = androidx.compose.ui.geometry.Size(size.width, h),
                                        cornerRadius = androidx.compose.ui.geometry.CornerRadius(h / 2, h / 2),
                                    )
                                }
                            },
                        )
                        if (badge > 0) {
                            com.stepup.android.ui.screens.community.chat.ChatCountBadge(
                                badge, Modifier.padding(start = 3.dp).offset(y = (-6).dp).clearAndSetSemantics { }
                                    .testTag("community-tab-chat-unread"),
                                size = 22.dp,
                            )
                        }
                    }
                }
            }
        }
        Box(Modifier.fillMaxWidth().height(1.dp).background(c.separator))
    }
}

/** 겹친 얼굴 동그라미 — 많아도 [max] 개까지 */
@Composable
internal fun FaceStack(keys: List<String>, modifier: Modifier = Modifier, size: Dp = 30.dp, max: Int = 4, ring: Color = StepUpUi.colors.card) {
    val shown = keys.take(max)
    if (shown.isEmpty()) return
    Box(modifier.width(size + (size * 0.62f) * (shown.size - 1)).height(size)) {
        shown.forEachIndexed { i, key ->
            Box(
                Modifier.offset(x = size * 0.62f * i).size(size).clip(CircleShape).background(ring).padding(2.dp)
                    .clip(CircleShape).background(faceColor(key)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Filled.Person, null, tint = Color.White, modifier = Modifier.size(size * 0.62f))
            }
        }
    }
}

/** 인원 수만 아는 방의 얼굴 열쇠 — 연 사람 이름부터 */
private fun facesOf(post: Post): List<String> =
    (0 until post.joinedCount.coerceAtLeast(1)).map { if (it == 0) post.author else "${post.id}-$it" }

/** 남은 시간 "07:42"(한 시간 안) — 넘으면 null */
internal fun clockLeft(leftMs: Long): String? {
    if (leftMs >= 60 * 60_000L) return null
    val sec = (leftMs.coerceAtLeast(0L) + 999) / 1000
    return "%02d:%02d".format(java.util.Locale.ROOT, sec / 60, sec % 60)
}

/**
 * 번개러닝 칸(flash-01 · flash-04) — 파란 첫 카드 · 다른 방 목록 · 아래 "번개러닝 열기".
 * 방을 누르면(파란 카드의 "들어가기"도) 참가한 뒤 그 번개의 대기실로 — 찬 방이면 한 줄 알림만.
 */
@Composable
internal fun FlashRunsTab(
    viewModel: CommunityViewModel,
    query: String,
    onOpenLobby: (Long) -> Unit,
    onCompose: () -> Unit,
    onAllFlashes: () -> Unit,
) {
    val posts by viewModel.boardPosts.collectAsStateWithLifecycle()
    val sync by viewModel.boardSync.collectAsStateWithLifecycle()
    androidx.lifecycle.compose.LifecycleResumeEffect(viewModel) {
        viewModel.refreshTogetherOnResume()
        onPauseOrDispose { }
    }
    val now by produceState(System.currentTimeMillis()) {
        while (true) { value = System.currentTimeMillis(); delay(1_000) }
    }
    val flashes = remember(posts, now / 30_000, query) {
        TogetherList.flashes(posts, System.currentTimeMillis()).filter { post ->
            query.isBlank() || post.title.contains(query, ignoreCase = true) || post.author.contains(query, ignoreCase = true)
        }
    }
    var fullOf by remember { mutableStateOf<String?>(null) }
    var entering by remember { mutableStateOf<Long?>(null) }
    // "번개러닝 열기" 요청 번호 — 답을 잃고 다시 눌러도 같은 방(열리면 새 번호)
    var request by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
    var opening by remember { mutableStateOf(false) }
    // 바로 여는 번개의 제목 — 이 폰의 언어로 된 기본 제목 가운데 하나(서버가 한국어로 짓지 않게)
    val flashTitles = androidx.compose.ui.res.stringArrayResource(R.array.flash_title_templates)
    val enter: (Post) -> Unit = { post ->
        if (entering == null) {
            if (post.isFull && !post.joined && !post.mine) {
                fullOf = post.author
            } else {
                entering = post.id
                viewModel.enterFlash(post.id) { result ->
                    entering = null
                    when (result) {
                        FlashEnter.ENTER -> onOpenLobby(post.id)
                        FlashEnter.FULL -> fullOf = post.author
                        FlashEnter.FAILED -> Unit
                    }
                }
            }
        }
    }
    BoardNoticeToast(viewModel)
    // 긴급 퀘스트(0146) — 서버가 이 사람에게 열었고 지금 퀘스트가 있을 때만 맨 위에. 모집 중이고 참여 전이면 아래 주 버튼이 "참여하기"
    val quest = rememberUrgentQuest()
    val (joining, joinQuest) = rememberQuestJoin()
    val wantsJoin = questWantsJoin(quest, now)
    val questDetail = rememberSaveable { mutableStateOf(false) }
    FlashRunsBody(
        urgent = quest?.let { q -> { UrgentQuestSection(q, now, onJoinRequest = joinQuest, detailState = questDetail) } },
        questJoin = if (wantsJoin) joinQuest else null,
        questJoined = quest?.takeIf { q ->
            q.isJoined && (q.phase(now) == UrgentQuestPhase.RECRUIT || q.phase(now) == UrgentQuestPhase.LAST_MINUTE)
        }?.let { q -> { QuestJoinedBar(q, onClick = { questDetail.value = true }) } },
        questBusy = quest?.stillMine(now, com.stepup.android.data.repo.UrgentQuestStore.ranLocally(quest.id)) == true,
        questJoining = joining,
        flashes = flashes,
        now = now,
        sync = sync,
        onRetry = viewModel::refreshBoard,
        onEnter = enter,
        entering = entering,
        onAllFlashes = onAllFlashes,
        opening = opening,
        onOpen = {
            if (!opening) {
                opening = true
                viewModel.openFlashQuick(
                    request,
                    flashTitles.randomOrNull(),
                    onOpened = { postId ->
                        opening = false
                        request = UUID.randomUUID().toString()
                        onOpenLobby(postId)
                    },
                    onFallback = { opening = false; onCompose() },
                    onFailed = { opening = false },
                )
            }
        },
        fullOf = fullOf,
        onFullShown = { fullOf = null },
    )
}

/** 번개러닝 칸의 모습 — 상태 없이 그린다(화면 검사도 이것을 그린다) */
@Composable
internal fun FlashRunsBody(
    flashes: List<Post>,
    now: Long,
    sync: BoardSyncState,
    onRetry: () -> Unit,
    onEnter: (Post) -> Unit,
    entering: Long?,
    onAllFlashes: () -> Unit,
    opening: Boolean,
    onOpen: () -> Unit,
    fullOf: String?,
    onFullShown: () -> Unit,
    /** 긴급 퀘스트 묶음(맨 위) — 없으면 null */
    urgent: (@Composable () -> Unit)? = null,
    /** 모집 중인 긴급 퀘스트에 아직 참여하지 않았다 — 아래 주 버튼이 "참여하기" */
    questJoin: (() -> Unit)? = null,
    questJoining: Boolean = false,
    /** 모집 중인 긴급 퀘스트에 참여했다 — 아래 주 버튼 자리에 "참여했어요" 줄 */
    questJoined: (@Composable () -> Unit)? = null,
    /** 참여한 긴급 퀘스트가 아직 끝나지 않았다 — 번개를 열 수 없으니(서버 0147) "번개러닝 열기"를 두지 않는다 */
    questBusy: Boolean = false,
) {
    val hero = flashes.firstOrNull { it.meetAt > now } ?: flashes.firstOrNull()
    val rest = flashes.filter { it.id != hero?.id }
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            LazyColumn(
                Modifier.fillMaxWidth().weight(1f).testTag("community-meetups"),
                contentPadding = PaddingValues(start = StepUpUi.Gutter, end = StepUpUi.Gutter, top = 18.dp, bottom = 12.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                if (urgent != null) {
                    item(key = "urgent") { urgent() }
                }
                if (sync != BoardSyncState.Ready && flashes.isEmpty()) {
                    item(key = "sync") { BoardSyncCard(sync, onRetry = onRetry, compact = true) }
                }
                if (hero != null) {
                    item(key = "hero-${hero.id}") { FlashHeroCard(hero, now, onEnter = { onEnter(hero) }, busy = entering == hero.id) }
                } else if (sync == BoardSyncState.Ready && urgent == null) {
                    // 긴급 퀘스트가 떠 있으면 "열린 번개러닝이 없어요"는 두지 않는다(2026-12-14 사용자)
                    item(key = "empty") { FlashEmptyCard() }
                }
                if (rest.isNotEmpty()) {
                    item(key = "rest") { FlashRoomList(rest, now, onEnter) }
                }
                item(key = "all") {
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp)).pressable(onClick = onAllFlashes)
                            .padding(horizontal = 6.dp).testTag("community-all-meetups"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.Center,
                    ) {
                        Text(stringResource(R.string.tv3_all_flashes), style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp),
                            color = StepUpUi.colors.secondaryLabel)
                        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = StepUpUi.colors.tertiaryLabel, modifier = Modifier.size(18.dp))
                    }
                }
            }
            if (questJoined != null) {
                Box(Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter).padding(top = 6.dp, bottom = 12.dp)) { questJoined() }
            } else if (questJoin != null) {
                PrimaryButton(
                    stringResource(R.string.uq_join), onClick = questJoin,
                    state = if (questJoining) ButtonState.Loading else ButtonState.Idle,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter).padding(top = 6.dp, bottom = 12.dp)
                        .testTag("urgent-join"),
                )
            } else if (!questBusy) PrimaryButton(
                stringResource(R.string.tv3_open_flash), onClick = onOpen,
                state = if (opening) ButtonState.Loading else ButtonState.Idle,
                modifier = Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter).padding(top = 6.dp, bottom = 12.dp)
                    .testTag("together-create").guideTarget(GuideTour.Targets.COMMUNITY_WRITE),
            )
        }
        FlashFullToast(fullOf, onFullShown, Modifier.align(Alignment.BottomCenter).padding(bottom = 86.dp))
    }
}

/** 파란 첫 카드(flash-01 위) — 곧 출발 · 제목 · 남은 시간 · 얼굴 · 인원 · 흰 "들어가기" */
@Composable
private fun FlashHeroCard(post: Post, now: Long, onEnter: () -> Unit, busy: Boolean) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(28.dp)
    val left = post.meetAt - now
    // 움직임(2026-12-11 시안 2-B + C) — 바탕색이 파랑과 보라 사이를 오가고 빛방울이 떠오른다, 버튼 아래 길을 참가자 색 동그라미가 달린다
    val on = com.stepup.android.ui.components.ambientOn()
    val hue = com.stepup.android.ui.components.ambientBreath(on, 6_000, "flash-hue")
    val clock = com.stepup.android.ui.components.ambientClock(on, FlashCycleMs, "flash-cycle")
    val base = c.primary
    val faces = facesOf(post)
    Column(
        Modifier.fillMaxWidth().clip(shape)
            .drawBehind {
                drawRect(androidx.compose.ui.graphics.lerp(base, FlashViolet, hue.value))
                if (on) drawFlashBokeh(clock.value)
            }
            .stepUpRim(shape, RimKind.Primary)
            .drawBehind { drawFlashStripes() }
            .padding(start = 22.dp, end = 22.dp, top = 22.dp, bottom = 12.dp)
            .testTag("together-flash-hero"),
    ) {
        Box(Modifier.fillMaxWidth()) {
            Icon(
                Icons.Rounded.Bolt, null, tint = Color.White.copy(alpha = .14f),
                modifier = Modifier.align(Alignment.TopEnd).offset(x = 18.dp, y = (-6).dp).size(150.dp),
            )
            Column(Modifier.fillMaxWidth()) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Bolt, null, tint = Color(0xFFFFC83D), modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(4.dp))
                    Text(
                        stringResource(if (left > 0) R.string.tv3_soon else R.string.tv3_started),
                        style = StepUpUi.type.rowSubtitle.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold),
                        color = Color.White.copy(alpha = .85f),
                    )
                }
                Text(
                    post.title, style = StepUpUi.type.section.copy(fontSize = 23.sp), color = Color.White,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp),
                )
                Row(Modifier.fillMaxWidth().padding(top = 10.dp), verticalAlignment = Alignment.Bottom) {
                    Row(Modifier.weight(1f), verticalAlignment = Alignment.Bottom) {
                        if (left > 0) {
                            val clock = clockLeft(left)
                            Text(
                                clock ?: com.stepup.android.ui.screens.home.whenText(post.meetAt),
                                style = if (clock != null) StepUpUi.type.numberPoster.copy(fontSize = 68.sp)
                                else StepUpUi.type.section.copy(fontSize = 28.sp),
                                color = Color.White, maxLines = 1, modifier = Modifier.alignByBaseline().testTag("together-flash-hero-left"),
                            )
                            if (clock != null) {
                                Spacer(Modifier.width(8.dp))
                                Text(stringResource(R.string.tv3_to_go), style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp),
                                    color = Color.White.copy(alpha = .9f), maxLines = 1, softWrap = false, modifier = Modifier.alignByBaseline())
                            }
                        }
                    }
                    Column(horizontalAlignment = Alignment.End, modifier = Modifier.padding(bottom = 6.dp)) {
                        HueFaceStack(faces, base, hue)
                        Text(
                            if (post.capacity > 0) stringResource(R.string.tv3_people_hero, post.joinedCount, post.capacity)
                            else stringResource(R.string.d26_room_count, post.joinedCount, post.joinedCount),
                            style = StepUpUi.type.rowTitle.copy(fontSize = 16.sp), color = Color.White.copy(alpha = .9f),
                            modifier = Modifier.padding(top = 6.dp).testTag("together-flash-count"),
                        )
                    }
                }
            }
        }
        Spacer(Modifier.height(18.dp))
        val pill = CircleShape
        Row(
            Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(pill).background(Color.White)
                .pressable(enabled = !busy, onClick = onEnter).testTag("together-flash-enter-${post.id}"),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
        ) {
            if (busy) {
                com.stepup.android.ui.components.StepUpSpinner(Modifier.size(22.dp), color = Color(0xFF1C3FAF))
            } else {
                Text(stringResource(R.string.tv3_enter), style = StepUpUi.type.button.copy(fontSize = 18.sp, fontWeight = FontWeight.ExtraBold),
                    color = Color(0xFF1C3FAF))
                Spacer(Modifier.width(10.dp))
                Icon(Icons.AutoMirrored.Rounded.ArrowForward, null, tint = Color(0xFF1C3FAF), modifier = Modifier.size(22.dp))
            }
        }
        // 함께 달리는 길 — 점선 길 위를 참가한 사람 색(얼굴 동그라미와 같은 색) 동그라미가 달린다(넷까지). 꺼져 있으면 제자리
        val runnerColors = faces.take(4).map { faceColor(it) }
        androidx.compose.foundation.Canvas(
            Modifier.fillMaxWidth().padding(top = 6.dp).height(26.dp).testTag("together-flash-lane"),
        ) { drawFlashLane(runnerColors, if (on) clock.value else null, 22.dp.toPx()) }
    }
}

/** 번개 카드가 보라로 갈 때의 끝 색 */
private val FlashViolet = Color(0xFF5A55F0)

/** 빛방울 · 달리는 동그라미의 한 바퀴(이 안에서 각자 정수 번 돈다 — 바퀴가 끝날 때 튀지 않게) */
private const val FlashCycleMs = 24_000

/** 얼굴 동그라미 — 테두리 색이 바탕을 따라 바뀐다(이것만 다시 그린다) */
@Composable
private fun HueFaceStack(faces: List<String>, base: Color, hue: androidx.compose.runtime.State<Float>) {
    FaceStack(faces, size = 34.dp, ring = androidx.compose.ui.graphics.lerp(base, FlashViolet, hue.value))
}

/** 아래에서 떠오르는 빛방울 여섯 — (가로 자리, 지름 dp, 한 바퀴에 오르는 번 수, 시작 몫) */
private val FlashBokeh = listOf(
    floatArrayOf(.10f, 26f, 6f, 0f), floatArrayOf(.30f, 14f, 5f, .2f), floatArrayOf(.52f, 34f, 4f, .1f),
    floatArrayOf(.70f, 18f, 7f, .5f), floatArrayOf(.86f, 28f, 6f, .3f), floatArrayOf(.42f, 10f, 8f, .65f),
)

private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawFlashBokeh(t: Float) {
    FlashBokeh.forEach { (x, d, laps, start) ->
        val p = (t * laps + start) % 1f
        val r = d.dp.toPx() / 2f * (.6f + .5f * p)
        val y = size.height * (1.05f - 1.1f * p)
        val a = .22f * kotlin.math.sin(Math.PI * p).toFloat()
        drawCircle(Color.White.copy(alpha = a), r, Offset(size.width * x, y))
    }
}

/** 달리는 사람마다 한 바퀴에 지나가는 번 수 · 시작 몫 */
private val FlashRunnerPace = listOf(7f to 0f, 6f to .3f, 5f to .55f, 8f to .15f)

/** 버튼 아래 길 — 점선 곡선 하나와 동그라미. [t] 가 null 이면 동그라미는 고르게 선다. [bleed] 만큼 카드 끝까지 넘친다 */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawFlashLane(colors: List<Color>, t: Float?, bleed: Float) {
    val w = size.width
    val h = size.height
    val path = androidx.compose.ui.graphics.Path().apply {
        moveTo(-bleed, h * .62f)
        cubicTo(w * .22f, h * .05f, w * .55f, h * .98f, w + bleed, h * .25f)
    }
    drawPath(
        path, Color.White.copy(alpha = .4f),
        style = androidx.compose.ui.graphics.drawscope.Stroke(
            width = 2.dp.toPx(),
            pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 8.dp.toPx())),
        ),
    )
    val measure = androidx.compose.ui.graphics.PathMeasure().apply { setPath(path, false) }
    val len = measure.length
    val r = 7.dp.toPx()
    colors.forEachIndexed { i, color ->
        val p = if (t == null) (i + 1f) / (colors.size + 1f) else FlashRunnerPace[i].let { (laps, start) -> (t * laps + start) % 1f }
        val at = measure.getPosition(len * p)
        drawCircle(Color.White, r + 1.5.dp.toPx(), at)
        drawCircle(color, r, at)
    }
}

/** 파란 면의 옅은 빗금 */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawFlashStripes() {
    val gap = 34.dp.toPx()
    val w = 12.dp.toPx()
    var x = -size.height
    while (x < size.width + size.height) {
        drawLine(Color.White.copy(alpha = .06f), Offset(x, size.height), Offset(x + size.height * .55f, 0f), strokeWidth = w)
        x += gap
    }
}

/** 열린 번개러닝이 없을 때 — 스댕이 그림 위 한 줄(번개러닝 칸 · 모든 번개러닝 목록) */
@Composable
internal fun FlashEmptyCard() {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(28.dp)
    val dark = com.stepup.android.ui.theme.StepUpColors.dark
    Box(
        Modifier.fillMaxWidth().height(300.dp).clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface).testTag("together-flash-empty"),
    ) {
        androidx.compose.foundation.Image(
            androidx.compose.ui.res.painterResource(if (dark) R.drawable.home_pup_night else R.drawable.home_pup_track), null,
            Modifier.fillMaxSize(), contentScale = androidx.compose.ui.layout.ContentScale.Crop,
            alignment = androidx.compose.ui.BiasAlignment(0f, .25f),
        )
        Text(
            stringResource(R.string.tv3_flash_none), style = StepUpUi.type.section.copy(fontSize = 19.sp),
            color = if (dark) Color.White else Color(0xFF10192C),
            modifier = Modifier.align(Alignment.TopCenter).padding(top = 22.dp, start = 20.dp, end = 20.dp)
                .clip(RoundedCornerShape(50)).background(if (dark) Color(0x99000000) else Color(0xCCFFFFFF))
                .padding(horizontal = 16.dp, vertical = 8.dp),
        )
    }
}

/** 다른 방 목록(흰 카드 안 줄) — 남은 분 · 제목 · 얼굴 · 인원 */
@Composable
private fun FlashRoomList(rooms: List<Post>, now: Long, onEnter: (Post) -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(24.dp)
    Column(Modifier.fillMaxWidth().clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface)) {
        rooms.forEachIndexed { i, post ->
            if (i > 0) Box(Modifier.fillMaxWidth().padding(horizontal = 18.dp).height(1.dp).background(c.separator))
            FlashRoomRow(post, now, onClick = { onEnter(post) })
        }
    }
}

@Composable
private fun FlashRoomRow(post: Post, now: Long, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val minutes = ((post.meetAt - now) / 60_000L).coerceAtLeast(0L)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 92.dp).pressable(onClick = onClick).padding(horizontal = 22.dp, vertical = 14.dp)
            .testTag("together-flash-${post.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.width(86.dp)) {
            when {
                post.meetAt <= now -> Text(stringResource(R.string.tv3_started), style = StepUpUi.type.rowTitle, color = c.accentText)
                minutes < 60 -> {
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text("$minutes", style = StepUpUi.type.numberRow.copy(fontSize = 34.sp), color = c.label, modifier = Modifier.alignByBaseline())
                        Text(
                            stringResource(R.string.tv3_min_unit),
                            style = StepUpUi.type.rowTitle.copy(fontSize = 20.sp, fontWeight = FontWeight.Medium), color = c.label,
                            modifier = Modifier.padding(start = 2.dp).alignByBaseline(),
                        )
                    }
                    Text(stringResource(R.string.tv3_to_go), style = StepUpUi.type.caption.copy(fontWeight = FontWeight.SemiBold), color = c.accentText)
                }
                else -> {
                    Text(com.stepup.android.ui.screens.home.whenText(post.meetAt), style = StepUpUi.type.rowTitle, color = c.label, maxLines = 2)
                }
            }
        }
        Text(
            post.title, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label, maxLines = 2,
            overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f).padding(horizontal = 8.dp),
        )
        Column(horizontalAlignment = Alignment.End) {
            FaceStack(facesOf(post), size = 30.dp)
            Text(
                stringResource(R.string.tv3_people, post.joinedCount, post.capacity.coerceAtLeast(post.joinedCount)),
                style = StepUpUi.type.rowSubtitle.copy(fontSize = 15.sp), color = c.secondaryLabel, modifier = Modifier.padding(top = 6.dp),
            )
        }
    }
}

/** 찬 방 알림(flash-04) — 아래에서 잠깐 떠 있다 사라진다 */
@Composable
internal fun FlashFullToast(author: String?, onShown: () -> Unit, modifier: Modifier = Modifier) {
    var shown by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(author) {
        if (author != null) {
            shown = author
            delay(2_600)
            onShown()
        } else {
            delay(220)
        }
    }
    AnimatedVisibility(author != null, modifier = modifier, enter = fadeIn(), exit = fadeOut()) {
        val name = shown ?: author.orEmpty()
        val shape = RoundedCornerShape(22.dp)
        Row(
            Modifier.padding(horizontal = StepUpUi.Gutter).widthIn(max = 520.dp).fillMaxWidth().clip(shape).background(Color(0xFF1B2540))
                .padding(horizontal = 14.dp, vertical = 14.dp).testTag("together-flash-full"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                Modifier.size(38.dp).clip(CircleShape).background(Color.White).padding(2.dp).clip(CircleShape).background(faceColor(name)),
                contentAlignment = Alignment.Center,
            ) { Icon(Icons.Filled.Person, null, tint = Color.White, modifier = Modifier.size(24.dp)) }
            Spacer(Modifier.width(14.dp))
            Text(stringResource(R.string.tv3_flash_full, name), style = StepUpUi.type.rowTitle.copy(fontWeight = FontWeight.SemiBold),
                color = Color.White, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
    }
}
