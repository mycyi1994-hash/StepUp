package com.stepup.android.ui.screens.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.width
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.text.style.TextAlign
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
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.AppLocale
import com.stepup.android.core.AppTheme
import com.stepup.android.core.AppServices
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
 * 설정 첫 화면(설정 v1 01 → 파란 톤 v4 SET01 · SET29) — 러닝과 알림 · 앱 사용 · 계정과 도움말, 세 묶음의 짧은 목록.
 *
 * 줄마다 이름과 현재 값만 두고, 자세한 설명은 들어간 화면에서 한다. 프로필 수정과 지갑은 내 정보 첫 화면(러닝 패스)에
 * 그대로 있어 여기 다시 두지 않는다. 예전 설정 목록에 있던 알림함 · 업적 · 친구 초대 · 신체 정보 · 모드와 앱 정보(버전 ·
 * 데모 모드)는 지우지 않고 세 그룹 아래 "더 보기" · "앱 정보"로 옮겼다(덜 쓰는 기능은 안쪽으로).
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
    /** 업데이트 내역(2026-11-26 v12 S-338) — 「계정과 도움말」 맨 아래 줄 */
    onOpenUpdates: () -> Unit = {},
    onOpenInbox: () -> Unit = {},
    onOpenAchievements: () -> Unit = {},
    onOpenInvite: () -> Unit = {},
    onOpenBetaCodes: () -> Unit = {},
    onOpenBody: () -> Unit = {},
    onOpenMode: () -> Unit = {},
) {
    val goal by AppServices.userPrefs.dailyGoal.collectAsStateWithLifecycle(initialValue = null)
    val demo by AppServices.avatarRepository.demoMode.collectAsStateWithLifecycle(initialValue = false)
    val scope = rememberCoroutineScope()
    var goalOpen by rememberSaveable { mutableStateOf(false) }

    BluePage(title = stringResource(Res.string.profile_tab_settings), onBack = onBack) {
        item {
            BlueGroupLabel(stringResource(Res.string.set_group_running))
            BlueGroup {
                BlueNavRow(
                    stringResource(Res.string.set_goal), onClick = { goalOpen = true },
                    // 읽기 전에는 "—"(예시 숫자를 실제 목표처럼 보이지 않는다)
                    value = goal?.let { stringResource(Res.string.set_goal_value, "${com.stepup.android.domain.formatGrouped((it).toLong())}") } ?: "—",
                    modifier = Modifier.testTag("settings-goal"),
                )
                BlueNavRow(stringResource(Res.string.set_notifications), onClick = onOpenNotificationSettings,
                    modifier = Modifier.testTag("settings-notifications"))
                BlueNavRow(stringResource(Res.string.set_privacy), onClick = onOpenPrivacy,
                    modifier = Modifier.testTag("settings-privacy"))
            }
        }
        item {
            BlueGroupLabel(stringResource(Res.string.set_group_app))
            BlueGroup {
                BlueNavRow(stringResource(Res.string.set_language), onClick = onOpenLanguage,
                    value = languageValue(), modifier = Modifier.testTag("settings-language"))
                BlueNavRow(stringResource(Res.string.set_theme), onClick = onOpenTheme,
                    value = themeValue(AppTheme.mode), modifier = Modifier.testTag("settings-theme"))
                BlueNavRow(stringResource(Res.string.set_experience), onClick = onOpenExperience,
                    modifier = Modifier.testTag("settings-experience"))
            }
        }
        item {
            BlueGroupLabel(stringResource(Res.string.set_group_account))
            BlueGroup {
                BlueNavRow(stringResource(Res.string.set_connected), onClick = onOpenConnected,
                    modifier = Modifier.testTag("settings-connected"))
                BlueNavRow(stringResource(Res.string.set_support), onClick = onOpenSupport,
                    modifier = Modifier.testTag("settings-support"))
                BlueNavRow(stringResource(Res.string.pn_settings_row), onClick = onOpenUpdates,
                    modifier = Modifier.testTag("settings-updates"))
                // StepUp 평가하기 — 누르면 Play 스토어의 이 앱(리뷰 쓰는 곳). 언제든 스스로(2026-11-29)
                val rateContext = androidx.compose.ui.platform.LocalContext.current
                BlueNavRow(stringResource(Res.string.review_settings_row),
                    onClick = { com.stepup.android.ui.screens.review.openStoreReview(rateContext) },
                    modifier = Modifier.testTag("settings-rate"))
            }
        }
        // SET29 — 예전 설정 목록에만 있던 길(덜 쓰는 기능은 안쪽으로, 지우지 않는다)
        item {
            BlueGroupLabel(stringResource(Res.string.set_group_more))
            BlueGroup {
                BlueNavRow(stringResource(Res.string.settings_inbox), onClick = onOpenInbox,
                    modifier = Modifier.testTag("settings-inbox"))
                BlueNavRow(stringResource(Res.string.profile_achievements), onClick = onOpenAchievements,
                    modifier = Modifier.testTag("settings-achievements"))
                // 친구 초대(0036) — 베타 동안 멈춤(서버 0085 invite_enabled). 화면 · 길은 그대로 두고 줄만 숨긴다
                if (InviteFeature.ENABLED) {
                    BlueNavRow(stringResource(Res.string.invite_title), onClick = onOpenInvite, modifier = Modifier.testTag("settings-invite"))
                }
                // 베타 초대 코드(0079) — 비공개 · 공개 베타에서 코드를 만들 수 있는 사람에게만
                val access by com.stepup.android.core.AccessGate.state.collectAsState()
                if (access?.canIssue == true) {
                    BlueNavRow(stringResource(Res.string.beta_codes_title), onClick = onOpenBetaCodes, modifier = Modifier.testTag("settings-beta-codes"))
                }
                BlueNavRow(stringResource(Res.string.settings_body), onClick = onOpenBody, modifier = Modifier.testTag("settings-body"))
                BlueNavRow(stringResource(Res.string.settings_mode), onClick = onOpenMode, modifier = Modifier.testTag("settings-mode"))
            }
        }
        item {
            BlueGroupLabel(stringResource(Res.string.set_group_about))
            BlueGroup {
                // 데모 모드 — 서버 없이 화면을 둘러보는 모드. 새로 켜는 줄은 두지 않는다(2026-10-26 사용자 "데모 같은 말 다 빼") —
                // 예전에 켜 둔 사람만 끌 수 있게 켜져 있을 때만 보인다
                if (demo) {
                    BlueSwitchRow(
                        stringResource(Res.string.settings_demo), stringResource(Res.string.settings_demo_note), demo,
                        onCheckedChange = { on -> scope.launch { AppServices.avatarRepository.setDemoMode(on) } },
                        modifier = Modifier.testTag("settings-demo"),
                    )
                }
                // 실제 빌드 이름(시안의 1.0.0 은 예시)
                AboutLine(stringResource(Res.string.about_version), "StepUp " + com.stepup.android.core.AppBuild.VERSION_NAME)
                // 테스트 APK 에서만 — 운영 빌드에는 나타나지 않는다
                
                // 블록체인 안내는 블록체인 기능이 있는 판에만(스토어 판은 WEB3 = false)
                if (com.stepup.android.core.AppBuild.WEB3) AboutLine(stringResource(Res.string.about_network), stringResource(Res.string.about_network_value))
            }
        }
    }

    if (goalOpen) {
        DailyGoalSheet(onDismiss = { goalOpen = false })
    }
}

