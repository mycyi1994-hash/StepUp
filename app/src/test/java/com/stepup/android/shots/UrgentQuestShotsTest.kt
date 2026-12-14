package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.stepup.android.domain.UrgentQuest
import com.stepup.android.domain.UrgentQuestMe
import com.stepup.android.domain.UrgentQuestState
import com.stepup.android.data.repo.BoardSyncState
import com.stepup.android.ui.screens.community.FlashRunsBody
import com.stepup.android.ui.screens.community.QuestJoinedBar
import com.stepup.android.ui.screens.community.UrgentQuestSection
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** 긴급 퀘스트 번개러닝 칸(2026-12-14 사용자 피드백) — `-Pshots=1` 로만. 결과는 build/shots/QUEST_*.png */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class UrgentQuestShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val size = ShotSizes.first()
    private val now = 1_797_000_000_000L

    private fun quest(joined: Boolean) = UrgentQuest(
        id = 7, state = UrgentQuestState.OPEN, openAt = now - 5 * 60_000, startAt = now + 9 * 60_000 + 16_000,
        deadline = now + 70 * 60_000, lateUntil = now + 15 * 60_000, km = 3.0, limitMin = 60,
        joined = if (joined) 1 else 0, running = 0, finished = 0, runners = 0, me = if (joined) UrgentQuestMe() else null,
    )

    private fun body(joined: Boolean) = compose.shot("QUEST_${if (joined) "joined" else "open"}", true, size) {
        val q = quest(joined)
        FlashRunsBody(
            flashes = emptyList(), now = now, sync = BoardSyncState.Ready, onRetry = {}, onEnter = {}, entering = null,
            onAllFlashes = {}, opening = false, onOpen = {}, fullOf = null, onFullShown = {},
            urgent = { UrgentQuestSection(q, now, onJoinRequest = {}) },
            questJoin = if (joined) null else ({}),
            questJoined = if (joined) ({ QuestJoinedBar(q, onClick = {}) }) else null,
        )
    }

    @Test fun open() = body(false)
    @Test fun joined() = body(true)

    /** 출발 뒤 — 참여했는데 아직 퀘스트 러닝을 켜지 못했다(진행 중 · 지금 출발하기) */
    @Test fun startedMine() = compose.shot("QUEST_started_mine", true, size) {
        val q = quest(true).copy(state = UrgentQuestState.RUNNING, startAt = now - 60_000, lateUntil = now + 4 * 60_000, running = 1)
        FlashRunsBody(
            flashes = emptyList(), now = now, sync = BoardSyncState.Ready, onRetry = {}, onEnter = {}, entering = null,
            onAllFlashes = {}, opening = false, onOpen = {}, fullOf = null, onFullShown = {},
            urgent = { UrgentQuestSection(q, now, onJoinRequest = {}) },
            questBusy = true,
        )
    }

    /** 출발 뒤 — 늦은 출발 창도 지났는데 달리지 않았다(출발을 놓침 · 함께 뛰기는 다시 열림) */
    @Test fun startedMissed() = compose.shot("QUEST_started_missed", true, size) {
        val q = quest(true).copy(state = UrgentQuestState.RUNNING, startAt = now - 20 * 60_000, lateUntil = now - 10 * 60_000, running = 1)
        FlashRunsBody(
            flashes = emptyList(), now = now, sync = BoardSyncState.Ready, onRetry = {}, onEnter = {}, entering = null,
            onAllFlashes = {}, opening = false, onOpen = {}, fullOf = null, onFullShown = {},
            urgent = { UrgentQuestSection(q, now, onJoinRequest = {}) },
        )
    }
}
