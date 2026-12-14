package com.stepup.android.shots

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.activity.ComponentActivity
import com.stepup.android.data.repo.BoardSyncState
import com.stepup.android.data.repo.PartyMember
import com.stepup.android.data.repo.PartyPhase
import com.stepup.android.data.repo.PartyProblem
import com.stepup.android.data.repo.PartyState
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.Post
import com.stepup.android.domain.PostCategory
import com.stepup.android.domain.RoomMode
import com.stepup.android.domain.StoryOrigin
import com.stepup.android.domain.StoryRange
import com.stepup.android.domain.StoryRun
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.screens.community.FlashLobbyV3
import com.stepup.android.ui.screens.community.FlashRunsBody
import com.stepup.android.ui.screens.community.TOGETHER_TAB_CHAT
import com.stepup.android.ui.screens.community.TOGETHER_TAB_COMMUNITY
import com.stepup.android.ui.screens.community.TOGETHER_TAB_FLASH
import com.stepup.android.ui.screens.community.TogetherHeaderV3
import com.stepup.android.ui.screens.community.TogetherTabsV3
import com.stepup.android.ui.screens.community.stories.StoryFeedCard
import com.stepup.android.ui.screens.community.stories.StoryFeedHead
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.LocalDate
import java.util.TimeZone

