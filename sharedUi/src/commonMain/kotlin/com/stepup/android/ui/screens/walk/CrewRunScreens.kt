package com.stepup.android.ui.screens.walk

import com.stepup.android.ui.components.asImageBitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Chat
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material.icons.outlined.PeopleAlt
import androidx.compose.material.icons.outlined.LocationOn
import androidx.compose.material3.Icon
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.repo.ChatOutcome
import com.stepup.android.data.repo.ChatPhoto
import com.stepup.android.data.repo.Crew
import com.stepup.android.data.repo.CrewSyncState
import com.stepup.android.domain.ChatMessage
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunButtonKind
import com.stepup.android.ui.components.RunCard
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunSheetText
import com.stepup.android.ui.components.RunSpinner
import com.stepup.android.ui.components.RunStat
import com.stepup.android.ui.components.RunStatRow
import com.stepup.android.ui.components.RunSwitch
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpFonts
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch

/*
 * 크루 달리기(크루 달리기 v2 · 2026-10-16 전달본 CR03 · CR07 · CR14 · CR17 · CR19 · CR20 · CR21) — 시작 메뉴(U01)의 크루 달리기 입구,
 * 크루 선택, 준비 전 확인, 출발 확인, 크루에게 알리기, 크루에 기록 공유.
 *
 * 대기실(party_open)은 들어가는 순간 참가 · 생성을 일으킨다. 입구에서는 부르지 않고 "대기실 들어가기"를 눌러야만 연다.
 * 참가 없이 대기실을 들여다보는 서버 함수가 없어(CR02 · CR16 — 남은 연동) 준비 중인 대기실 · 이미 출발한 러닝은 입구에 보이지 않는다.
 * 알리기 · 공유는 보낸 뒤에만 "크루 채팅 보기"로 그 크루의 채팅방에 간다(보내기 전에 옮기지 않는다).
 */

/** 크루 달리기에서 마지막으로 고른 크루(CR19) — 앱이 켜져 있는 동안 */
object CrewRunChoice {
    val current = MutableStateFlow<String?>(null)
}

/** 크루 달리기 입구의 상태 */
sealed interface CrewEntryUi {
    data object Loading : CrewEntryUi
    data object SignIn : CrewEntryUi
    data class Failed(val reason: String) : CrewEntryUi
    /** 가입한 크루가 없다(CR14) */
    data object NoCrew : CrewEntryUi
    /** 고른 크루 — 가입한 크루가 여럿이면 바꿀 수 있다(CR19) */
    data class Ready(val crew: Crew, val crews: List<Crew>) : CrewEntryUi
}

/**
 * 크루 달리기 입구(U01 → 크루) — 가입한 크루가 없으면 CR14, 있으면 고른 크루(여럿이면 최근 고른 것)와 "대기실 들어가기".
 * 크루 목록은 서버에서 다시 받는다. 자동으로 가입 · 크루 생성 · 대기실 참가를 하지 않는다.
 */
@Composable
fun CrewRunEntryScreen(
    onBack: () -> Unit,
    onEnterLobby: (String) -> Unit,
    onFindCrew: () -> Unit,
    onCreateCrew: () -> Unit,
    onFreeRun: () -> Unit,
    onSignIn: () -> Unit,
    /** 크루 레벨 보기 — 내 크루 홈의 레벨 화면 */
    onLevels: (String) -> Unit = {},
    /** 크루 러닝 기록 · 오늘 기록 — 내 러닝 기록 */
    onHistory: () -> Unit = {},
    /** 크루장 — 크루 관리(가입 신청 · 멤버 · 크루 소개 · 해산) */
    onManage: (String) -> Unit = {},
) {
    val repo = AppServices.crewRepository
    val crews by repo.crews.collectAsStateWithLifecycle()
    val sync by repo.sync.collectAsStateWithLifecycle()
    val chosen by CrewRunChoice.current.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) { repo.refresh() }
    val joined = crews.filter { it.joined }
    val state = sync
    val ui = when {
        joined.isNotEmpty() -> CrewEntryUi.Ready(joined.firstOrNull { it.id == chosen } ?: joined.first(), joined)
        state == CrewSyncState.SignInRequired -> CrewEntryUi.SignIn
        state is CrewSyncState.Failed -> CrewEntryUi.Failed(state.reason)
        state == CrewSyncState.Ready -> CrewEntryUi.NoCrew
        else -> CrewEntryUi.Loading
    }
    var picking by rememberSaveable { mutableStateOf(false) }
    // 오늘 크루 러닝을 이미 했는지(0070, 하루 한 번 — 어느 크루에서든) — 고른 크루로 읽는다
    val pickedCrew = (ui as? CrewEntryUi.Ready)?.crew?.id
    val todayFlow = remember(pickedCrew) {
        pickedCrew?.let { AppServices.crewRun.today(it) } ?: kotlinx.coroutines.flow.flowOf(null)
    }
    val today by todayFlow.collectAsStateWithLifecycle(initialValue = pickedCrew?.let { AppServices.crewRun.todayNow(it) })
    LaunchedEffect(pickedCrew) { pickedCrew?.let { AppServices.crewRun.loadToday(it) } }
    // 진행 중인 대기실 수 — 보기만(들어가지 않는다). 읽지 못했으면 수를 두지 않는다(0 으로 보이지 않게)
    var roomsCount by remember(pickedCrew) { mutableStateOf<Int?>(null) }
    LaunchedEffect(pickedCrew) {
        val id = pickedCrew ?: return@LaunchedEffect
        roomsCount = (repo.rooms(id) as? com.stepup.android.data.remote.ServerResult.Ok)?.value?.let {
            com.stepup.android.domain.CrewRoomRules.ordered(it.rooms).size
        }
    }
    CrewRunEntryContent(
        today = today?.takeIf { it.isToday() },
        roomsCount = roomsCount,
        onLevels = { pickedCrew?.let(onLevels) },
        onHistory = onHistory,
        onManage = { pickedCrew?.let(onManage) },
        doneToday = today?.let { it.isToday() && it.mine.usedToday } == true,
        ui = ui, onBack = onBack,
        onEnter = { id ->
            CrewRunChoice.current.value = id
            onEnterLobby(id)
        },
        onChange = { picking = true }, onFindCrew = onFindCrew, onCreateCrew = onCreateCrew, onFreeRun = onFreeRun,
        onRetry = { scope.launch { repo.refresh() } }, onSignIn = onSignIn,
    )
    if (picking && ui is CrewEntryUi.Ready) {
        CrewPickSheet(
            ui.crews, ui.crew.id,
            onApply = {
                CrewRunChoice.current.value = it
                picking = false
            },
            onDismiss = { picking = false },
        )
    }
}

