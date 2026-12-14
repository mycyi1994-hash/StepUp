package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.data.local.NotificationEntity
import com.stepup.android.data.local.NotificationType
import com.stepup.android.data.local.RewardEntity
import com.stepup.android.data.local.RewardTotals
import com.stepup.android.data.local.RewardType
import com.stepup.android.data.local.RunRecordRow
import com.stepup.android.data.prefs.ExperiencePreferences
import com.stepup.android.data.prefs.NotifyPrefs
import com.stepup.android.data.remote.AccessCodeRow
import com.stepup.android.data.remote.AccessStatusRow
import com.stepup.android.domain.AchievementBook
import com.stepup.android.domain.AchievementMetrics
import com.stepup.android.domain.Faction
import com.stepup.android.domain.GoalRule
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.RunnerLevel
import com.stepup.android.domain.RunnerLevelRewards
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.components.CircleIconButton
import com.stepup.android.ui.components.MainHeader
import com.stepup.android.ui.components.RunSheetPanel
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.screens.access.BetaCodesContent
import com.stepup.android.ui.screens.notifications.InboxLoad
import com.stepup.android.ui.screens.notifications.NotificationsContent
import com.stepup.android.ui.screens.notifications.NotificationsUi
import com.stepup.android.ui.screens.profile.AchievementsHome
import com.stepup.android.ui.screens.profile.AchievementTrackPage
import com.stepup.android.ui.screens.profile.ProfileEditContent
import com.stepup.android.ui.screens.profile.ProfileEditUi
import com.stepup.android.ui.screens.profile.ProfileHome
import com.stepup.android.ui.screens.profile.ProfileViewModel
import com.stepup.android.ui.screens.profile.RunRecordState
import com.stepup.android.ui.screens.profile.RunnerLevelSheetBody
import com.stepup.android.ui.screens.records.RecordCrew
import com.stepup.android.ui.screens.rewards.HistoryLoad
import com.stepup.android.ui.screens.rewards.LedgerFilter
import com.stepup.android.ui.screens.rewards.TotalsLoad
import com.stepup.android.ui.screens.rewards.WalletContent
import com.stepup.android.ui.screens.rewards.Web3State
import com.stepup.android.ui.screens.settings.ConnectedAccountsContent
import com.stepup.android.ui.screens.settings.ExperienceContent
import com.stepup.android.ui.screens.settings.GoalSheetBody
import com.stepup.android.ui.screens.settings.LanguageContent
import com.stepup.android.ui.screens.settings.NotificationSettingsContent
import com.stepup.android.ui.screens.settings.NotificationSettingsUi
import com.stepup.android.ui.screens.settings.PermissionSnapshot
import com.stepup.android.ui.screens.settings.PrivacyContent
import com.stepup.android.ui.screens.settings.SettingsHomeContent
import com.stepup.android.ui.screens.settings.SettingsLoad
import com.stepup.android.ui.screens.settings.SupportContent
import com.stepup.android.ui.screens.settings.ThemeContent
import com.stepup.android.ui.screens.settings.UpdateHistoryScreen
import com.stepup.android.ui.screens.settings.WalletLink
import com.stepup.android.ui.theme.ThemeMode
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * 내 정보 · 설정 3판(2026-12-01) — 시안 docs/redesign/profile-2026-12-01 의 01 ~ 17 을 상태 없는 화면으로 찍는다.
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/PROFILE_*.png.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class ProfileV3ShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val size = ShotSizes.first()
    private val now = 1_796_000_000_000L

    private val shoe = Sneaker(
        id = 9_401, faction = Faction.FIRE, rarity = Rarity.RARE, variant = 0, level = 6, mintNumber = 1_284,
        luck = 1.0, comfort = 1.0, durability = 22, equipped = true, acquiredAt = 1_790_000_000_000L,
        modelId = 1112, factionId = "NONE",
    )

    private val level = RunnerLevel(
        enabled = true, level = 3, maxLevel = 30, steps = 24_200, levelSteps = 10_000, levelFrom = 20_000, nextAt = 30_000,
        toNext = 5_800, energyMax = 6.6, energyMinutes = 24, levelEnergyMinutes = 24, nextEnergyMinutes = 26, energyCapLevel = 10,
        legacyFloor = false, badge = 0, freeBoxes = 2, giftBoxes = 0,
        rewards = RunnerLevelRewards(energyMinutesPerLevel = 2, freeEveryLevel = 1, giftEvery = 5, badgeLevels = listOf(10, 20, 30)),
    )

    private val runs = listOf(
        RunRecordRow(1, now - 86_400_000L, now - 86_400_000L + 1_934_000L, 1_934, 5_200.0, 6_100, "SIGNED", true),
        RunRecordRow(2, now - 3 * 86_400_000L, now - 3 * 86_400_000L, 1_180, 3_040.0, 3_900, "SIGNED", true, crewId = "c1", partySize = 4),
        RunRecordRow(3, now - 5 * 86_400_000L, now - 5 * 86_400_000L, 2_462, 6_810.0, 8_100, "SIGNED", true, partySize = 3),
    )

    @Composable
    private fun Profile(avatar: Int? = null) {
        Column(Modifier.fillMaxSize()) {
            MainHeader(
                balance = null, onOpenWallet = null, unread = 2, onOpenNotifications = {}, showBalance = false,
                modifier = Modifier.padding(start = 20.dp, end = 8.dp),
                trailing = { CircleIconButton(Icons.Outlined.Settings, "설정", onClick = {}) },
            )
            LazyColumn {
                item {
                    ProfileHome(
                        state = ProfileViewModel.UiState(
                            nickname = "CHRIS KRCYI", equipped = shoe, balance = 48.2, loaded = true,
                            avatarId = avatar ?: 0, avatarPicked = avatar != null,
                        ),
                        records = RunRecordState.Ready(42_300.0, 18), onRetryRecords = {}, onEditProfile = {}, onOpenRecords = {},
                        onOpenWallet = {}, weekMeters = 8_240.0, recent = runs,
                        crewOf = { RecordCrew("퇴근런 크루", 2) }, achievements = 12 to 100, runnerLevel = level,
                    )
                }
            }
        }
    }

    @Composable
    private fun Sheet(title: String, body: @Composable () -> Unit) {
        Box(Modifier.fillMaxSize()) {
            Box(Modifier.fillMaxSize().background(StepUpUi.colors.sheetScrim))
            RunSheetPanel(onClose = null, modifier = Modifier.align(Alignment.BottomCenter)) {
                Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 20.dp)) {
                    Text(title, style = runTextStyle(24.sp, StepUpUi.colors.label, androidx.compose.ui.text.font.FontWeight.ExtraBold))
                    Box(Modifier.padding(top = 16.dp)) { body() }
                }
            }
        }
    }

    private fun both(name: String, content: @Composable () -> Unit) {
        compose.shot(name, false, size, content)
    }

    @Test fun p01_light() = compose.shot("PROFILE_01_home", false, size) { Profile() }
    @Test fun p01_dark() = compose.shot("PROFILE_01_home", true, size) { Profile() }
    // 프로필 수정에서 고른 기본 이미지(🚀)가 머리에 — 신은 신발이 있어도(2026-12-02)
    @Test fun p01_picked_dark() = compose.shot("PROFILE_01b_home_picked", true, size) { Profile(avatar = 12) }

    @Test fun p02_light() = compose.shot("PROFILE_02_level", false, size) { Sheet("러너 레벨") { RunnerLevelSheetBody(level) } }
    @Test fun p02_dark() = compose.shot("PROFILE_02_level", true, size) { Sheet("러너 레벨") { RunnerLevelSheetBody(level) } }

    @Composable
    private fun Edit() {
        val field = rememberTextFieldState("CHRIS KRCYI")
        ProfileEditContent(ui = ProfileEditUi(stored = "CHRIS", avatarId = 0), field = field)
    }

    @Test fun p03_light() = compose.shot("PROFILE_03_edit", false, size) { Edit() }
    @Test fun p03_dark() = compose.shot("PROFILE_03_edit", true, size) { Edit() }

    @Composable
    private fun Wallet() {
        val rows = listOf(
            RewardEntity(1, now - 86_400_000L, RewardType.EARN_WALK, 14.2, ""),
            RewardEntity(2, now - 86_000_000L, RewardType.SPEND_UPGRADE, -3.1, ""),
            RewardEntity(3, now - 2 * 86_400_000L, RewardType.EARN_WALK, 8.1, ""),
            RewardEntity(4, now - 3 * 86_400_000L, RewardType.BONUS_GOAL, 2.4, ""),
            RewardEntity(5, now - 4 * 86_400_000L, RewardType.EARN_WALK, 18.6, ""),
        )
        WalletContent(
            totals = TotalsLoad.Ready(RewardTotals(48.2, 312.4, 264.2)),
            history = HistoryLoad.Ready(LedgerFilter.ALL, rows, more = false),
            filter = LedgerFilter.ALL, web3 = Web3State.Linked, web3Enabled = false, walletLinkEnabled = true,
        )
    }

    @Test fun p04_light() = compose.shot("PROFILE_04_wallet", false, size) { Wallet() }
    @Test fun p04_dark() = compose.shot("PROFILE_04_wallet", true, size) { Wallet() }

    @Composable
    private fun Achievements() {
        val list = AchievementBook.build(AchievementMetrics(steps = 60_000, km = 42.3, sessions = 18, streak = 4, supEarned = 312.0, mints = 10, crews = 1, posts = 1, maxSneakerLevel = 2))
        AchievementsHome(list, onOpen = {}, onBack = {})
    }

    private fun achBook() = AchievementBook.build(
        AchievementMetrics(steps = 60_000, km = 102.4, sessions = 31, streak = 4, supEarned = 48.2, mints = 10, crews = 1, posts = 1, maxSneakerLevel = 3),
    )

    @Composable
    private fun AchievementTrack() {
        val track = AchievementBook.tracks(achBook()).first { it.category == com.stepup.android.domain.AchievementCategory.DISTANCE }
        val today = java.time.LocalDate.of(2026, 12, 10).toEpochDay()
        AchievementTrackPage(track, mapOf("DISTANCE:0" to today - 73, "DISTANCE:1" to today - 70, "DISTANCE:4" to today), onBack = {})
    }

    @Test fun p05b_light() = compose.shot("PROFILE_05b_achievement_track", false, size) { AchievementTrack() }
    @Test fun p05b_dark() = compose.shot("PROFILE_05b_achievement_track", true, size) { AchievementTrack() }


    @Test fun p05_light() = compose.shot("PROFILE_05_achievements", false, size) { Achievements() }
    @Test fun p05_dark() = compose.shot("PROFILE_05_achievements", true, size) { Achievements() }

    @Composable
    private fun Settings() = SettingsHomeContent(goal = 6_000, demo = false, google = true, canIssue = true, showTestLine = false)

    @Test fun p06_light() = compose.shot("PROFILE_06_settings", false, size) { Settings() }
    @Test fun p06_dark() = compose.shot("PROFILE_06_settings", true, size) { Settings() }

    @Composable
    private fun Goal() = Sheet("하루 러닝 목표") { GoalSheetBody(6_000, GoalRule.FALLBACK, "바꾼 목표는 내일부터예요", failed = false) }

    @Test fun p07_light() = compose.shot("PROFILE_07_goal", false, size) { Goal() }
    @Test fun p07_dark() = compose.shot("PROFILE_07_goal", true, size) { Goal() }

    @Composable
    private fun NotifSettings() = NotificationSettingsContent(
        NotificationSettingsUi(SettingsLoad.Ready(NotifyPrefs(push = true, goalReminder = true, partyInvite = true, eventNews = false))),
    )

    @Test fun p08_light() = compose.shot("PROFILE_08_notif_settings", false, size) { NotifSettings() }
    @Test fun p08_dark() = compose.shot("PROFILE_08_notif_settings", true, size) { NotifSettings() }

    @Composable
    private fun Privacy() = PrivacyContent(PermissionSnapshot(activity = true, preciseLocation = true, approximateLocation = true, notifications = false))

    @Test fun p09_light() = compose.shot("PROFILE_09_privacy", false, size) { Privacy() }
    @Test fun p09_dark() = compose.shot("PROFILE_09_privacy", true, size) { Privacy() }

    @Composable
    private fun Sound() = ExperienceContent(SettingsLoad.Ready(ExperiencePreferences(sounds = true, haptics = true, reducedMotion = false, ambience = false)), weatherOn = true)

    @Test fun p10_light() = compose.shot("PROFILE_10_sound", false, size) { Sound() }
    @Test fun p10_dark() = compose.shot("PROFILE_10_sound", true, size) { Sound() }

    @Test fun p11_light() = compose.shot("PROFILE_11_theme", false, size) { ThemeContent(ThemeMode.SYSTEM, null) }
    @Test fun p11_dark() = compose.shot("PROFILE_11_theme", true, size) { ThemeContent(ThemeMode.SYSTEM, null) }

    @Test fun p12_light() = compose.shot("PROFILE_12_language", false, size) { LanguageContent("") }
    @Test fun p12_dark() = compose.shot("PROFILE_12_language", true, size) { LanguageContent("") }

    @Composable
    private fun Accounts() = ConnectedAccountsContent(signedIn = true, wallet = WalletLink.Linked, account = "runner@example.org")

    @Test fun p13_light() = compose.shot("PROFILE_13_accounts", false, size) { Accounts() }
    @Test fun p13_dark() = compose.shot("PROFILE_13_accounts", true, size) { Accounts() }

    @Test fun p14_light() = compose.shot("PROFILE_14_support", false, size) { SupportContent() }
    @Test fun p14_dark() = compose.shot("PROFILE_14_support", true, size) { SupportContent() }

    @Test fun p15_light() = compose.shot("PROFILE_15_patch_notes", false, size) { UpdateHistoryScreen(onBack = {}) }
    @Test fun p15_dark() = compose.shot("PROFILE_15_patch_notes", true, size) { UpdateHistoryScreen(onBack = {}) }

    @Composable
    private fun Inbox() {
        val items = listOf(
            NotificationEntity(1, now - 600_000L, NotificationType.PARTY_INVITE, "퇴근런 크루", 0.0, "", read = false, actioned = false),
            NotificationEntity(2, now - 3_600_000L, NotificationType.CREW_INVITE, "번개러닝", 0.0, "", read = false, actioned = false),
            NotificationEntity(3, now - 86_400_000L, NotificationType.EVENT_CLAIMED, "하루 목표", 2.4, "", read = true, actioned = true),
            NotificationEntity(4, now - 87_000_000L, NotificationType.COMMENT_REPLY, "민지", 0.0, "", read = true, actioned = false),
            NotificationEntity(5, now - 3 * 86_400_000L, NotificationType.COURSE_COMPLETE, "한강 코스", 0.0, "", read = true, actioned = false),
        )
        NotificationsContent(NotificationsUi(inbox = InboxLoad.Ready(items, 5), unread = 2, now = now))
    }

    @Test fun p16_light() = compose.shot("PROFILE_16_inbox", false, size) { Inbox() }
    @Test fun p16_dark() = compose.shot("PROFILE_16_inbox", true, size) { Inbox() }

    @Composable
    private fun Codes() = BetaCodesContent(
        status = AccessStatusRow(mode = "CLOSED_BETA", canIssue = true, dailyLimit = 1, weeklyLimit = 1, issuedWeek = 0, leftToday = 1, leftWeek = 1),
        codes = listOf(
            AccessCodeRow("K7QX-2M9P", "OPEN", "2026-12-01T01:00:00+00:00", "2026-12-08T01:00:00+00:00"),
            AccessCodeRow("H3RT-8WZL", "USED", "2026-11-23T01:00:00+00:00", usedAt = "2026-11-24T01:00:00+00:00"),
            AccessCodeRow("P5NB-4YCE", "EXPIRED", "2026-11-15T01:00:00+00:00"),
        ),
        failed = false, busy = false, message = null,
    )

    @Test fun p17_light() = compose.shot("PROFILE_17_beta_codes", false, size) { Codes() }
    @Test fun p17_dark() = compose.shot("PROFILE_17_beta_codes", true, size) { Codes() }
}