/**
 * 함께 뛰기 리디자인(2026-12-01) — 번개러닝 목록 · 찬 방 알림 · 번개 대기실 · 방에서 나옴 · 커뮤니티 피드 · 채팅 탭(2026-12-02)을 상태 없는 화면으로 찍는다.
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/V3_*.png(시안 docs/redesign/together-2026-12-01 의 flash-0N · community-01 과 맞대어 본다).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class TogetherV3ShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val now = System.currentTimeMillis()

    @Before fun setUp() {
        Shots.require()
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Seoul"))
    }

    private fun flash(id: Long, author: String, minutes: Long, joined: Int, cap: Int = 10, seconds: Long = 0) = Post(
        id = id, category = PostCategory.FLASH, crewId = "", author = author, title = "${author}님의 번개러닝", body = "",
        createdAt = now - 600_000, likes = 0, liked = false, commentCount = 0, mine = false, place = "", distanceKm = 0.0,
        meetAt = now + minutes * 60_000 + seconds * 1000, capacity = cap, joinedCount = joined, joined = false, remote = true,
    )

    private val flashes = listOf(
        flash(1, "소라", 7, 4, seconds = 42),
        flash(2, "준호", 13, 2),
        flash(3, "지연", 18, 3),
        flash(4, "현우", 21, 5),
    )

    @Composable
    private fun TogetherFrame(tab: Int, chatUnread: Int = 0, body: @Composable () -> Unit) {
        Column(Modifier.fillMaxSize()) {
            TogetherHeaderV3(searching = false, query = "", onQuery = {}, onSearch = {}, onCloseSearch = {})
            TogetherTabsV3(selected = tab, onSelect = {}, modifier = Modifier.padding(top = 6.dp), chatUnread = chatUnread)
            Box(Modifier.fillMaxWidth().weight(1f)) { body() }
        }
    }

    private fun flashList(name: String, full: String?, list: List<Post> = flashes, dark: Boolean = false) {
        compose.shot(name, dark, ShotSizes[0]) {
            TogetherFrame(TOGETHER_TAB_FLASH) {
                FlashRunsBody(
                    flashes = list, now = now, sync = BoardSyncState.Ready, onRetry = {}, onEnter = {}, entering = null,
                    onAllFlashes = {}, opening = false, onOpen = {}, fullOf = full, onFullShown = {},
                )
            }
        }
    }

    @Test fun v3_01_flashList() = flashList("V3_01_번개러닝목록", null)

    @Test fun v3_01_flashListDark() = flashList("V3_01_번개러닝목록", null, dark = true)

    @Test fun v3_01b_flashEmpty() = flashList("V3_01b_번개러닝없음", null, emptyList())

    @Test fun v3_04_flashFull() = flashList("V3_04_찬방", "소라")

    private fun member(id: String, name: String, ready: Boolean, me: Boolean = false, host: Boolean = false, goal: Int? = null, at: GeoPoint? = null) =
        PartyMember(id = id, name = name, ready = ready, isMe = me, isHost = host, point = at, goalKm = goal)

    private val lobby = PartyState(
        phase = PartyPhase.LOBBY, partyId = 9L, flashPostId = 1L, crewName = "소라님의 번개러닝",
        members = listOf(
            member("u-sora", "소라", ready = true, host = true, goal = 5, at = GeoPoint(37.55, 126.90)),
            member("u-me", "도윤", ready = false, me = true, goal = 5, at = GeoPoint(37.95, 127.05)),
            member("u-jy", "지연", ready = true, goal = 10, at = GeoPoint(36.35, 127.35)),
            member("u-hw", "현우", ready = false, goal = 5, at = GeoPoint(35.85, 128.65)),
            member("u-ms", "민수", ready = true, goal = 7, at = GeoPoint(35.15, 129.10)),
            member("u-yj", "유진", ready = false, at = GeoPoint(35.10, 126.88)),
        ),
        roomMode = RoomMode.REMOTE, planAtLocal = now + 7 * 60_000 + 42_000, roomCreatedAt = now - 9 * 60_000,
        capacity = 10, autoStart = true,
    )

    private fun lobbyShot(name: String, state: PartyState, dark: Boolean = false) {
        compose.shot(name, dark, ShotSizes[0]) {
            FlashLobbyV3(
                party = state, hostName = "소라", planFallback = 0L, here = null, onBack = {}, onShare = {}, onReady = {},
                onCancelReady = {}, onStart = {}, onGoal = {}, onRetry = {}, onReconnect = {}, onLeave = {}, onOtherFlashes = {},
                fixedNow = now,
            )
        }
    }

    @Test fun v3_02_lobby() = lobbyShot("V3_02_번개대기실", lobby)

    @Test fun v3_02_lobbyDark() = lobbyShot("V3_02_번개대기실", lobby, dark = true)

    @Test fun v3_02b_lobbyReady() = lobbyShot(
        "V3_02b_번개대기실_준비함",
        lobby.copy(members = lobby.members.map { if (it.isMe) it.copy(ready = true) else it }),
    )

    @Test fun v3_02c_lobbyNarrow() {
        compose.shot("V3_02c_번개대기실", false, ShotSizes[1]) {
            FlashLobbyV3(
                party = lobby, hostName = "소라", planFallback = 0L, here = null, onBack = {}, onShare = {}, onReady = {},
                onCancelReady = {}, onStart = {}, onGoal = {}, onRetry = {}, onReconnect = {}, onLeave = {}, onOtherFlashes = {},
                fixedNow = now,
            )
        }
    }

    @Test fun v3_03_kicked() = lobbyShot(
        "V3_03_방에서나옴",
        lobby.copy(partyId = null, members = emptyList(), problem = PartyProblem.REMOVED, readyTimeout = true),
    )

    private fun story(id: Long, author: String, title: String, place: String, minutesAgo: Long, likes: Int, comments: Int, run: StoryRun?) = Post(
        id = id, category = PostCategory.FREE, crewId = "", author = author, authorId = "a-$author", title = title, body = "",
        createdAt = now - minutesAgo * 60_000, likes = likes, liked = false, commentCount = comments, mine = false, place = place,
        distanceKm = 0.0, meetAt = 0, capacity = 0, joinedCount = 0, joined = false, lat = 37.5267, lng = 126.9238, run = run,
    )

    private val route = (0..40).map { i ->
        val t = i / 40.0
        GeoPoint(37.5280 + 0.004 * kotlin.math.sin(t * Math.PI * 2), 126.9100 + 0.03 * t)
    } + (0..40).map { i ->
        val t = i / 40.0
        GeoPoint(37.5285 - 0.002 * kotlin.math.sin(t * Math.PI), 126.9400 - 0.03 * t)
    }

    @Test fun v3_05_feed() = feed(false)

    @Test fun v3_05_feedDark() = feed(true)

    private fun feed(dark: Boolean) {
        val run = StoryRun(1, now - 3 * 3_600_000, now - 2 * 3_600_000, 7020, 2650, LocalDate.now(), route)
        val posts = listOf(
            story(301, "소라", "퇴근하고 랜선으로 7km! 다들 수고했어요", "여의도 한강공원", 120, 24, 5, run),
            story(302, "준호", "한강 새벽런, 바람이 시원했어요", "마포대교", 300, 12, 2, run.copy(id = 2, endedAt = now - 5 * 3_600_000)),
        )
        run {
            compose.shot("V3_05_커뮤니티", dark, ShotSizes[0]) {
                TogetherFrame(TOGETHER_TAB_COMMUNITY) {
                    Column(Modifier.fillMaxSize()) {
                        LazyColumn(Modifier.fillMaxWidth().weight(1f), contentPadding = PaddingValues(horizontal = 16.dp)) {
                            item {
                                StoryFeedHead(StoryOrigin(GeoPoint(37.55, 126.91), "마포구", manual = true), StoryRange.KM1, com.stepup.android.domain.StorySort.LATEST, {}, {}, {}, {})
                            }
                            items(posts, key = { it.id }) { post ->
                                StoryFeedCard(
                                    post, com.stepup.android.domain.StoryPlace(post.place, "", 37.5267, 126.9238), {}, {}, {},
                                    Modifier.padding(top = 14.dp),
                                )
                            }
                        }
                        PrimaryButton(
                            androidx.compose.ui.res.stringResource(com.stepup.android.R.string.tg_story_write), {},
                            Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter).padding(top = 6.dp, bottom = 12.dp),
                        )
                    }
                }
            }
        }
    }

    // ── 채팅 탭(2026-12-02) ─────────────────────────────────────

    private fun chatRoom(id: String, name: String, bg: Int, author: String?, body: String?, minutesAgo: Long, unread: Int, kind: com.stepup.android.domain.ChatKind = com.stepup.android.domain.ChatKind.TEXT) =
        com.stepup.android.domain.ChatRoomSummary(
            crewId = id, name = name, imageBg = bg, imageVer = 0, hasImage = false, ownerId = null,
            role = com.stepup.android.domain.ChatRole.MEMBER, memberCount = 25,
            last = com.stepup.android.domain.ChatMessage(
                id = 1, seq = 1, authorId = "u-$id", authorName = author, kind = kind, body = body, createdAt = now - minutesAgo * 60_000,
            ),
            unread = unread, createdAt = now - 86_400_000,
        )

    private val chatRooms = listOf(
        chatRoom("afterwork", "퇴근런 크루", 0, "서연", "오늘 공덕역 8시 맞죠?", 8, 3),
        chatRoom("dawn", "한강 새벽런", 1, "준호", null, 640, 0, com.stepup.android.domain.ChatKind.IMAGE),
        chatRoom("weekend", "주말 장거리 클럽", 2, "민수", "토요일 하프 코스 집합은 7시예요", 1_600, 1),
    )

    private val chatActions = com.stepup.android.ui.screens.community.chat.ChatListActions(onOpenRoom = {}, onFindCrews = {})

    private fun chatShot(name: String, state: com.stepup.android.data.repo.ChatRoomsState, dark: Boolean = false) {
        compose.shot(name, dark, ShotSizes[0]) {
            TogetherFrame(TOGETHER_TAB_CHAT) {
                com.stepup.android.ui.screens.community.chat.ChatListBody(state, "", chatActions, onRetry = {})
            }
        }
    }

    @Test fun v3_06_chatList() = chatShot("V3_06_채팅목록", com.stepup.android.data.repo.ChatRoomsState.Ready(chatRooms))

    @Test fun v3_06_chatListDark() = chatShot("V3_06_채팅목록", com.stepup.android.data.repo.ChatRoomsState.Ready(chatRooms), dark = true)

    @Test fun v3_06b_chatNone() = chatShot("V3_06b_채팅_크루없음", com.stepup.android.data.repo.ChatRoomsState.Ready(emptyList()))

    /** 다른 탭에 있을 때 "채팅" 옆 읽지 않은 수 */
    @Test fun v3_06c_chatBadge() {
        compose.shot("V3_06c_채팅탭_읽지않음", false, ShotSizes[0]) {
            TogetherFrame(TOGETHER_TAB_FLASH, chatUnread = 4) {
                FlashRunsBody(
                    flashes = flashes, now = now, sync = BoardSyncState.Ready, onRetry = {}, onEnter = {}, entering = null,
                    onAllFlashes = {}, opening = false, onOpen = {}, fullOf = null, onFullShown = {},
                )
            }
        }
    }
}