@Composable
private fun languageValue(): String = when (AppLocale.tag) {
    "en" -> "English"
    "ko" -> "한국어"
    "zh" -> "中文"
    "ja" -> "日本語"
    else -> stringResource(Res.string.set_follow_device)
}

@Composable
fun themeValue(mode: ThemeMode): String = stringResource(
    when (mode) {
        ThemeMode.SYSTEM -> Res.string.set_follow_device
        ThemeMode.DARK -> Res.string.set_theme_dark
        ThemeMode.LIGHT -> Res.string.set_theme_light
    },
)

@Composable
private fun AboutLine(label: String, value: String) {
    val t = runTone()
    Row(
        Modifier.fillMaxWidth().background(blueListColors().face).heightIn(min = 60.dp)
            .padding(horizontal = 20.dp, vertical = 12.dp).semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(label, style = runTextStyle(18.sp, t.text, FontWeight.SemiBold), modifier = Modifier.weight(1f, fill = false))
        Spacer(Modifier.width(12.dp))
        Text(value, style = runTextStyle(15.sp, t.label, FontWeight.Medium), textAlign = TextAlign.End)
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
    save: suspend (Int) -> Int? = { goal ->
        val saved = AppServices.stepRepository.setDailyGoal(goal)
        // 서버가 바꾼 목표가 오늘부터인지 내일부터인지(goal_next) 다시 읽는다
        if (AppServices.serverEconomyOn) runCatching { AppServices.shoeRules.refreshBoxes() }
        saved
    },
) {
    val stored by AppServices.userPrefs.dailyGoal.collectAsStateWithLifecycle(initialValue = null)
    // 오늘의 보상(서버 0118) — 없으면(예전 서버 · 서버 없는 빌드) 예전 안내
    val daily by remember {
        if (AppServices.serverEconomyOn) AppServices.shoeRules.daily else kotlinx.coroutines.flow.MutableStateFlow(null)
    }.collectAsStateWithLifecycle()
    // 목표의 범위 · 단위 — 서버 규칙(shoe_rules_v4 "goal"). 못 읽었으면 4,000 ~ 20,000 · 500 단위
    val rule = remember { runCatching { AppServices.shoeRules.rules }.getOrNull() }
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
                shown = AppServices.userPrefs.dailyGoal.first()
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

    val t = runTone()
    BlueSheet(
        title = stringResource(Res.string.set_goal),
        onDismiss = onDismiss,
        modifier = Modifier.testTag("goal-sheet"),
        centered = true, compactTitle = true,
        actions = { RunButton(stringResource(Res.string.set_close), onDismiss, Modifier.testTag("goal-close")) },
    ) {
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            // 읽기 전엔 "—" — 기본값을 저장된 목표처럼 보이지 않는다
            RunNumber(
                current?.let { "${com.stepup.android.domain.formatGrouped((it).toLong())}" } ?: "—", size = 60.sp, color = t.cyan,
                valueTag = "goal-value",
            )
            Text(stringResource(Res.string.set_goal_steps), style = runTextStyle(18.sp, t.label, FontWeight.Medium),
                modifier = Modifier.padding(bottom = 10.dp))
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            // 한 번에 바꾸는 걸음 · 범위는 서버 규칙(ShoeRules.goal) 그대로 — 글자에 박지 않는다
            val step = "${com.stepup.android.domain.formatGrouped((rule.step).toLong())}"
            val decrease = stringResource(Res.string.set_goal_decrease, step)
            val increase = stringResource(Res.string.set_goal_increase, step)
            GoalStep(
                stringResource(Res.string.set_goal_minus, step), onClick = { change(-rule.step) },
                enabled = current != null && current > rule.min,
                modifier = Modifier.weight(1f).semantics { contentDescription = decrease }.testTag("goal-minus"),
            )
            GoalStep(
                stringResource(Res.string.set_goal_plus, step), onClick = { change(rule.step) },
                enabled = current != null && current < rule.max,
                modifier = Modifier.weight(1f).semantics { contentDescription = increase }.testTag("goal-plus"),
            )
        }
        Text(stringResource(Res.string.set_goal_range, "${com.stepup.android.domain.formatGrouped((rule.min).toLong())}", "${com.stepup.android.domain.formatGrouped((rule.max).toLong())}", "${com.stepup.android.domain.formatGrouped((rule.step).toLong())}"),
            style = runTextStyle(14.sp, t.label, FontWeight.Medium), textAlign = TextAlign.Center)
        // 계산 안내 — 기존 계산식의 예상이며 지급 확정이 아니다. 읽기 전엔 "—"
        BlueSheetDivider()
        GoalFact(stringResource(Res.string.set_goal_distance),
            current?.let { stringResource(Res.string.set_goal_distance_value, "${com.stepup.android.domain.formatFixed((RewardEconomy.distanceMeters(it) / 1000).toDouble(), 1)}") } ?: "—")
        BlueSheetDivider()
        GoalFact(stringResource(Res.string.set_goal_bonus),
            current?.let {
                stringResource(Res.string.dr_goal_day_bonus, com.stepup.android.domain.DailyRewardsBar.supText(RewardEconomy.goalBaseBonus(it)))
            } ?: "—")
        BlueSheetDivider()
        // 언제부터 — 서버 상태를 알면: 오늘 달렸으면 내일부터(오늘 목표 그대로), 아직이면 오늘부터. 서버가 내일 목표를 적었으면 그 값
        val today = com.stepup.android.domain.DailyRewards.gameDay(com.stepup.android.domain.epochMillis())
        val state = daily
        val note = when {
            failed -> stringResource(Res.string.set_goal_save_failed)
            state == null -> stringResource(Res.string.set_goal_note)
            !state.isFor(today) -> stringResource(Res.string.dr_goal_rule)
            state.goalNext != null -> stringResource(Res.string.dr_goal_next_saved, "${com.stepup.android.domain.formatGrouped((state.goalNext!!).toLong())}", "${com.stepup.android.domain.formatGrouped((state.goal).toLong())}")
            state.rewardStepsToday > 0 -> stringResource(Res.string.dr_goal_from_tomorrow_today, "${com.stepup.android.domain.formatGrouped((state.goal).toLong())}")
            else -> stringResource(Res.string.dr_goal_from_today)
        }
        Text(
            note,
            style = runTextStyle(15.sp, if (failed) t.dangerText else t.label, if (failed) FontWeight.SemiBold else FontWeight.Medium),
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite }.testTag("goal-note"),
        )
    }
}

