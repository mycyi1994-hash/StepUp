package com.stepup.android.ui.lite

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.AppTheme
import com.stepup.android.core.AppServices
import com.stepup.android.domain.lite.Edition
import com.stepup.android.domain.lite.LiteFormat
import com.stepup.android.ui.components.BlueSheet
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunButtonKind
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.settings.GoalSheetBody
import com.stepup.android.ui.screens.settings.forgetAccountOnPhone
import com.stepup.android.ui.screens.settings.languageValue
import com.stepup.android.ui.screens.settings.socialAccountOf
import com.stepup.android.ui.screens.settings.themeValue
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * 라이트 설정(시안 20) — 계정 카드(스댕이 · 이름 · Google · LITE), 줄: 하루 러닝 목표 · 알림 · 언어 · 화면 테마 · 소리와 진동 ·
 * 개인정보와 약관 · 연결된 계정(로그아웃 · 계정 삭제) · 광고 없애기(잠금 → 22) · 도움말과 문의, 남은 자리 광고, 맨 아래 로그아웃.
 * 상세는 PRO 설정 화면을 그대로 연다(같은 기기 설정 · 같은 구글 계정 — 따로 만들지 않는다). 로그아웃은 PRO 와 같은 정리.
 */
@Composable
fun LiteSettingsScreen(onBack: () -> Unit, onOpen: (String) -> Unit) {
    // 라이트 목표 — 이 폰에만(프로 서버 목표 · 목표 보너스와 따로, 2026-12-01 점검: 예전엔 프로 목표 시트가 열려 프로 서버 목표를 바꿨다)
    val goal by remember { AppServices.userPrefs.liteDailyGoal }.collectAsStateWithLifecycle(initialValue = null)
    val name by remember { AppServices.userPrefs.nickname }.collectAsStateWithLifecycle(initialValue = "")
    var google by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        google = runCatching {
            AppServices.sessionHolder.isSignedIn() && socialAccountOf(AppServices.sessionHolder.currentUser()) != null
        }.getOrDefault(false)
    }
    var goalOpen by rememberSaveable { mutableStateOf(false) }
    var logoutOpen by rememberSaveable { mutableStateOf(false) }
    var loggingOut by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current

    LiteSettingsContent(
        name = name, google = google, goal = goal, language = languageValue(), theme = themeValue(AppTheme.mode),
        onBack = onBack, onGoal = { goalOpen = true }, onOpen = onOpen, onLogout = { logoutOpen = true },
    )
    if (goalOpen) LiteGoalSheet(goal, onDismiss = { goalOpen = false })
    if (logoutOpen) {
        val t = runTone()
        BlueSheet(
            title = stringResource(Res.string.set_logout_title), onDismiss = { if (!loggingOut) logoutOpen = false },
            dismissible = !loggingOut, showClose = !loggingOut, modifier = Modifier.testTag("lite-logout-sheet"),
            actions = {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    RunButton(stringResource(Res.string.set_cancel), { logoutOpen = false }, Modifier.weight(1f), kind = RunButtonKind.Secondary, enabled = !loggingOut)
                    RunButton(
                        stringResource(Res.string.set_logout),
                        {
                            if (!loggingOut) {
                                loggingOut = true
                                // 이 폰의 로그인 · 사본만 지운다(서버 기록은 그대로) — 판(LITE)은 그대로라 라이트 시작 화면으로 간다
                                scope.launch { withContext(NonCancellable) { forgetAccountOnPhone(context) } }
                            }
                        },
                        Modifier.weight(1f).testTag("lite-logout-confirm"), busy = loggingOut,
                    )
                }
            },
        ) {
            Text(stringResource(Res.string.set_logout_body), style = runTextStyle(16.sp, t.label, FontWeight.Medium, 1.5f))
        }
    }
}

/**
 * 라이트 하루 러닝 목표 시트 — 프로 목표 시트와 같은 본문(− · 숫자 · + · 거리로), SUP 칸 · 서버 안내 없이. 이 폰에만 적는다
 * (UserPrefs.liteDailyGoal — 서버로 보내지 않는다). 범위 · 단위는 4,000 ~ 20,000 · 500
 */
