package com.stepup.android.ui.screens.settings

import androidx.compose.foundation.background
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.automirrored.outlined.ShowChart
import androidx.compose.material.icons.automirrored.outlined.VolumeUp
import androidx.compose.material.icons.outlined.ConfirmationNumber
import androidx.compose.material.icons.outlined.DarkMode
import androidx.compose.material.icons.outlined.Language
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.PersonAdd
import androidx.compose.material.icons.outlined.Shield
import androidx.compose.material.icons.outlined.StarOutline
import androidx.compose.material.icons.outlined.SystemUpdate
import androidx.compose.material.icons.outlined.Tune
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.ui.graphics.Color
import androidx.compose.foundation.layout.width
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.core.AppLocale
import com.stepup.android.core.AppTheme
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.RewardEconomy
import com.stepup.android.ui.components.BlueGroup
import com.stepup.android.ui.components.BlueGroupLabel
import com.stepup.android.ui.components.BlueNavRow
import com.stepup.android.ui.components.BluePage
import com.stepup.android.ui.components.BlueSheet
import com.stepup.android.ui.components.BlueSheetDivider
import com.stepup.android.ui.components.BlueSwitchRow
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunNumber
import com.stepup.android.ui.components.blueListColors
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.ThemeMode
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/**
 * 설정 첫 화면 3판(2026-12-01 — docs/redesign/profile-2026-12-01 06). 네 묶음: 러닝(하루 러닝 목표 · 알림 · 개인정보와 앱 권한) ·
 * 앱(언어 · 화면 테마 · 소리, 진동, 동작 · 모드) · 계정(연결된 계정 · 베타 초대 코드 — 만들 수 있는 사람만) ·
 * 도움(도움말과 문의 · 업데이트 내역 · StepUp 평가하기), 맨 아래 판 정보.
 *
 * 알림함은 내 정보 머리의 종, 업적은 내 정보 첫 화면에 있어 여기 두지 않는다. 신체 정보는 그것을 쓰는 다이어트 모드가 그 안에서 묻는다.
 */
@Composable
fun SettingsHomeScreen(
    onBack: () -> Unit = {},
    onOpenNotificationSettings: () -> Unit = {},
    onOpenPrivacy: () -> Unit = {},
    onOpenLanguage: () -> Unit = {},
    onOpenTheme: () -> Unit = {},
    onOpenExperience: () -> Unit = {},
    onOpenConnected: () -> Unit = {},
    onOpenSupport: () -> Unit = {},
    /** 업데이트 내역(2026-11-26 v12 S-338) */
    onOpenUpdates: () -> Unit = {},
    onOpenInvite: () -> Unit = {},
    onOpenBetaCodes: () -> Unit = {},
    onOpenMode: () -> Unit = {},
) {
    val goal by ServiceLocator.userPrefs.dailyGoal.collectAsStateWithLifecycle(initialValue = null)
    val demo by ServiceLocator.userPrefs.demoMode.collectAsStateWithLifecycle(initialValue = false)
    val scope = rememberCoroutineScope()
    var goalOpen by rememberSaveable { mutableStateOf(false) }
    // 연결된 계정 줄의 값 — 구글로 로그인했을 때만 "Google"(익명 · 로그인 전이면 비운다)
    var google by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        google = runCatching {
            ServiceLocator.sessionHolder.isSignedIn() && socialAccountOf(ServiceLocator.sessionHolder.currentUser()) != null
        }.getOrDefault(false)
    }
    val access by com.stepup.android.core.AccessGate.state.collectAsState()
    SettingsHomeContent(
        goal = goal, demo = demo, google = google, canIssue = access?.canIssue == true,
        onDemo = { on -> scope.launch { ServiceLocator.userPrefs.setDemoMode(on) } },
        onBack = onBack, onOpenGoal = { goalOpen = true }, onOpenNotificationSettings = onOpenNotificationSettings,
        onOpenPrivacy = onOpenPrivacy, onOpenLanguage = onOpenLanguage, onOpenTheme = onOpenTheme, onOpenExperience = onOpenExperience,
        onOpenConnected = onOpenConnected, onOpenSupport = onOpenSupport, onOpenUpdates = onOpenUpdates, onOpenInvite = onOpenInvite,
        onOpenBetaCodes = onOpenBetaCodes, onOpenMode = onOpenMode,
    )
    if (goalOpen) {
        DailyGoalSheet(onDismiss = { goalOpen = false })
    }
}