/** −500 · +500 — 파란 테두리 칸. 끝값이면 누를 수 없다 */
@Composable
private fun GoalStep(label: String, onClick: () -> Unit, enabled: Boolean, modifier: Modifier = Modifier) {
    val t = runTone()
    val c = blueListColors()
    val shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp)
    Box(
        modifier.heightIn(min = 60.dp).clip(shape).background(c.face, shape)
            .border(1.5.dp, if (enabled) t.secondaryEdge else t.divider, shape)
            .feedbackClickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, style = runTextStyle(26.sp, if (enabled) t.text else t.muted, FontWeight.Bold))
    }
}

@Composable
private fun GoalFact(label: String, value: String) {
    val t = runTone()
    Row(Modifier.fillMaxWidth().heightIn(min = 40.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = runTextStyle(16.sp, t.text, FontWeight.SemiBold), modifier = Modifier.weight(1f))
        Text(value, style = runTextStyle(16.sp, t.text, FontWeight.Medium))
    }
}

/**
 * 친구 초대 코드(STEP-XXXXXX · 추천 100 SUP) — 2026-11-03 사용자 결정 "베타 동안은 비활성화". 입장은 베타 초대 코드(0079)뿐이다.
 * 오픈 베타 · 정식 오픈에서 베타 코드를 없앨 때 이 값과 서버 설정 invite_enabled 를 함께 켠다.
 */
object InviteFeature {
    const val ENABLED = false
}