@Composable
fun CrewRunEntryContent(
    ui: CrewEntryUi,
    onBack: () -> Unit,
    onEnter: (String) -> Unit,
    onChange: () -> Unit,
    onFindCrew: () -> Unit,
    onCreateCrew: () -> Unit,
    onFreeRun: () -> Unit,
    onRetry: () -> Unit,
    onSignIn: () -> Unit,
    /** 오늘 크루 러닝을 이미 했다(0070) — 대기실에는 들어가지만 준비는 내일 */
    doneToday: Boolean = false,
    /** 오늘 크루 러닝(공용 내구도 · 레벨) — 읽지 못했으면 null(0 으로 꾸미지 않는다) */
    today: com.stepup.android.domain.CrewRunToday? = null,
    /** 진행 중인 대기실 수 — 모르면 null */
    roomsCount: Int? = null,
    onLevels: () -> Unit = {},
    onHistory: () -> Unit = {},
    /** 크루장만 보이는 크루 관리 줄 */
    onManage: () -> Unit = {},
) {
    val tag = when (ui) {
        CrewEntryUi.Loading -> "crew-entry-loading"
        CrewEntryUi.SignIn -> "crew-entry-sign-in"
        is CrewEntryUi.Failed -> "crew-entry-failed"
        CrewEntryUi.NoCrew -> "crew-entry-none"
        is CrewEntryUi.Ready -> "crew-entry"
    }
    CrewPage(
        title = stringResource(if (ui is CrewEntryUi.Ready) Res.string.crew5_home_header else Res.string.run_crew_title), onBack = onBack,
        badge = false, headerIcon = ui !is CrewEntryUi.Ready, modifier = Modifier.testTag(tag),
        bottom = {
            when (ui) {
                CrewEntryUi.Loading -> Unit
                CrewEntryUi.SignIn ->
                    FreeRunButton(stringResource(Res.string.run_cr_sign_in), onSignIn, Modifier.fillMaxWidth().testTag("crew-entry-sign-in-go"))
                is CrewEntryUi.Failed ->
                    FreeRunButton(stringResource(Res.string.run_rec_reload), onRetry, Modifier.fillMaxWidth().testTag("crew-entry-retry"))
                // CR14 — 찾기 · 만들기는 기존 크루 기능으로, 자유 러닝은 바로
                CrewEntryUi.NoCrew -> {
                    FreeRunButton(stringResource(Res.string.run_cr_find), onFindCrew, Modifier.fillMaxWidth().testTag("crew-entry-find"))
                    FreeRunButton(stringResource(Res.string.run_cr_create), onCreateCrew, Modifier.fillMaxWidth().testTag("crew-entry-create"),
                        kind = FreeButtonKind.Secondary)
                    CrewTextAction(stringResource(Res.string.run_cr_free), onFreeRun, Modifier.fillMaxWidth().testTag("crew-entry-free"),
                        center = true)
                }
                // 큰 버튼 하나 — 크루 러닝 시작(열린 대기실 목록), 오늘 이미 했으면 오늘 기록(01 · 61)
                is CrewEntryUi.Ready -> if (doneToday) {
                    FreeRunButton(stringResource(Res.string.crew5_home_today), onHistory, Modifier.fillMaxWidth().testTag("crew-entry-today"))
                } else {
                    FreeRunButton(stringResource(Res.string.crew5_home_start), { onEnter(ui.crew.id) },
                        Modifier.fillMaxWidth().testTag("crew-entry-enter"))
                }
            }
        },
    ) {
        val c = crewColors()
        when (ui) {
            CrewEntryUi.Loading -> Box(Modifier.fillMaxWidth().padding(top = 96.dp), contentAlignment = Alignment.Center) {
                RunSpinner(Modifier.size(40.dp))
            }
            CrewEntryUi.SignIn -> CrewEmpty(Icons.Outlined.PeopleAlt, stringResource(Res.string.run_cr_sign_in_title), null)
            is CrewEntryUi.Failed -> CrewEmpty(Icons.Outlined.CloudOff, stringResource(Res.string.run_cr_load_failed), null)
            // CR14 — 한 줄 안내와 아래 행동(찾기 · 만들기 · 자유 러닝)만
            CrewEntryUi.NoCrew -> CrewEmpty(Icons.Outlined.PeopleAlt, stringResource(Res.string.run_crew_none_title), null)
            // 01 크루 홈 — 크루 이름 · 레벨, 오늘 크루 내구도 · 다음 목표(듀얼 레일), 진행 중인 대기실 · 크루 러닝 기록
            is CrewEntryUi.Ready -> CrewHomeBody(
                ui, today = today, roomsCount = roomsCount, doneToday = doneToday,
                onChange = onChange, onRooms = { onEnter(ui.crew.id) }, onLevels = onLevels, onHistory = onHistory,
                onManage = onManage,
            )
        }
    }
}