/** 설정 첫 화면 — 상태 없는 그림(화면 캡처 검사가 바로 그린다). [goal] 은 읽기 전 null */
@Composable
fun SettingsHomeContent(
    goal: Int?,
    demo: Boolean,
    google: Boolean,
    canIssue: Boolean,
    onDemo: (Boolean) -> Unit = {},
    onBack: () -> Unit = {},
    onOpenGoal: () -> Unit = {},
    onOpenNotificationSettings: () -> Unit = {},
    onOpenPrivacy: () -> Unit = {},
    onOpenLanguage: () -> Unit = {},
    onOpenTheme: () -> Unit = {},
    onOpenExperience: () -> Unit = {},
    onOpenConnected: () -> Unit = {},
    onOpenSupport: () -> Unit = {},
    onOpenUpdates: () -> Unit = {},
    onOpenInvite: () -> Unit = {},
    onOpenBetaCodes: () -> Unit = {},
    onOpenMode: () -> Unit = {},
    showTestLine: Boolean = com.stepup.android.core.TestUpdates.enabled,
) {
    BluePage(title = stringResource(R.string.profile_tab_settings), onBack = onBack) {
        item {
            V3GroupLabel(stringResource(R.string.pv3_group_running))
            V3Group {
                V3NavRow(
                    stringResource(R.string.set_goal), onClick = onOpenGoal,
                    icon = Icons.AutoMirrored.Outlined.ShowChart, tint = V3Tint.Blue,
                    // 읽기 전에는 "—"(예시 숫자를 실제 목표처럼 보이지 않는다)
                    value = goal?.let { stringResource(R.string.set_goal_value, "%,d".format(it)) } ?: "—",
                    modifier = Modifier.testTag("settings-goal"),
                )
                V3NavRow(stringResource(R.string.set_notifications), onClick = onOpenNotificationSettings,
                    icon = Icons.Outlined.Notifications, tint = V3Tint.Violet, modifier = Modifier.testTag("settings-notifications"))
                V3NavRow(stringResource(R.string.set_privacy), onClick = onOpenPrivacy,
                    icon = Icons.Outlined.Shield, tint = V3Tint.Green, modifier = Modifier.testTag("settings-privacy"))
            }
        }
        item {
            V3GroupLabel(stringResource(R.string.pv3_group_app))
            V3Group {
                V3NavRow(stringResource(R.string.set_language), onClick = onOpenLanguage, icon = Icons.Outlined.Language, tint = V3Tint.Blue,
                    value = languageValue(), modifier = Modifier.testTag("settings-language"))
                V3NavRow(stringResource(R.string.set_theme), onClick = onOpenTheme, icon = Icons.Outlined.DarkMode, tint = V3Tint.Violet,
                    value = themeValue(AppTheme.mode), modifier = Modifier.testTag("settings-theme"))
                V3NavRow(stringResource(R.string.set_experience), onClick = onOpenExperience,
                    icon = Icons.AutoMirrored.Outlined.VolumeUp, tint = V3Tint.Amber, modifier = Modifier.testTag("settings-experience"))
                // 모드(라이트 · 러너) — 사용자가 곧 다시 정한다(2026-12-01). 줄은 그대로 둔다
                V3NavRow(stringResource(R.string.settings_mode), onClick = onOpenMode, icon = Icons.Outlined.Tune, tint = V3Tint.Gray,
                    modifier = Modifier.testTag("settings-mode"))
            }
        }
        item {
            V3GroupLabel(stringResource(R.string.pv3_group_account))
            V3Group {
                V3NavRow(stringResource(R.string.set_connected), onClick = onOpenConnected, icon = Icons.Outlined.Person, tint = V3Tint.Gray,
                    value = if (google) "Google" else null, modifier = Modifier.testTag("settings-connected"))
                // 베타 초대 코드(0079) — 비공개 · 공개 베타에서 코드를 만들 수 있는 사람에게만
                if (canIssue) {
                    V3NavRow(stringResource(R.string.beta_codes_title), onClick = onOpenBetaCodes, icon = Icons.Outlined.ConfirmationNumber,
                        tint = V3Tint.Blue, modifier = Modifier.testTag("settings-beta-codes"))
                }
                // 친구 초대(0036) — 베타 동안 멈춤(서버 0085 invite_enabled). 화면 · 길은 그대로 두고 줄만 숨긴다
                if (InviteFeature.ENABLED) {
                    V3NavRow(stringResource(R.string.invite_title), onClick = onOpenInvite, icon = Icons.Outlined.PersonAdd, tint = V3Tint.Green,
                        modifier = Modifier.testTag("settings-invite"))
                }
            }
        }
        item {
            V3GroupLabel(stringResource(R.string.pv3_group_help))
            V3Group {
                V3NavRow(stringResource(R.string.set_support), onClick = onOpenSupport, icon = Icons.AutoMirrored.Outlined.HelpOutline,
                    tint = V3Tint.Green, modifier = Modifier.testTag("settings-support"))
                V3NavRow(stringResource(R.string.pn_settings_row), onClick = onOpenUpdates, icon = Icons.Outlined.SystemUpdate,
                    tint = V3Tint.Violet, modifier = Modifier.testTag("settings-updates"))
                // StepUp 평가하기 — 누르면 Play 스토어의 이 앱(리뷰 쓰는 곳). 언제든 스스로(2026-11-29)
                val rateContext = androidx.compose.ui.platform.LocalContext.current
                V3NavRow(stringResource(R.string.review_settings_row), icon = Icons.Outlined.StarOutline, tint = V3Tint.Amber,
                    onClick = { com.stepup.android.ui.screens.review.openStoreReview(rateContext) },
                    modifier = Modifier.testTag("settings-rate"))
            }
        }
        // 데모 모드 — 서버 없이 화면을 둘러보는 모드. 새로 켜는 줄은 두지 않는다(2026-10-26 사용자 "데모 같은 말 다 빼") —
        // 예전에 켜 둔 사람만 끌 수 있게 켜져 있을 때만 보인다
        if (demo) {
            item {
                V3Group {
                    V3SwitchRow(
                        stringResource(R.string.settings_demo), stringResource(R.string.settings_demo_note), demo,
                        onCheckedChange = onDemo,
                        modifier = Modifier.testTag("settings-demo"),
                    )
                }
            }
        }
        item {
            Column(Modifier.fillMaxWidth().padding(top = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                // 실제 빌드 이름(시안의 1.0.0 은 예시)
                AboutLine(stringResource(R.string.about_version), "StepUp " + com.stepup.android.core.TestUpdates.buildLabel)
                // 테스트 APK 에서만 — 운영 빌드에는 나타나지 않는다
                if (showTestLine) com.stepup.android.ui.components.TestUpdateSettingsLine()
                // 블록체인 안내는 블록체인 기능이 있는 판에만(스토어 판은 WEB3 = false)
                if (com.stepup.android.BuildConfig.WEB3) AboutLine(stringResource(R.string.about_network), stringResource(R.string.about_network_value))
            }
        }
    }
}

@Composable
internal fun languageValue(): String = when (AppLocale.tag) {
    "en" -> "English"
    "ko" -> "한국어"
    "zh" -> "中文"
    "ja" -> "日本語"
    else -> stringResource(R.string.set_follow_device)
}

@Composable
internal fun themeValue(mode: ThemeMode): String = stringResource(
    when (mode) {
        ThemeMode.SYSTEM -> R.string.set_follow_device
        ThemeMode.DARK -> R.string.set_theme_dark
        ThemeMode.LIGHT -> R.string.set_theme_light
    },
)

/** 판 정보 한 줄 — 가운데 작은 회색 글자(이름과 값을 한 줄에 Text 둘) */
@Composable
private fun AboutLine(label: String, value: String) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    Row(
        Modifier.heightIn(min = 36.dp).semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(label, style = runTextStyle(14.sp, c.tertiaryLabel, FontWeight.Medium))
        Text(value, style = runTextStyle(14.sp, c.secondaryLabel, FontWeight.SemiBold))
    }
}

