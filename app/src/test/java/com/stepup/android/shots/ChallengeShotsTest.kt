package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import com.stepup.android.domain.ChallengeKind
import com.stepup.android.domain.ChallengePast
import com.stepup.android.domain.ChallengeWeek
import com.stepup.android.ui.screens.challenge.ChallengeDetailPage
import com.stepup.android.ui.screens.challenge.ChallengeJoinedSheet
import com.stepup.android.ui.screens.challenge.ChallengeListPage
import com.stepup.android.ui.screens.challenge.ChallengePastPage
import com.stepup.android.ui.screens.challenge.ChallengeRulesSheet
import com.stepup.android.ui.screens.challenge.ChallengeStartLine
import java.time.LocalDate
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** 이번 주 챌린지(2026-12-11 시안 D안 01 ~ 12, 2026-12-14 수정본) — `-Pshots=1` 로만. 결과는 build/shots/CHALLENGE_*.png */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class ChallengeShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val size = ShotSizes.first()

    private fun week(claimable: Boolean = false, joinedNight: Boolean = false) = ChallengeWeek.parse(
        """
        {"on": true, "week": "2026-12-07", "today": "2026-12-10", "ends_at": "2026-12-13T15:00:00+00:00",
         "runs": [{"id": 3, "km": 2.7, "day": "2026-12-09", "started_at": "2026-12-09T11:40:00+00:00"},
                  {"id": 2, "km": 1.4, "day": "2026-12-08", "started_at": "2026-12-08T12:05:00+00:00"},
                  {"id": 1, "km": 2.1, "day": "2026-12-07", "started_at": "2026-12-06T22:12:00+00:00"}],
         "challenges": [
          {"code": "WEEK_10KM", "kind": "WEEK_KM", "goal": 10, "joined": true, "claimed": false,
           "progress": ${if (claimable) 10.4 else 6.2}, "achieved": $claimable, "people": 2210},
          {"code": "STREAK_5", "kind": "STREAK_DAYS", "goal": 5, "day_km": 1, "joined": true, "progress": 3, "current": 3,
           "days": ["2026-12-07", "2026-12-08", "2026-12-09"], "people": 1640},
          {"code": "NIGHT_3", "kind": "NIGHT_RUNS", "goal": 3, "min_km": 2, "night_hour": 20, "joined": $joinedNight, "progress": 1, "people": 864},
          {"code": "ONE_5KM", "kind": "SINGLE_KM", "goal": 5, "joined": false, "progress": 2.7, "people": 1284}
         ]}
        """.trimIndent(),
    )!!

    private val history = listOf(
        ChallengePast("WEEK_10KM", ChallengeKind.WEEK_KM, 10.0, LocalDate.of(2026, 11, 30), 8.4, false, false),
        ChallengePast("WEEK_10KM", ChallengeKind.WEEK_KM, 10.0, LocalDate.of(2026, 11, 23), 11.2, true, true),
        ChallengePast("STREAK_5", ChallengeKind.STREAK_DAYS, 5.0, LocalDate.of(2026, 11, 16), 5.0, true, true),
        ChallengePast("ONE_5KM", ChallengeKind.SINGLE_KM, 5.0, LocalDate.of(2026, 11, 9), 5.3, true, true),
        ChallengePast("NIGHT_3", ChallengeKind.NIGHT_RUNS, 3.0, LocalDate.of(2026, 11, 2), 3.0, true, false),
        ChallengePast("STREAK_5", ChallengeKind.STREAK_DAYS, 5.0, LocalDate.of(2026, 10, 12), 3.0, false, false),
    )

    @Composable
    private fun Detail(code: String, w: ChallengeWeek = week()) = ChallengeDetailPage(
        w, w.challenges.first { it.code == code }, busy = false, failed = false,
        onBack = {}, onRules = {}, onJoin = {}, onClaim = {}, onStartSolo = {},
    )

    @Composable
    private fun StartLines() = Column(Modifier.padding(16.dp)) {
        val open = week().let { it.copy(challenges = it.challenges.map { c -> c.copy(joined = false) }) }
        ChallengeStartLine(open) {}
        ChallengeStartLine(week()) {}
    }

    @Test fun c01_light() = compose.shot("CHALLENGE_01_start_lines", false, size) { StartLines() }
    @Test fun c01_dark() = compose.shot("CHALLENGE_01_start_lines", true, size) { StartLines() }
    @Test fun c02_light() = compose.shot("CHALLENGE_02_list", false, size) {
        ChallengeListPage(week(), false, history, onOpen = {}, onPast = {}, onBack = {})
    }
    @Test fun c02_dark() = compose.shot("CHALLENGE_02_list", true, size) {
        ChallengeListPage(week(), false, history, onOpen = {}, onPast = {}, onBack = {})
    }
    @Test fun c03_light() = compose.shot("CHALLENGE_03_before", false, size) { Detail("ONE_5KM") }
    @Test fun c06_light() = compose.shot("CHALLENGE_06_week", false, size) { Detail("WEEK_10KM") }
    @Test fun c07_light() = compose.shot("CHALLENGE_07_streak", false, size) { Detail("STREAK_5") }
    @Test fun c07_dark() = compose.shot("CHALLENGE_07_streak", true, size) { Detail("STREAK_5") }
    @Test fun c10_light() = compose.shot("CHALLENGE_10_done", false, size) { Detail("WEEK_10KM", week(claimable = true)) }
    @Test fun c10_dark() = compose.shot("CHALLENGE_10_done", true, size) { Detail("WEEK_10KM", week(claimable = true)) }
    @Test fun c04_light() = compose.shot("CHALLENGE_04_joined", false, size) {
        Detail("ONE_5KM")
        ChallengeJoinedSheet(week().challenges.first { it.code == "ONE_5KM" }, onRunNow = {}, onLater = {})
    }
    @Test fun c11_light() = compose.shot("CHALLENGE_11_past", false, size) { ChallengePastPage(history) {} }
    @Test fun c11_dark() = compose.shot("CHALLENGE_11_past", true, size) { ChallengePastPage(history) {} }
    @Test fun c12_light() = compose.shot("CHALLENGE_12_rules", false, size) {
        Detail("WEEK_10KM")
        ChallengeRulesSheet {}
    }
}