/** 크루 홈(01) — 앱 바탕(APP_EXISTING) 위 듀얼 레일 두 장. 서버 값이 없으면 "—"(0 으로 꾸미지 않는다) */
@Composable
private fun CrewHomeBody(
    ui: CrewEntryUi.Ready,
    today: com.stepup.android.domain.CrewRunToday?,
    roomsCount: Int?,
    doneToday: Boolean,
    onChange: () -> Unit,
    onRooms: () -> Unit,
    onLevels: () -> Unit,
    onHistory: () -> Unit,
    onManage: () -> Unit,
) {
    val c = crewColors()
    Column {
        Spacer(Modifier.height(8.dp))
        val level = today?.crewLevel
        CrewBigTitle(
            ui.crew.name,
            when {
                today == null -> ui.crew.tagline.takeIf { it.isNotBlank() }
                level == null -> stringResource(Res.string.crew5_home_sub_new)
                ui.crew.tagline.isNotBlank() -> stringResource(Res.string.crew5_home_sub_level, level, ui.crew.tagline)
                else -> stringResource(Res.string.crew5_home_sub_level_only, level)
            },
            modifier = Modifier.testTag("crew-entry-card"),
        )
        if (ui.crews.size > 1) {
            // 고르기만 한다 — 대기실은 열지 않는다(CR19)
            CrewTextAction(stringResource(Res.string.run_crew_pick_other), onChange, Modifier.testTag("crew-entry-change"), chevron = true)
        }
        Spacer(Modifier.height(16.dp))
        // 오늘 크루 내구도 — 남은 / 총량(분모는 기여 합) · 오늘 참가한 사람 · 한국 자정 초기화
        val pool = today?.pool
        DualRailFrame(Modifier.fillMaxWidth().testTag("crew-home-pool")) {
            Column(Modifier.fillMaxWidth()) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(Res.string.crew5_pool_title), style = navyText(13.sp, LobbyInk.Sub, FontWeight.SemiBold), modifier = Modifier.weight(1f))
                    if (pool != null) LobbyChip(stringResource(Res.string.crew5_pool_today_n, pool.contributors))
                }
                Spacer(Modifier.height(14.dp))
                Row(verticalAlignment = Alignment.Bottom) {
                    Text(
                        pool?.let { poolNumber(it.remaining) } ?: "—",
                        style = navyText(46.sp, LobbyInk.Text, FontWeight.ExtraBold, 1.2f).copy(letterSpacing = (-1.5).sp),
                        modifier = Modifier.testTag("crew-home-pool-value"),
                    )
                    if (pool != null) {
                        Text(" / " + poolNumber(pool.total), style = navyText(17.sp, androidx.compose.ui.graphics.Color(0xFFC1DAED), FontWeight.Medium),
                            modifier = Modifier.padding(bottom = 9.dp))
                    }
                }
                Spacer(Modifier.height(10.dp))
                LobbyTrack(pool?.let { com.stepup.android.domain.CrewRunMath.fraction(it.remaining, it.total) } ?: 0f)
                Spacer(Modifier.height(12.dp))
                Text(
                    stringResource(if (today == null) Res.string.crew5_pool_unknown else Res.string.crew5_pool_reset),
                    style = navyText(14.sp, LobbyInk.Text, FontWeight.Medium),
                )
            }
        }
        Spacer(Modifier.height(20.dp))
        // 다음 목표 — 레벨이 오르는 크루 누적 거리까지(Lv.20 이면 최고)
        DualRailFrame(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).feedbackClickable(role = Role.Button, onClick = onLevels)
                .testTag("crew-home-goal"),
        ) {
            Column(Modifier.fillMaxWidth()) {
                val next = level?.plus(1)?.takeIf { it <= com.stepup.android.domain.CrewRunMath.LEVEL_MAX && today.nextLevelKm != null }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(Res.string.crew5_goal_title), style = navyText(13.sp, LobbyInk.Sub, FontWeight.SemiBold), modifier = Modifier.weight(1f))
                    if (level != null && next != null) LobbyChip(stringResource(Res.string.crew5_goal_step, level, next), kind = LobbyChipKind.Soft)
                }
                Spacer(Modifier.height(14.dp))
                Text(
                    when {
                        today == null -> "—"
                        next == null && level != null -> stringResource(Res.string.crew5_goal_max)
                        else -> stringResource(
                            Res.string.crew5_goal_left,
                            courseKm(com.stepup.android.domain.CrewRunMath.kmToNext(today.runKm, today.nextLevelKm) ?: 0.0),
                        )
                    },
                    style = navyText(28.sp, LobbyInk.Text, FontWeight.ExtraBold, 1.3f), modifier = Modifier.testTag("crew-home-goal-value"),
                )
                Spacer(Modifier.height(10.dp))
                LobbyTrack(
                    today?.let { com.stepup.android.domain.CrewRunMath.levelProgress(it.runKm, it.crewLevel, it.nextLevelKm, it.rules.levels) } ?: 0f,
                    level = true,
                )
                Spacer(Modifier.height(12.dp))
                Text(stringResource(Res.string.crew5_goal_levels) + "  ›", style = navyText(14.sp, LobbyInk.Text, FontWeight.Medium))
            }
        }
        Spacer(Modifier.height(20.dp))
        HomeLinkRow(stringResource(Res.string.crew5_home_rooms), roomsCount?.let { stringResource(Res.string.crew5_home_rooms_n, it) }, onRooms, "crew-home-rooms")
        CrewLine()
        HomeLinkRow(stringResource(Res.string.crew5_home_history), null, onHistory, "crew-home-history")
        // 크루장 — 크루 관리 바로가기(2026-10-24 사용자 "크루장이 할 수 있는 탭은 어디 있어?"). 기다리는 가입 신청이 있으면 수
        if (ui.crew.owned) {
            CrewLine()
            HomeLinkRow(
                stringResource(Res.string.crewhome_menu_manage),
                ui.crew.pendingCount.takeIf { it > 0 }?.let { stringResource(Res.string.crew_pending_badge, it) },
                onManage, "crew-home-manage",
            )
        }
        if (doneToday) {
            Spacer(Modifier.height(12.dp))
            CrewNote(stringResource(Res.string.crew_entry_done_today), tag = "crew-entry-done-today")
            Text(
                stringResource(Res.string.crew_entry_next), style = runTextStyle(13.sp, c.muted, FontWeight.Medium, 1.45f),
                modifier = Modifier.padding(top = 6.dp, start = 4.dp).testTag("crew-entry-next"),
            )
        }
        Spacer(Modifier.height(12.dp))
    }
}