@Composable
private fun LiteGoalSheet(stored: Int?, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    val rule = com.stepup.android.domain.GoalRule.FALLBACK
    var shown by rememberSaveable { mutableStateOf<Int?>(null) }
    val current = shown ?: stored
    fun change(delta: Int) {
        val base = current ?: return
        val next = rule.fit(base + delta)
        if (next == base) return
        shown = next
        scope.launch { AppServices.userPrefs.setLiteDailyGoal(next) }
    }
    BlueSheet(
        title = stringResource(Res.string.set_goal), onDismiss = onDismiss, modifier = Modifier.testTag("lite-goal-sheet"),
        compactTitle = true,
        actions = { RunButton(stringResource(Res.string.common_ok), onDismiss, Modifier.testTag("goal-close")) },
    ) {
        GoalSheetBody(current, rule, note = "", failed = false, onMinus = { change(-rule.step) }, onPlus = { change(rule.step) }, rewardFact = false)
    }
}

/** 설정 — 상태 없는 그림. [goal] 은 읽기 전 null */
@Composable
fun LiteSettingsContent(
    name: String,
    google: Boolean,
    goal: Int?,
    language: String,
    theme: String,
    onBack: () -> Unit = {},
    onGoal: () -> Unit = {},
    onOpen: (String) -> Unit = {},
    onLogout: () -> Unit = {},
    ads: Boolean = LiteAds.PLACEHOLDER,
) {
    val c = Lite.colors
    Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.navigationBars).testTag("lite-settings")) {
        LiteHeader(stringResource(Res.string.profile_tab_settings), onBack)
        LiteFillColumn(Modifier.weight(1f)) {
            LiteCard(Modifier.fillMaxWidth()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    LitePupBadge(48.dp, ring = 3.dp)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(
                            name.ifBlank { stringResource(Res.string.me_default_name) }, style = liteText(16.sp, c.text, FontWeight.SemiBold),
                            maxLines = 1, overflow = TextOverflow.Ellipsis,
                        )
                        if (google) Text("Google", style = liteText(12.sp, c.label, FontWeight.SemiBold))
                    }
                    EditionBadge(Edition.LITE, large = false)
                }
            }
            Spacer(Modifier.height(10.dp))
            LiteCard(Modifier.fillMaxWidth()) {
                LiteLinkRow(
                    stringResource(Res.string.set_goal), onGoal, "lite-settings-goal",
                    value = goal?.let { stringResource(Res.string.set_goal_value, LiteFormat.count(it.toLong())) } ?: "—",
                )
                LiteRowDivider()
                LiteLinkRow(stringResource(Res.string.set_notifications), { onOpen(LiteRoutes.SETTINGS_NOTIFICATIONS) }, "lite-settings-notifications")
                LiteRowDivider()
                LiteLinkRow(stringResource(Res.string.set_language), { onOpen(LiteRoutes.SETTINGS_LANGUAGE) }, "lite-settings-language", value = language)
                LiteRowDivider()
                LiteLinkRow(stringResource(Res.string.set_theme), { onOpen(LiteRoutes.SETTINGS_THEME) }, "lite-settings-theme", value = theme)
                LiteRowDivider()
                LiteLinkRow(stringResource(Res.string.set_experience), { onOpen(LiteRoutes.SETTINGS_EXPERIENCE) }, "lite-settings-experience")
                LiteRowDivider()
                LiteLinkRow(stringResource(Res.string.set_privacy), { onOpen(LiteRoutes.SETTINGS_PRIVACY) }, "lite-settings-privacy")
                LiteRowDivider()
                LiteLinkRow(stringResource(Res.string.set_connected), { onOpen(LiteRoutes.SETTINGS_CONNECTED) }, "lite-settings-connected")
                LiteRowDivider()
                LiteLinkRow(stringResource(Res.string.lsh_noads_title), { onOpen(LiteRoutes.NOADS) }, "lite-settings-noads")
                LiteRowDivider()
                LiteLinkRow(stringResource(Res.string.set_support), { onOpen(LiteRoutes.SETTINGS_SUPPORT) }, "lite-settings-support")
            }
            if (ads) {
                Spacer(Modifier.height(10.dp))
                LiteAdSlot(Modifier.weight(1f), minHeight = 110.dp)
            } else {
                Spacer(Modifier.weight(1f))
            }
            Box(
                Modifier.fillMaxWidth().heightIn(min = 56.dp).feedbackClickable(cue = FeedbackCue.Tap, onClick = onLogout)
                    .testTag("lite-settings-logout"),
                contentAlignment = Alignment.Center,
            ) {
                Text(stringResource(Res.string.set_logout), style = liteText(15.sp, c.label, FontWeight.SemiBold))
            }
            Spacer(Modifier.height(8.dp))
        }
    }
}