/**
 * 하루 러닝 목표(설정 v1 24 · 오늘의 보상 2026-11-19) — 큰 숫자와 − · + 한 단계. 범위 · 단계는 서버 규칙(ShoeRules.goal — 못 읽었으면
 * 4,000 ~ 20,000걸음 · 500걸음씩, 서버 0118 과 같다).
 *
 * 누를 때마다 바로 저장한다(StepRepository.setDailyGoal — 폰에 적고 서버 목표도 맞춘다, 서버가 적은 값을 따른다).
 * 빨리 여러 번 눌러도 마지막 값이 남는다(앞선 저장은 새 값이 오면 접는다). 저장하지 못하면 실제로 저장된 목표로
 * 되돌리고 알린다. 목표를 바꾸는 것만으로 SUP 를 주지 않는다 — 예상 거리와 "하루 +N SUP"(목표 1,000보마다 2.5 SUP)는 안내다.
 * 서버는 오늘 이미 달렸으면 오늘 목표를 그대로 두고 내일부터 바꾼다 — 서버 상태(오늘 보상 걸음 · goal_next)로 그 말을 고른다.
 */
@Composable
fun DailyGoalSheet(
    onDismiss: () -> Unit,
    /** 채우면 받는 SUP 칸 — LITE(SUP 없음)는 끈다 */
    rewardFact: Boolean = true,
    save: suspend (Int) -> Int? = { goal ->
        val saved = ServiceLocator.stepRepository.setDailyGoal(goal)
        // 서버가 바꾼 목표가 오늘부터인지 내일부터인지(goal_next) 다시 읽는다
        if (ServiceLocator.serverEconomyOn) runCatching { ServiceLocator.shoeRules.refreshBoxes() }
        saved
    },
) {
    val stored by ServiceLocator.userPrefs.dailyGoal.collectAsStateWithLifecycle(initialValue = null)
    // 오늘의 보상(서버 0118) — 없으면(예전 서버 · 서버 없는 빌드) 예전 안내
    val daily by remember {
        if (ServiceLocator.serverEconomyOn) ServiceLocator.shoeRules.daily else kotlinx.coroutines.flow.MutableStateFlow(null)
    }.collectAsStateWithLifecycle()
    // 목표의 범위 · 단위 — 서버 규칙(shoe_rules_v4 "goal"). 못 읽었으면 4,000 ~ 20,000 · 500 단위
    val rule = remember { runCatching { ServiceLocator.shoeRules.rules }.getOrNull() }
        ?.collectAsStateWithLifecycle()?.value?.goal ?: com.stepup.android.domain.GoalRule.FALLBACK
    var shown by rememberSaveable { mutableStateOf<Int?>(null) }
    var pending by remember { mutableStateOf<Int?>(null) }
    var failed by remember { mutableStateOf(false) }
    val current = shown ?: stored
    LaunchedEffect(Unit) {
        snapshotFlow { pending }.filterNotNull().collectLatest { value ->
            try {
                // 서버가 다른 값으로 맞췄으면 그 값을 보인다
                val adopted = save(value)
                if (adopted != null && adopted != value) shown = adopted
                failed = false
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                failed = true
                // 실제로 저장된 값으로 되돌린다
                shown = ServiceLocator.userPrefs.dailyGoal.first()
            }
        }
    }
    fun change(delta: Int) {
        val base = current ?: return
        val next = rule.fit(base + delta)
        if (next == base) return
        shown = next
        pending = next
    }

    // 언제부터 — 서버 상태를 알면: 오늘 달렸으면 내일부터(오늘 목표 그대로), 아직이면 오늘부터. 서버가 내일 목표를 적었으면 그 값
    val today = com.stepup.android.domain.DailyRewards.gameDay(System.currentTimeMillis())
    val state = daily
    val note = when {
        failed -> stringResource(R.string.set_goal_save_failed)
        state == null -> stringResource(R.string.set_goal_note)
        !state.isFor(today) -> stringResource(R.string.dr_goal_rule)
        state.goalNext != null -> stringResource(R.string.dr_goal_next_saved, "%,d".format(state.goalNext), "%,d".format(state.goal))
        state.rewardStepsToday > 0 -> stringResource(R.string.dr_goal_from_tomorrow_today, "%,d".format(state.goal))
        else -> stringResource(R.string.dr_goal_from_today)
    }
    BlueSheet(
        title = stringResource(R.string.set_goal),
        onDismiss = onDismiss,
        modifier = Modifier.testTag("goal-sheet"),
        compactTitle = true,
        actions = { RunButton(stringResource(R.string.common_ok), onDismiss, Modifier.testTag("goal-close")) },
    ) {
        GoalSheetBody(current, rule, note, failed, onMinus = { change(-rule.step) }, onPlus = { change(rule.step) }, rewardFact = rewardFact)
    }
}