/** 크루 홈의 한 줄 — 이름 · (값) · › */
@Composable
private fun HomeLinkRow(label: String, value: String?, onClick: () -> Unit, tag: String) {
    val c = crewColors()
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(RoundedCornerShape(10.dp)).feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(vertical = 10.dp, horizontal = 2.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = runTextStyle(15.sp, c.text, FontWeight.SemiBold), modifier = Modifier.weight(1f))
        if (value != null) Text(value, style = runTextStyle(15.sp, c.text, FontWeight.Bold))
        Text("  ›", style = runTextStyle(16.sp, c.muted, FontWeight.Bold))
    }
}

/**
 * 크루 화면 틀 — 남색 바탕 · 머리(크루 이름 · 배지) · 내용(넘김) · 아래 버튼. 버튼은 시스템 아래 영역 위에 선다.
 * [headerIcon] 이면 배지 대신 동그란 사람들 아이콘(제목이 이미 "크루 달리기"인 입구).
 */
@Composable
fun CrewPage(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    onBack: (() -> Unit)? = null,
    badge: Boolean = true,
    headerIcon: Boolean = false,
    bottom: (@Composable ColumnScope.() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val c = crewColors()
    Box(modifier.fillMaxSize().background(c.screen)) {
        Column(Modifier.fillMaxSize().safeDrawingPadding()) {
            CrewHeader(
                title, subtitle = subtitle, onBack = onBack, badge = badge,
                trailing = if (headerIcon) {
                    {
                        Box(Modifier.size(44.dp).clip(CircleShape).background(c.badge), contentAlignment = Alignment.Center) {
                            Icon(Icons.Outlined.PeopleAlt, contentDescription = null, tint = c.badgeInk, modifier = Modifier.size(22.dp))
                        }
                    }
                } else null,
            )
            Column(
                Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp),
                content = content,
            )
            if (bottom != null) {
                Column(
                    Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(top = 8.dp, bottom = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                    content = bottom,
                )
            }
        }
    }
}

/** 빈 상태 — 둥근 네모 아이콘 · 큰 제목 · 설명(가운데) */
@Composable
private fun CrewEmpty(icon: androidx.compose.ui.graphics.vector.ImageVector, title: String, body: String?) {
    val c = crewColors()
    Column(Modifier.fillMaxWidth().padding(top = 36.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.size(92.dp).clip(RoundedCornerShape(28.dp)).background(c.inset), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = null, tint = c.link, modifier = Modifier.size(46.dp))
        }
        Spacer(Modifier.height(24.dp))
        Text(
            title,
            style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.ExtraBold, fontSize = 26.sp, lineHeight = 1.35.em,
                letterSpacing = (-0.04).em, color = c.text),
            textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().semantics { heading() },
        )
        if (body != null) {
            Spacer(Modifier.height(10.dp))
            Text(body, style = runTextStyle(15.sp, c.label, FontWeight.Medium, 1.6f), textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth())
        }
    }
}

