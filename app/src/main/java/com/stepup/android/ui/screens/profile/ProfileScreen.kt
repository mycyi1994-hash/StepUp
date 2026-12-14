package com.stepup.android.ui.screens.profile

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.ui.screens.records.RecordCrew
import kotlinx.coroutines.launch

/**
 * 내 정보 탭(2026-12-01 3판 — docs/redesign/profile-2026-12-01 01). 화면은 [ProfileHome], 러너 레벨 시트는 [RunnerLevelInfoSheet].
 * 알림함은 머리의 종, 설정은 머리의 톱니(앱 셸), 프로필 수정은 이름 옆 연필 · 사진, 내 러닝 기록은 최근 러닝의 "전체 보기".
 */
@Composable
fun ProfileScreen(
    onOpenWallet: () -> Unit = {},
    /** 내 러닝 기록 목록 */
    onOpenAnalytics: () -> Unit = {},
    /** 지난 러닝 하나의 기록 */
    onOpenRun: (Long) -> Unit = {},
    /** 프로필 수정 — 사진 · 닉네임 편집 화면 */
    onOpenProfileEdit: () -> Unit = {},
    onOpenAchievements: () -> Unit = {},
    onOpenPup: (() -> Unit)? = null,
    /** 편집 화면에서 닉네임을 실제로 저장하고 돌아왔다 — 짧은 안내를 한 번 보인다 */
    nicknameSaved: Boolean = false,
    onNicknameNoticeShown: () -> Unit = {},
    viewModel: ProfileViewModel = viewModel(factory = ProfileViewModel.Factory),
    achievementsModel: AchievementsViewModel = viewModel(factory = AchievementsViewModel.Factory),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val records by viewModel.records.collectAsStateWithLifecycle()
    val weekMeters by viewModel.weekMeters.collectAsStateWithLifecycle()
    val recent by viewModel.recent.collectAsStateWithLifecycle()
    val runnerLevel by viewModel.runnerLevel.collectAsStateWithLifecycle()
    val achievementList by achievementsModel.achievements.collectAsStateWithLifecycle()
    val achievementDates by achievementsModel.dates.collectAsStateWithLifecycle()
    // 크루 러닝 줄의 크루 이름 — 크루 목록(서버)에서. 모르는 크루면 "크루 러닝"
    val crews by remember { ServiceLocator.crewCards.cards }.collectAsStateWithLifecycle()
    var runnerInfo by rememberSaveable { mutableStateOf(false) }
    // LITE 계정으로 바꾸기 확인(2026-12-01 — 테스트 판에만)
    var liteOpen by rememberSaveable { mutableStateOf(false) }
    val liteScope = androidx.compose.runtime.rememberCoroutineScope()
    // 러너 레벨(0121) — 내 정보를 열 때 한 번 다시 읽는다
    LaunchedEffect(Unit) { viewModel.refreshRunnerLevel() }
    var notice by remember { mutableStateOf<String?>(null) }
    val savedText = stringResource(R.string.pe_saved_toast)
    // 받은 표시는 바로 지운다(다시 들어와도 한 번만) — 그러면 이 효과가 다시 시작되므로, 안내를 닫는 기다림은 따로 둔다
    LaunchedEffect(nicknameSaved) {
        if (nicknameSaved) {
            notice = savedText
            onNicknameNoticeShown()
        }
    }
    LaunchedEffect(notice) {
        if (notice != null) {
            kotlinx.coroutines.delay(2_600)
            notice = null
        }
    }

    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize()) {
            item {
                ProfileHome(
                    state = state,
                    records = records,
                    onRetryRecords = viewModel::retryRecords,
                    onEditProfile = onOpenProfileEdit,
                    onOpenRecords = onOpenAnalytics,
                    onOpenWallet = onOpenWallet,
                    weekMeters = weekMeters,
                    recent = recent,
                    crewOf = { id -> crews.firstOrNull { it.id == id }?.let { RecordCrew(it.name, it.bg) } },
                    onOpenRun = onOpenRun,
                    achievements = achievementList.takeIf { it.isNotEmpty() }?.let { list -> list.count { it.unlocked } to list.size },
                    recentMedals = com.stepup.android.domain.AchievementBook.recent(achievementList, achievementDates, 3),
                    runnerLevel = runnerLevel,
                    onOpenRunnerLevel = { runnerInfo = true },
                    onOpenAchievements = onOpenAchievements,
                    onOpenPup = onOpenPup,
                    onSwitchLite = if (com.stepup.android.domain.lite.LiteFeature.AVAILABLE) ({ liteOpen = true }) else null,
                )
            }
        }
        if (liteOpen) {
            com.stepup.android.ui.lite.LiteSwitchDialog(
                target = com.stepup.android.domain.lite.Edition.LITE,
                onConfirm = {
                    liteOpen = false
                    liteScope.launch { com.stepup.android.ui.lite.LiteSwitch.to(com.stepup.android.domain.lite.Edition.LITE) }
                },
                onDismiss = { liteOpen = false },
            )
        }
        // 러너 레벨 설명 — 서버 값이 사라지면(로그아웃 · 꺼짐) 시트도 닫힌다
        runnerLevel?.takeIf { runnerInfo }?.let { level ->
            RunnerLevelInfoSheet(level, onClose = { runnerInfo = false })
        }
        // 실제로 저장된 뒤 한 번만(2.6초)
        com.stepup.android.ui.components.BlueToast(
            notice, Modifier.align(Alignment.BottomCenter).padding(horizontal = 24.dp, vertical = 16.dp),
            tag = "profile-saved-notice",
        )
    }
}
