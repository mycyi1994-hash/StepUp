package com.stepup.android.ui.screens.community.home

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.repo.HomeOutcome
import com.stepup.android.domain.CrewCard
import com.stepup.android.domain.CrewHomeSummary
import com.stepup.android.domain.CrewRules
import com.stepup.android.domain.CrewWeekMember
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.community.crew.CrewCoverV3
import com.stepup.android.ui.screens.community.crew.CrewStatsV3
import com.stepup.android.ui.screens.community.crew.CrewTitleV3
import com.stepup.android.ui.screens.walk.CrewV3
import com.stepup.android.ui.screens.walk.CrewV3Card
import com.stepup.android.ui.screens.walk.CrewV3Label
import com.stepup.android.ui.screens.walk.CrewV3Row
import com.stepup.android.ui.screens.walk.CrewV3Rows
import com.stepup.android.ui.screens.walk.PersonDot
import com.stepup.android.ui.screens.walk.crewV3Ink
import com.stepup.android.ui.screens.walk.v3Number
import com.stepup.android.ui.screens.walk.v3Text

/*
 * 내 크루 홈(2026-12-01 시안 crew-06) — 크루 보기와 같은 머리 · 이번 주 숫자 · 이번 주 많이 달린 크루원 → "크루 달리기 열기".
 * 채팅 · 다음 모임 · 공지 · 크루 달리기 목록 · 크루 관리는 크루원 아래 한 묶음으로 남긴다(예전 홈에서 갈 수 있던 곳).
 * 지역 순위(시안의 "2위 마포구 크루")는 서버에 없어 두지 않는다.
 */

@Composable
internal fun CrewHomeV3Content(
    crew: CrewCard,
    home: CrewHomeSummary,
    stale: Boolean,
    actions: CrewHomeActions,
    onMore: () -> Unit,
    onRetry: () -> Unit,
) {
    val ink = crewV3Ink()
    var members by remember(crew.id) { mutableStateOf<List<CrewWeekMember>?>(null) }
    LaunchedEffect(crew.id, home.weekKm) {
        val week = AppServices.crewHome.week(crew.id, null)
        if (week is HomeOutcome.Ok) members = week.value.members
    }
    Box(Modifier.fillMaxSize().background(ink.screen).testTag(if (home.owner) "crew-home-owner" else "crew-home")) {
        Column(Modifier.fillMaxSize()) {
            Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())) {
                CrewCoverV3(crew, actions.onBack, onMore)
                Spacer(Modifier.height(10.dp))
                CrewTitleV3(crew)
                Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
                    if (stale) {
                        Text(
                            stringResource(Res.string.crewhome_stale), style = v3Text(14.sp, StepUpUi.colors.live, FontWeight.SemiBold),
                            modifier = Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(RoundedCornerShape(10.dp))
                                .feedbackClickable(role = Role.Button, onClick = onRetry).padding(vertical = 12.dp).testTag("home-stale"),
                        )
                    }
                    Spacer(Modifier.height(16.dp))
                    CrewStatsV3(
                        listOfNotNull(
                            CrewRules.km(home.weekKm) to stringResource(Res.string.crew3_stat_week_km),
                            home.weekRunners.toString() to stringResource(Res.string.crew3_stat_week_runners),
                            home.progress?.let { "${it.percent}%" to stringResource(Res.string.crew3_stat_goal) },
                        ),
                        Modifier.feedbackClickable(role = Role.Button, onClick = actions.onWeek).testTag("home-week"),
                    )
                    val top = members?.filter { it.km > 0.0 }?.sortedByDescending { it.km }?.take(5).orEmpty()
                    if (top.isNotEmpty()) {
                        CrewV3Label(stringResource(Res.string.crew3_week_top))
                        CrewV3Card {
                            top.forEachIndexed { i, m ->
                                if (i > 0) Box(Modifier.padding(horizontal = 20.dp).fillMaxWidth().height(1.dp).background(ink.line))
                                Row(
                                    Modifier.fillMaxWidth().heightIn(min = 72.dp).feedbackClickable(role = Role.Button) { actions.onPerson(m.userId) }
                                        .padding(horizontal = 20.dp, vertical = 10.dp).testTag("home-top-${m.userId}"),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    PersonDot(m.userId, 46.dp)
                                    Spacer(Modifier.width(16.dp))
                                    Text(m.name, style = v3Text(17.sp, ink.label, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.weight(1f, fill = false))
                                    if (m.userId == home.ownerId) {
                                        Spacer(Modifier.width(8.dp))
                                        Text(stringResource(Res.string.crew3_leader), style = v3Text(12.sp, Color.White, FontWeight.Bold),
                                            modifier = Modifier.clip(RoundedCornerShape(50)).background(CrewV3.Violet).padding(horizontal = 8.dp, vertical = 2.dp))
                                    }
                                    Spacer(Modifier.weight(1f))
                                    Text(stringResource(Res.string.crew3_km, CrewRules.km(m.km)), style = v3Number(19.sp, ink.label))
                                }
                            }
                        }
                    }
                    CrewV3Label(stringResource(Res.string.crew3_home_more))
                    CrewV3Card {
                        CrewV3Rows(
                            listOfNotNull(
                                CrewV3Row(stringResource(Res.string.chat_row_crew_chat), if (home.unread > 0) home.unread.toString() else "", onClick = actions.onChat,
                                    tag = "home-chat"),
                                home.meeting?.let { meeting ->
                                    CrewV3Row(stringResource(Res.string.crewhome_next), meeting.title, onClick = { actions.onMeeting(meeting.id) }, tag = "home-meeting")
                                },
                                CrewV3Row(stringResource(Res.string.crew3_runs_title), "", onClick = actions.onLobby, tag = "home-lobby"),
                                home.notice?.let { notice ->
                                    CrewV3Row(stringResource(Res.string.crew3_notice), notice.title, onClick = { actions.onNotice(notice.id) }, tag = "home-notice")
                                },
                                CrewV3Row(stringResource(Res.string.crew_detail_members), stringResource(Res.string.crew3_members_n, home.memberCount),
                                    onClick = actions.onMembers, tag = "home-members"),
                                if (home.owner) CrewV3Row(stringResource(Res.string.crewhome_menu_manage), "", onClick = actions.onManage, tag = "home-manage") else null,
                            ),
                        )
                    }
                    Spacer(Modifier.height(16.dp))
                }
            }
            Box(Modifier.fillMaxWidth().safeDrawingPadding().padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 12.dp)) {
                PrimaryButton(
                    stringResource(Res.string.crew3_open_title), actions.onOpenRun ?: actions.onLobby,
                    modifier = Modifier.fillMaxWidth().testTag("home-open-run"),
                )
            }
        }
    }
}