/** 크루 이름 줄 — 크루 표시(이니셜) · 큰 이름 · (한 줄 소개) */
@Composable
fun CrewTitleRow(name: String, monogram: String, tagline: String? = null) {
    val c = crewColors()
    Row(verticalAlignment = Alignment.CenterVertically) {
        CrewMark(monogram.ifBlank { initialsOf(name) }, 64.dp)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(
                name,
                style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.ExtraBold, fontSize = 25.sp, letterSpacing = (-0.03).em,
                    color = c.text),
                maxLines = 2, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { heading() }.testTag("crew-title"),
            )
            if (tagline != null) {
                Text(tagline, style = runTextStyle(14.sp, c.label, FontWeight.Medium), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

/** 내 크루 선택(CR19) — 가입한 크루 중 하나. 고르기만 하고 대기실은 열지 않는다 */
@Composable
fun CrewPickSheet(crews: List<Crew>, selected: String, onApply: (String) -> Unit, onDismiss: () -> Unit) {
    val c = crewColors()
    var pending by rememberSaveable { mutableStateOf(selected) }
    RunSheet(onDismiss = onDismiss, modifier = Modifier.testTag("crew-pick-sheet")) {
        CrewSheetTitle(stringResource(Res.string.run_crew_pick_title))
        Spacer(Modifier.height(14.dp))
        Column(
            Modifier.fillMaxWidth().heightIn(max = 340.dp).verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            crews.forEach { crew ->
                val on = pending == crew.id
                val shape = RoundedCornerShape(14.dp)
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 72.dp).clip(shape).background(if (on) c.selectedFace else c.card, shape)
                        .border(1.dp, if (on) c.selectedEdge else c.line, shape)
                        .feedbackClickable(role = Role.RadioButton, cue = FeedbackCue.Select, onClick = { pending = crew.id })
                        .semantics { this.selected = on }.padding(horizontal = 14.dp, vertical = 12.dp).testTag("crew-pick-${crew.id}"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    CrewMark(crew.monogram.ifBlank { initialsOf(crew.name) }, 44.dp)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(crew.name, style = runTextStyle(16.sp, c.text, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(
                            crew.area.takeIf { it.isNotBlank() }?.let { stringResource(Res.string.run_crew_pick_line, it, crew.memberCount) }
                                ?: stringResource(Res.string.run_cr_members, crew.memberCount),
                            style = runTextStyle(13.sp, c.label, FontWeight.Medium), maxLines = 1, overflow = TextOverflow.Ellipsis,
                        )
                    }
                    Spacer(Modifier.width(10.dp))
                    Box(
                        Modifier.size(20.dp).clip(CircleShape)
                            .then(if (on) Modifier.border(5.dp, c.selectedEdge, CircleShape).background(androidx.compose.ui.graphics.Color.White)
                            else Modifier.border(2.dp, c.muted, CircleShape)),
                    )
                }
            }
        }
        Spacer(Modifier.height(16.dp))
        FreeRunButton(stringResource(Res.string.run_crew_pick_apply), { onApply(pending) }, Modifier.fillMaxWidth().testTag("crew-pick-apply"))
    }
}

/**
 * 준비 전 확인(CR17) — 위치 사용(OS 권한)과 크루원에게 위치 공유(처음엔 끔 · 고른 대로 기억)는 따로. 허용은 OS 창을 띄울 뿐이고,
 * 돌아오면 다시 읽어 걸음 권한 · 정확한 위치가 있으면 GPS 가 잡히는지 본 뒤 준비한다(2026-10-16 — 위치 없이는 준비하지 않는다).
 * 위치 공유는 그대로 고를 수 있다. 나중에는 준비 전으로 남는다.
 * [v2] 가 false 면 예전 모습(번개러닝 대기실 — 번개 디자인은 그대로 둔다).
 */
@Composable
fun CrewReadyCheckSheet(
    locationAllowed: Boolean,
    share: Boolean,
    onShare: (Boolean) -> Unit,
    onAllow: () -> Unit,
    onLater: () -> Unit,
    v2: Boolean = true,
) {
    RunSheet(onDismiss = onLater, modifier = Modifier.testTag("crew-ready-check"), showClose = false) {
        if (v2) CrewReadyCheckBody(locationAllowed, share, onShare, onAllow, onLater)
        else FlashReadyCheckBody(locationAllowed, share, onShare, onAllow, onLater)
    }
}

@Composable
fun ColumnScope.CrewReadyCheckBody(
    locationAllowed: Boolean,
    share: Boolean,
    onShare: (Boolean) -> Unit,
    onAllow: () -> Unit,
    onLater: () -> Unit,
) {
    val c = crewColors()
    CrewSheetTitle(stringResource(Res.string.run_crew_check_title), body = stringResource(Res.string.run_crew_check_body))
    Spacer(Modifier.height(16.dp))
    CrewCard(padding = 16.dp) {
        Row(Modifier.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Outlined.LocationOn, contentDescription = null, tint = c.text, modifier = Modifier.size(22.dp))
            Spacer(Modifier.width(8.dp))
            Text(stringResource(Res.string.run_cr_check_location), style = runTextStyle(16.sp, c.text, FontWeight.SemiBold),
                modifier = Modifier.weight(1f))
            Text(
                stringResource(if (locationAllowed) Res.string.run_cr_check_allowed else Res.string.run_cr_check_needed),
                style = runTextStyle(14.sp, if (locationAllowed) c.ready else freeRunColors().dangerText, FontWeight.Bold),
                modifier = Modifier.testTag("crew-ready-check-location"),
            )
        }
        Text(stringResource(Res.string.run_crew_check_location_body), style = runTextStyle(13.sp, c.label, FontWeight.Normal, 1.45f),
            modifier = Modifier.padding(bottom = 12.dp))
    }
    Spacer(Modifier.height(8.dp))
    CrewToggleRow(
        stringResource(Res.string.run_crew_check_share), stringResource(Res.string.run_crew_check_share_body), share, onShare,
        "crew-ready-check-share",
    )
    Text(stringResource(Res.string.run_crew_check_note), style = runTextStyle(13.sp, c.muted, FontWeight.Normal, 1.45f),
        modifier = Modifier.fillMaxWidth().padding(top = 4.dp))
    Spacer(Modifier.height(16.dp))
    FreeRunButton(stringResource(Res.string.run_cr_check_allow), onAllow, Modifier.fillMaxWidth().testTag("crew-ready-check-allow"))
    Spacer(Modifier.height(10.dp))
    FreeRunButton(stringResource(Res.string.run_perm_later), onLater, Modifier.fillMaxWidth().testTag("crew-ready-check-later"),
        kind = FreeButtonKind.Secondary)
}

/** 번개러닝 대기실의 준비 전 확인 — 예전 모습 그대로(번개 디자인은 바꾸지 않는다) */
@Composable
private fun ColumnScope.FlashReadyCheckBody(
    locationAllowed: Boolean,
    share: Boolean,
    onShare: (Boolean) -> Unit,
    onAllow: () -> Unit,
    onLater: () -> Unit,
) {
    val t = runTone()
    RunSheetText(stringResource(Res.string.run_cr_check_title), body = stringResource(Res.string.run_cr_check_body))
    Spacer(Modifier.height(16.dp))
    RunCard(padding = PaddingValues(horizontal = 14.dp, vertical = 12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Outlined.LocationOn, contentDescription = null, tint = t.label, modifier = Modifier.size(26.dp))
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(stringResource(Res.string.run_cr_check_location), style = runTextStyle(16.sp, t.text, FontWeight.Bold))
                Text(stringResource(Res.string.run_cr_check_location_body), style = runTextStyle(12.sp, t.label))
            }
            Text(
                stringResource(if (locationAllowed) Res.string.run_cr_check_allowed else Res.string.run_cr_check_needed),
                style = runTextStyle(14.sp, if (locationAllowed) t.cyan else t.dangerText, FontWeight.Bold),
                modifier = Modifier.testTag("crew-ready-check-location"),
            )
        }
    }
    Spacer(Modifier.height(8.dp))
    RunCard(padding = PaddingValues(horizontal = 14.dp, vertical = 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Filled.Groups, contentDescription = null, tint = t.label, modifier = Modifier.size(26.dp))
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(stringResource(Res.string.run_cr_check_share), style = runTextStyle(16.sp, t.text, FontWeight.Bold))
                Text(stringResource(Res.string.run_cr_check_share_body), style = runTextStyle(12.sp, t.label))
            }
            RunSwitch(share, onShare, Modifier.testTag("crew-ready-check-share"))
        }
    }
    Text(stringResource(Res.string.run_cr_check_note), style = runTextStyle(12.sp, t.muted), modifier = Modifier.fillMaxWidth().padding(top = 8.dp))
    Spacer(Modifier.height(16.dp))
    RunButton(stringResource(Res.string.run_cr_check_allow), onAllow, Modifier.testTag("crew-ready-check-allow"))
    Spacer(Modifier.height(10.dp))
    RunButton(stringResource(Res.string.run_perm_later), onLater, Modifier.testTag("crew-ready-check-later"), kind = RunButtonKind.Secondary)
}