/** 하루 러닝 목표 시트 본문 — 상태 없는 그림(화면 캡처 검사가 바로 그린다). [current] 는 읽기 전 null */
@Composable
internal fun GoalSheetBody(
    current: Int?,
    rule: com.stepup.android.domain.GoalRule,
    note: String,
    failed: Boolean,
    onMinus: () -> Unit = {},
    onPlus: () -> Unit = {},
    rewardFact: Boolean = true,
) {
    val t = runTone()
    val c = com.stepup.android.ui.components.StepUpUi.colors
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        // 한 번에 바꾸는 걸음 · 범위는 서버 규칙(ShoeRules.goal) 그대로 — 글자에 박지 않는다
        val step = "%,d".format(rule.step)
        val decrease = stringResource(R.string.set_goal_decrease, step)
        val increase = stringResource(R.string.set_goal_increase, step)
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
            GoalStep(
                "−", onClick = onMinus, enabled = current != null && current > rule.min, primary = false,
                modifier = Modifier.semantics { contentDescription = decrease }.testTag("goal-minus"),
            )
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                // 읽기 전엔 "—" — 기본값을 저장된 목표처럼 보이지 않는다
                Text(
                    current?.let { "%,d".format(it) } ?: "—",
                    style = com.stepup.android.ui.components.StepUpUi.type.numberStat.copy(fontSize = 62.sp, lineHeight = 64.sp),
                    color = c.label, maxLines = 1, modifier = Modifier.testTag("goal-value"),
                )
                Text(stringResource(R.string.set_goal_steps), style = runTextStyle(17.sp, c.secondaryLabel, FontWeight.SemiBold))
            }
            GoalStep(
                "+", onClick = onPlus, enabled = current != null && current < rule.max, primary = true,
                modifier = Modifier.semantics { contentDescription = increase }.testTag("goal-plus"),
            )
        }
        Row(Modifier.fillMaxWidth().padding(top = 6.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            GoalFact(
                stringResource(R.string.pv3_goal_as_distance),
                current?.let { "%.1f".format(RewardEconomy.distanceMeters(it) / 1000) }, "km",
                prefix = stringResource(R.string.pv3_about), modifier = Modifier.weight(1f),
            )
            if (rewardFact) GoalFact(
                stringResource(R.string.pv3_goal_when_met),
                current?.let { "+" + com.stepup.android.domain.DailyRewardsBar.supText(RewardEconomy.goalBaseBonus(it)) }, "SUP",
                modifier = Modifier.weight(1f),
            )
        }
        Text(
            note,
            style = runTextStyle(15.sp, if (failed) t.dangerText else c.secondaryLabel, if (failed) FontWeight.SemiBold else FontWeight.Medium),
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite }.testTag("goal-note"),
        )
    }
}