/**
 * 준비한 사람끼리 출발(CR07) — 준비 완료 · 준비 전 인원은 지금 방 상태 그대로(출발은 서버가 명단을 정한다).
 * [v2] 가 false 면 예전 모습(번개러닝 대기실).
 */
@Composable
fun CrewStartConfirmSheet(ready: Int, notReady: Int, onGo: () -> Unit, onWait: () -> Unit, v2: Boolean = true) {
    RunSheet(onDismiss = onWait, modifier = Modifier.testTag("crew-start-confirm"), showClose = false) {
        if (v2) CrewStartConfirmBody(ready, notReady, onGo, onWait) else FlashStartConfirmBody(ready, notReady, onGo, onWait)
    }
}

@Composable
fun ColumnScope.CrewStartConfirmBody(ready: Int, notReady: Int, onGo: () -> Unit, onWait: () -> Unit) {
    val c = crewColors()
    CrewSheetTitle(stringResource(Res.string.run_crew_go_title, ready), body = stringResource(Res.string.run_crew_go_body, notReady))
    Row(Modifier.fillMaxWidth().padding(vertical = 18.dp)) {
        for ((value, label, tag, accent) in listOf(
            Quad("$ready", stringResource(Res.string.run_cr_ready), "crew-start-ready", true),
            Quad("$notReady", stringResource(Res.string.run_cr_not_ready), "crew-start-not-ready", false),
        )) {
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    value,
                    style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.ExtraBold, fontSize = 40.sp,
                        color = if (accent) c.goal else c.text, letterSpacing = (-0.05).em),
                    modifier = Modifier.testTag(tag),
                )
                Text(label, style = runTextStyle(14.sp, c.label, FontWeight.Medium))
            }
        }
    }
    // 크루 러닝은 하루 한 번(0070) — 출발 전에 한 번 더 알린다. 함께 달린 사람만 세는 규칙(0120)이면 "출발 2분 뒤 확정"을 말하지 않는다
    // (인원은 기록을 올린 뒤 정해진다). 규칙을 아직 못 받았으면 기본값(함께 달린 사람만)으로 본다
    val together = com.stepup.android.ui.screens.items.rememberShoeRules().together.active
    Text(
        stringResource(if (together) Res.string.tb_start_once else Res.string.crew_start_once),
        style = runTextStyle(14.sp, c.label, FontWeight.Medium, 1.45f),
        modifier = Modifier.padding(bottom = 12.dp).testTag("crew-start-once"),
    )
    FreeRunButton(stringResource(Res.string.run_crew_go_n, ready), onGo, Modifier.fillMaxWidth().testTag("crew-start-go"))
    Spacer(Modifier.height(10.dp))
    FreeRunButton(stringResource(Res.string.run_crew_wait), onWait, Modifier.fillMaxWidth().testTag("crew-start-wait"),
        kind = FreeButtonKind.Secondary)
}

private data class Quad(val value: String, val label: String, val tag: String, val accent: Boolean)

/** 번개러닝 대기실의 출발 확인 — 예전 모습 그대로 */
@Composable
private fun ColumnScope.FlashStartConfirmBody(ready: Int, notReady: Int, onGo: () -> Unit, onWait: () -> Unit) {
    RunSheetText(
        stringResource(Res.string.run_cr_go_confirm_title, ready),
        body = stringResource(Res.string.run_cr_go_confirm_body, ready, notReady),
    )
    Spacer(Modifier.height(14.dp))
    RunStatRow(
        listOf(
            RunStat(stringResource(Res.string.run_cr_ready), "$ready", stringResource(Res.string.run_cr_people_unit), accent = true, tag = "crew-start-ready"),
            RunStat(stringResource(Res.string.run_cr_not_ready), "$notReady", stringResource(Res.string.run_cr_people_unit), tag = "crew-start-not-ready"),
        ),
        framed = true, valueSize = 32.sp,
    )
    Spacer(Modifier.height(16.dp))
    RunButton(stringResource(Res.string.run_cr_start_n, ready), onGo, Modifier.testTag("crew-start-go"))
    Spacer(Modifier.height(10.dp))
    RunButton(stringResource(Res.string.run_cr_wait_more), onWait, Modifier.testTag("crew-start-wait"), kind = RunButtonKind.Secondary)
}

/** 크루 채팅으로 보내기의 상태 — 보낸 뒤에는 다시 보내지 않는다(같은 요청 키로만 다시 시도) */
enum class CrewSend { Idle, Sending, Sent, Failed }

/**
 * 크루에게 알리기(CR20) — 보낼 곳(크루 채팅)과 내용을 먼저 보이고 "알림 보내기"를 눌러야만 보낸다.
 * 실패하면 같은 메시지(같은 요청 키)로 다시 보낸다 — 서버에는 하나만 남는다.
 * 보낸 뒤에만 [onOpenChat](그 크루의 채팅방)을 보인다 — null 이면 채팅으로 가지 않는다(곧 출발할 수 있는 준비 완료 참가자).
 */
@Composable
fun CrewNotifySheet(
    crewId: String,
    crewName: String,
    waiting: Int,
    onDismiss: () -> Unit,
    onOpenChat: (() -> Unit)? = null,
) {
    val chat = AppServices.crewChat
    val scope = rememberCoroutineScope()
    val body = stringResource(Res.string.run_cr_notify_message, crewName, waiting)
    // 보냈음은 화면을 돌려도 남긴다(다시 보내지 않게). 보내는 중에 화면이 다시 만들어졌으면 결과를 모르니 실패로 두고 다시 보내게 한다
    var state by rememberSaveable { mutableStateOf(CrewSend.Idle) }
    LaunchedEffect(Unit) { if (state == CrewSend.Sending) state = CrewSend.Failed }
    var pending by rememberSaveable(stateSaver = com.stepup.android.ui.screens.community.chat.ChatOutgoingSaver) { mutableStateOf<ChatMessage?>(null) }
    val text = pending?.body ?: body
    RunSheet(onDismiss = onDismiss, modifier = Modifier.testTag("crew-notify-sheet"), dismissible = state != CrewSend.Sending) {
        CrewNotifyBody(
            crewName, text, state,
            onSend = {
                if (state == CrewSend.Sending || state == CrewSend.Sent) return@CrewNotifyBody
                scope.launch {
                    state = CrewSend.Sending
                    val message = pending ?: chat.outgoing(crewId, text, null, null).also { pending = it }
                    state = if (chat.send(crewId, message, null) is ChatOutcome.Ok) CrewSend.Sent else CrewSend.Failed
                }
            },
            onCancel = onDismiss,
            onOpenChat = onOpenChat?.let { open -> { onDismiss(); open() } },
        )
    }
}

@Composable
fun ColumnScope.CrewNotifyBody(
    crewName: String,
    text: String,
    state: CrewSend,
    onSend: () -> Unit,
    onCancel: () -> Unit,
    onOpenChat: (() -> Unit)? = null,
) {
    val c = crewColors()
    CrewSheetTitle(stringResource(Res.string.run_cr_notify_title), body = stringResource(Res.string.run_crew_notify_body, crewName))
    Spacer(Modifier.height(14.dp))
    CrewCard(Modifier.testTag("crew-notify-preview"), padding = 16.dp) {
        Spacer(Modifier.height(8.dp))
        Text(crewName, style = runTextStyle(14.sp, c.label, FontWeight.Medium), maxLines = 1, overflow = TextOverflow.Ellipsis)
        Spacer(Modifier.height(6.dp))
        Text(text, style = runTextStyle(15.sp, c.text, FontWeight.Medium, 1.55f), modifier = Modifier.testTag("crew-notify-text"))
        Spacer(Modifier.height(10.dp))
    }
    when (state) {
        CrewSend.Sent -> CrewNote(stringResource(Res.string.run_cr_notify_sent), Modifier.padding(top = 10.dp),
            icon = Icons.Outlined.CheckCircle, tag = "crew-notify-sent")
        CrewSend.Failed -> CrewError(stringResource(Res.string.run_cr_send_failed), Modifier.padding(top = 10.dp), tag = "crew-notify-failed")
        else -> Unit
    }
    Spacer(Modifier.height(16.dp))
    if (state == CrewSend.Sent) {
        if (onOpenChat != null) {
            FreeRunButton(stringResource(Res.string.run_crew_open_chat), onOpenChat, Modifier.fillMaxWidth().testTag("crew-notify-chat"),
                icon = Icons.AutoMirrored.Outlined.Chat)
            Spacer(Modifier.height(10.dp))
        }
        FreeRunButton(stringResource(Res.string.common_close), onCancel, Modifier.fillMaxWidth().testTag("crew-notify-close"),
            kind = if (onOpenChat != null) FreeButtonKind.Secondary else FreeButtonKind.Primary)
    } else {
        FreeRunButton(stringResource(Res.string.run_cr_notify_send), onSend, Modifier.fillMaxWidth().testTag("crew-notify-send"),
            busy = state == CrewSend.Sending)
        Spacer(Modifier.height(10.dp))
        FreeRunButton(stringResource(Res.string.common_cancel), onCancel, Modifier.fillMaxWidth().testTag("crew-notify-cancel"),
            kind = FreeButtonKind.Secondary, enabled = state != CrewSend.Sending)
    }
}

/**
 * 크루에 기록 공유(CR21, 2026-10-16 크루 전달본) — 받는 크루(그 러닝의 크루 채팅) · 보낼 메시지 미리보기 하나 · 경로 포함(처음엔 끔).
 * 미리보기의 글은 보내는 글과 같은 값([text])이다. "크루 채팅에 보내기"를 눌러야만 보낸다. 경로를 켜면 공유 카드 그림(지도 · 경로)을
 * 함께 보내고(미리보기에도 그 그림), 끄면 그림 없이 글만 보낸다. 실패하면 같은 내용으로 다시 보낸다. 보낸 뒤에만 "크루 채팅 보기"([onOpenChat]).
 */
@Composable
fun CrewShareScreen(
    crewId: String,
    crewName: String,
    monogram: String,
    km: String,
    time: String,
    pace: String,
    card: suspend (Boolean) -> androidx.compose.ui.graphics.ImageBitmap?,
    hasRoute: Boolean,
    onClose: () -> Unit,
    onOpenChat: (() -> Unit)? = null,
) {
    val chat = AppServices.crewChat
    val scope = rememberCoroutineScope()
    var includeRoute by rememberSaveable { mutableStateOf(false) }
    var preview by remember { mutableStateOf<androidx.compose.ui.graphics.ImageBitmap?>(null) }
    var state by rememberSaveable { mutableStateOf(CrewSend.Idle) }
    // 보낸 것(요청 키 · 그림)은 다시 보낼 때 그대로 — 경로를 바꾸면 새 메시지로
    var pending by rememberSaveable(stateSaver = com.stepup.android.ui.screens.community.chat.ChatOutgoingPhotoSaver) { mutableStateOf<Pair<ChatMessage, ChatPhoto?>?>(null) }
    val text = stringResource(Res.string.run_cr_share_message, km, time, pace)
    var restored by remember { mutableStateOf(true) }
    LaunchedEffect(includeRoute) {
        // 보내는 중에 화면이 다시 만들어졌으면 결과를 모른다 — 실패로 두고 다시 보내게 한다
        if (restored && state == CrewSend.Sending) state = CrewSend.Failed
        // 보낼 것은 그림을 다시 그리기 전에 비운다 — 그리는 사이에 누른 공유하기(pending)를 나중에 지우지 않게
        if (!restored && state != CrewSend.Sent) {
            pending = null
            if (state == CrewSend.Failed) state = CrewSend.Idle
        }
        restored = false
        preview = null
        if (includeRoute) preview = card(true)
    }
    CrewShareContent(
        crewName = crewName, monogram = monogram, message = text, includeRoute = includeRoute,
        hasRoute = hasRoute, preview = preview, state = state,
        onRoute = { if (state != CrewSend.Sending && state != CrewSend.Sent) includeRoute = it },
        onShare = {
            if (state == CrewSend.Sending || state == CrewSend.Sent) return@CrewShareContent
            scope.launch {
                state = CrewSend.Sending
                val ready = pending ?: run {
                    val photo = if (includeRoute) (preview ?: card(true))?.let { chat.photoOf(it) } else null
                    chat.outgoing(crewId, text, null, photo) to photo
                }.also { pending = it }
                state = if (chat.send(crewId, ready.first, ready.second) is ChatOutcome.Ok) CrewSend.Sent else CrewSend.Failed
            }
        },
        onClose = onClose,
        onOpenChat = onOpenChat,
    )
}