/** − · + 둥근 버튼(64) — − 는 회색 면, + 는 파란 면. 끝값이면 누를 수 없다 */
@Composable
private fun GoalStep(label: String, onClick: () -> Unit, enabled: Boolean, primary: Boolean, modifier: Modifier = Modifier) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    val face = when {
        !enabled -> c.fill.copy(alpha = .6f)
        primary -> c.primary
        else -> c.fill
    }
    Box(
        modifier.size(64.dp).clip(androidx.compose.foundation.shape.CircleShape).background(face)
            .feedbackClickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, style = runTextStyle(32.sp, if (!enabled) c.tertiaryLabel else if (primary) Color.White else c.label, FontWeight.Bold))
    }
}

/** 거리로 · 채우면 칸 — 이름 위, 숫자(Saira) · 작은 단위 아래. 읽기 전엔 "—" */
@Composable
private fun GoalFact(label: String, value: String?, unit: String, modifier: Modifier = Modifier, prefix: String? = null) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    Column(
        modifier.clip(androidx.compose.foundation.shape.RoundedCornerShape(20.dp)).background(c.fillSecondary)
            .heightIn(min = 84.dp).padding(horizontal = 18.dp, vertical = 14.dp).semantics(mergeDescendants = true) {},
    ) {
        Text(label, style = runTextStyle(15.sp, c.secondaryLabel, FontWeight.SemiBold))
        Row(Modifier.padding(top = 4.dp), verticalAlignment = Alignment.Bottom) {
            if (prefix != null && value != null) {
                Text(prefix, style = runTextStyle(19.sp, c.label, FontWeight.Bold), modifier = Modifier.alignByBaseline().padding(end = 6.dp))
            }
            V3Number(value ?: "—", if (value != null) unit else null, c.label, c.label, 26.sp, 15.sp, modifier = Modifier.alignByBaseline())
        }
    }
}

/**
 * 친구 초대 코드(STEP-XXXXXX · 추천 100 SUP) — 2026-11-03 사용자 결정 "베타 동안은 비활성화". 입장은 베타 초대 코드(0079)뿐이다.
 * 오픈 베타 · 정식 오픈에서 베타 코드를 없앨 때 이 값과 서버 설정 invite_enabled 를 함께 켠다.
 */
object InviteFeature {
    const val ENABLED = false
}