@Composable
fun CrewShareContent(
    crewName: String,
    message: String,
    includeRoute: Boolean,
    hasRoute: Boolean,
    preview: androidx.compose.ui.graphics.ImageBitmap?,
    state: CrewSend,
    onRoute: (Boolean) -> Unit,
    onShare: () -> Unit,
    onClose: () -> Unit,
    monogram: String = "",
    onOpenChat: (() -> Unit)? = null,
) {
    val c = crewColors()
    // 보내는 동안에는 닫지 않는다(뒤로 · 시스템 뒤로) — 닫으면 보내기가 끊겨 같은 요청 키로 다시 보낼 수 없다
    com.stepup.android.ui.components.SystemBackHandler(enabled = state == CrewSend.Sending) {}
    CrewPage(
        title = stringResource(Res.string.run_crew_share_title), onBack = { if (state != CrewSend.Sending) onClose() },
        modifier = Modifier.testTag("crew-share"),
        bottom = {
            if (state == CrewSend.Sent) {
                if (onOpenChat != null) {
                    FreeRunButton(stringResource(Res.string.run_crew_open_chat), onOpenChat, Modifier.fillMaxWidth().testTag("crew-share-chat"),
                        icon = Icons.AutoMirrored.Outlined.Chat)
                }
                FreeRunButton(stringResource(Res.string.common_close), onClose, Modifier.fillMaxWidth().testTag("crew-share-close"),
                    kind = if (onOpenChat != null) FreeButtonKind.Secondary else FreeButtonKind.Primary)
            } else {
                // 취소는 뒤로 가기가 맡는다 — 큰 버튼은 보내기 하나
                FreeRunButton(stringResource(Res.string.run_crew_share_send), onShare, Modifier.fillMaxWidth().testTag("crew-share-send"),
                    icon = Icons.AutoMirrored.Outlined.Send, busy = state == CrewSend.Sending)
            }
        },
    ) {
        Spacer(Modifier.height(8.dp))
        // 받는 크루 — 이 러닝의 크루(출발할 때 적은 값). 다른 크루로 바꾸지 않는다
        Row(Modifier.fillMaxWidth().testTag("crew-share-target"), verticalAlignment = Alignment.CenterVertically) {
            CrewMark(monogram.ifBlank { initialsOf(crewName) }, 48.dp)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(crewName, style = runTextStyle(17.sp, c.text, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(stringResource(Res.string.run_crew_share_target), style = runTextStyle(14.sp, c.label))
            }
        }
        Spacer(Modifier.height(16.dp))
        // 미리보기 하나 — 보낼 글 그대로(전송하는 것과 같은 값), 경로를 켜면 실제로 만든 경로 그림. 보내지 않는 것을 넣지 않는다
        CrewCard(Modifier.testTag("crew-share-preview"), padding = 16.dp) {
            Spacer(Modifier.height(8.dp))
            Text(stringResource(Res.string.run_crew_share_message_label), style = runTextStyle(13.sp, c.label, FontWeight.Medium))
            Spacer(Modifier.height(6.dp))
            Text(message, style = runTextStyle(16.sp, c.text, FontWeight.SemiBold, 1.55f), modifier = Modifier.testTag("crew-share-text"))
            if (includeRoute) {
                Spacer(Modifier.height(10.dp))
                val image = preview
                if (image != null) {
                    Image(
                        image.asImageBitmap(), contentDescription = null, contentScale = ContentScale.Fit,
                        modifier = Modifier.fillMaxWidth().height(220.dp).clip(RoundedCornerShape(12.dp)).testTag("crew-share-image"),
                    )
                } else {
                    // 그림을 만드는 중 — 빈 자리만(가짜 그림을 두지 않는다)
                    Box(
                        Modifier.fillMaxWidth().height(220.dp).clip(RoundedCornerShape(12.dp)).background(c.inset)
                            .testTag("crew-share-image-loading"),
                        contentAlignment = Alignment.Center,
                    ) { RunSpinner(Modifier.size(32.dp)) }
                }
            }
            Spacer(Modifier.height(10.dp))
        }
        Spacer(Modifier.height(8.dp))
        // 경로가 없으면 켤 수 없다 — 왜인지 같은 자리에 적는다
        CrewToggleRow(
            stringResource(Res.string.run_crew_share_route),
            stringResource(if (hasRoute) Res.string.run_crew_share_route_body else Res.string.run_result_route_none),
            includeRoute, onRoute, "crew-share-route-toggle", Modifier.testTag("crew-share-route"),
            enabled = hasRoute && state != CrewSend.Sent && state != CrewSend.Sending,
        )
        when (state) {
            CrewSend.Sent -> CrewNote(stringResource(Res.string.run_cr_shared), Modifier.padding(top = 12.dp), icon = Icons.Outlined.CheckCircle,
                tag = "crew-share-sent")
            CrewSend.Failed -> CrewError(stringResource(Res.string.run_cr_send_failed), Modifier.padding(top = 12.dp), tag = "crew-share-failed")
            else -> Unit
        }
        Spacer(Modifier.height(12.dp))
    }
}
