package com.stepup.android.ui.screens.community.crew

import androidx.compose.foundation.layout.Box
import androidx.compose.ui.semantics.semantics

import com.stepup.android.core.AppServices
import com.stepup.android.ui.components.asImageBitmap
import androidx.compose.ui.graphics.Color

import androidx.compose.ui.semantics.liveRegion

import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.stepUpRim

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material.icons.automirrored.outlined.Article
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.outlined.Groups
import androidx.compose.material.icons.outlined.ReportProblem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.IosShare
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.runtime.remember
import com.stepup.ui.res.*
import com.stepup.android.data.repo.CrewApplied
import com.stepup.android.domain.CrewApplicationStatus
import com.stepup.android.domain.CrewCard
import com.stepup.android.domain.CrewFooter
import com.stepup.android.domain.CrewProblem
import com.stepup.android.domain.CrewRole
import com.stepup.android.domain.CrewRules
import com.stepup.android.ui.experience.feedbackClickable

/** 상세에서 나가는 곳 */
class CrewDetailActions(
    val onBack: () -> Unit,
    val onOpenImage: () -> Unit,
    val onOpenLeader: (leaderId: String) -> Unit,
    val onOpenMembers: () -> Unit,
    val onOpenGoal: () -> Unit,
    /** 14 가입 신청 작성 */
    val onJoin: () -> Unit,
    /** 15 신청 내역 */
    val onOpenApplication: (Long) -> Unit,
    /** 18 · 19 결과 */
    val onOpenResult: (Long) -> Unit,
    /** 바로 가입 크루에 들어갔다 — 18 모양의 결과 */
    val onJoinedNow: () -> Unit,
    val onManage: () -> Unit,
    val onSettings: () -> Unit,
    val onReported: () -> Unit,
    /** 기존 크루 게시판 · 같이 달리기 대기실(멤버) */
    val onOpenBoard: () -> Unit,
    val onOpenLobby: () -> Unit,
    /** 66 → 목록 */
    val onList: () -> Unit,
    /** 크루 채팅(2026-09-29) — 멤버 · 크루장만(87 새 멤버 상세에서도) */
    val onOpenChat: () -> Unit = {},
)

/**
 * 크루 상세 — 방문자(08 · 70) · 가입 대기(20) · 멤버(21 · 87 · 86) · 크루장(76 · 89) · 모집 쉼(22) · 정원 마감(23).
 * 역할과 모집 상태를 따로 보고, 아래 큰 버튼 하나만 둔다. 처음 읽는 동안은 67, 해산 · 접근 불가는 66.
 */
@Composable
fun CrewDetailScreen(actions: CrewDetailActions, viewModel: CrewScreenViewModel) {
    val card by viewModel.card.collectAsStateWithLifecycle()
    val load by viewModel.load.collectAsStateWithLifecycle()
    val missing by viewModel.missing.collectAsStateWithLifecycle()
    val op by viewModel.op.collectAsStateWithLifecycle()
    var sheet by rememberSaveable { mutableStateOf("") }

    LaunchedEffect(op) {
        when {
            op.op == CrewOp.LEAVE && op.done -> { sheet = ""; viewModel.consumeOp() }
            op.op == CrewOp.REPORT && op.done -> { sheet = ""; viewModel.consumeOp(); actions.onReported() }
            op.op == CrewOp.APPLY && op.done -> {
                viewModel.consumeOp()
                val fromSheet = sheet == SHEET_JOIN
                if (fromSheet) sheet = ""
                when (val applied = op.applied()) {
                    CrewApplied.Member -> actions.onJoinedNow()
                    // 시트에서 보낸 신청은 이 화면에 남는다 — 아래 버튼이 "크루장이 확인하고 있어요"(crew-04)
                    is CrewApplied.Pending -> if (!fromSheet) actions.onOpenApplication(applied.applicationId)
                    is CrewApplied.Declined -> actions.onOpenResult(applied.applicationId)
                    CrewApplied.Canceled, null -> Unit
                }
            }
        }
    }

    val current = card
    when {
        missing -> CrewMissingPage(actions.onBack, actions.onList)
        current == null && load is CrewLoad.Failed -> CrewDetailFailed(actions.onBack) { viewModel.reload() }
        current == null -> CrewDetailLoading(actions.onBack)
        // 2026-12-01 함께 뛰기 리디자인 — 크루 보기(crew-02) · 가입 신청 시트(crew-03) · 확인 기다림(crew-04)
        else -> CrewDetailV3Content(
            card = current,
            words = rememberCrewWords(),
            onBack = actions.onBack,
            // 크루 초대 공유(13차 S-410 — 리디자인에서 빠졌던 것을 되살림): 카드 미리보기 · 보낼 곳 · 링크 복사
            onShare = { sheet = SHEET_SHARE },
            onMore = { sheet = if (current.role == CrewRole.OWNER) { actions.onSettings(); "" } else SHEET_MENU },
            onMembers = actions.onOpenMembers,
            banner = current.unseenResult?.let { result ->
                {
                    com.stepup.android.ui.screens.walk.CrewV3Card(
                        Modifier.testTag("crew-detail-result"), onClick = { current.myApplicationId?.let(actions.onOpenResult) },
                    ) {
                        Text(
                            stringResource(if (result == CrewApplicationStatus.APPROVED) Res.string.crew_result_banner_approved else Res.string.crew_result_banner_declined, current.name),
                            style = com.stepup.android.ui.screens.walk.v3Text(16.sp, com.stepup.android.ui.screens.walk.crewV3Ink().label, FontWeight.Bold),
                            modifier = Modifier.padding(horizontal = 20.dp, vertical = 16.dp),
                        )
                    }
                }
            },
            activity = if (current.role == CrewRole.MEMBER || current.role == CrewRole.OWNER) {
                {
                    com.stepup.android.ui.screens.walk.CrewV3Card {
                        com.stepup.android.ui.screens.walk.CrewV3Rows(
                            listOf(
                                com.stepup.android.ui.screens.walk.CrewV3Row(stringResource(Res.string.chat_row_crew_chat), "", onClick = actions.onOpenChat, tag = "crew-detail-chat"),
                                com.stepup.android.ui.screens.walk.CrewV3Row(stringResource(Res.string.crew_detail_lobby), "", onClick = actions.onOpenLobby, tag = "crew-detail-lobby"),
                                com.stepup.android.ui.screens.walk.CrewV3Row(stringResource(Res.string.crew_detail_board), "", onClick = actions.onOpenBoard, tag = "crew-detail-board"),
                            ),
                        )
                    }
                }
            } else null,
            footer = {
                CrewDetailFooterV3(
                    current, busy = op.running,
                    onApply = { sheet = SHEET_JOIN },
                    onJoinNow = { viewModel.apply() },
                    onPending = { current.myApplicationId?.let(actions.onOpenApplication) },
                    onMembers = actions.onOpenMembers,
                    onManage = actions.onManage,
                )
            },
        )
    }
    if (sheet == SHEET_JOIN && current != null) {
        val message by viewModel.message.collectAsStateWithLifecycle()
        CrewJoinSheetV3(
            crewName = current.name, message = message, onMessage = viewModel::setMessage,
            busy = op.op == CrewOp.APPLY && op.running, failed = op.op == CrewOp.APPLY && op.problem != null,
            onSend = { viewModel.apply() },
            onDismiss = { if (!op.running) { sheet = ""; if (op.op == CrewOp.APPLY) viewModel.consumeOp() } },
        )
    }

    when (sheet) {
        SHEET_LEVEL -> current?.let { CrewLevelSheet(it) { sheet = "" } }
        SHEET_SHARE -> current?.let { CrewInviteShareSheet(it, onDismiss = { sheet = "" }) }
        SHEET_MENU -> current?.let { crew ->
            if (crew.role == CrewRole.MEMBER) {
                CrewMenuSheet(
                    stringResource(Res.string.crew_menu_member_title),
                    listOf(
                        CrewMenuItem(stringResource(Res.string.crew_menu_members), "crew-menu-members") { sheet = ""; actions.onOpenMembers() },
                        CrewMenuItem(stringResource(Res.string.crew_menu_report_member), "crew-menu-report") { sheet = SHEET_REPORT },
                        CrewMenuItem(stringResource(Res.string.crew_menu_leave), "crew-menu-leave", warn = true) { sheet = SHEET_LEAVE },
                    ),
                    onDismiss = { sheet = "" },
                    tag = "crew-member-menu",
                )
            } else {
                CrewMenuSheet(
                    stringResource(Res.string.crew_menu_visitor_title),
                    listOf(
                        CrewMenuItem(stringResource(Res.string.crew_menu_members_short), "crew-menu-members", icon = Icons.Outlined.Groups) { sheet = ""; actions.onOpenMembers() },
                        CrewMenuItem(stringResource(Res.string.crew_menu_report), "crew-menu-report", icon = Icons.Outlined.ReportProblem) { sheet = SHEET_REPORT },
                    ),
                    onDismiss = { sheet = "" },
                    tag = "crew-visitor-menu",
                )
            }
        }
        SHEET_REPORT -> CrewReportSheet(
            busy = op.op == CrewOp.REPORT && op.running,
            failed = op.op == CrewOp.REPORT && op.problem != null,
            onSend = { reason, note -> viewModel.report(reason, note) },
            onDismiss = { if (!op.running) { sheet = ""; if (op.op == CrewOp.REPORT) viewModel.consumeOp() } },
        )
        SHEET_LEAVE -> current?.let { crew ->
            CrewConfirmSheet(
                title = stringResource(Res.string.crew_leave_title, crew.name),
                body = stringResource(Res.string.crew_leave_body),
                confirm = stringResource(Res.string.crew_menu_leave),
                danger = true,
                busy = op.op == CrewOp.LEAVE && op.running,
                error = if (op.op == CrewOp.LEAVE && op.problem != null) stringResource(Res.string.crew_action_failed) else null,
                tag = "crew-leave",
                onConfirm = { viewModel.leave() },
                onDismiss = { if (!op.running) { sheet = ""; if (op.op == CrewOp.LEAVE) viewModel.consumeOp() } },
            )
        }
    }
}

private const val SHEET_LEVEL = "level"
private const val SHEET_MENU = "menu"
private const val SHEET_REPORT = "report"
private const val SHEET_LEAVE = "leave"
private const val SHEET_JOIN = "join"
private const val SHEET_SHARE = "share"

/**
 * 크루 상세 본문 — UI 최종 통합안 `crewdetail`. 위 사진 포스터(크루 사진, 없으면 활동 지역 사진 · 유리 원 버튼 ← · 공유 · ⋯) 아래쪽에
 * 이름 · 한 줄 소개 → 멤버 · 크루 레벨 · 이번 주 거리 → 크루장 메모 → 정보 묶음(정기 모임 · 한 번에 · 크루장 · 멤버) →
 * 함께 달린 목표 → (멤버 · 크루장) 크루 활동 묶음(크루 채팅 · 크루 러닝 · 게시판) → 아래 설명 한 줄과 큰 버튼 하나.
 */
@Composable
private fun CrewDetailContent(
    card: CrewCard,
    actions: CrewDetailActions,
    busy: Boolean,
    joinFailed: Boolean,
    onMore: () -> Unit,
    onLevel: () -> Unit,
    onJoinNow: () -> Unit,
) {
    val ink = crewInk()
    val c = com.stepup.android.ui.components.StepUpUi.colors
    val words = rememberCrewWords()
    // 13차 S-410 — 크루 초대는 공유 시트(카드 미리보기 · 보낼 곳 · 링크 복사)
    var sharing by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    if (sharing) CrewInviteShareSheet(card, onDismiss = { sharing = false })
    CrewPage(Modifier.testTag("crew-detail")) {
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())) {
            CrewPoster(card, onBack = actions.onBack, onImage = actions.onOpenImage, onMore = onMore,
                onShare = { sharing = true })
            card.unseenResult?.let { result ->
                Row(
                    Modifier.padding(horizontal = 16.dp).padding(top = 16.dp).fillMaxWidth().heightIn(min = 52.dp)
                        .clip(RoundedCornerShape(16.dp)).background(c.card).stepUpRim(RoundedCornerShape(16.dp), RimKind.Surface)
                        .feedbackClickable(role = Role.Button) { card.myApplicationId?.let(actions.onOpenResult) }
                        .padding(horizontal = 16.dp, vertical = 10.dp).testTag("crew-detail-result"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        stringResource(if (result == CrewApplicationStatus.APPROVED) Res.string.crew_result_banner_approved else Res.string.crew_result_banner_declined, card.name),
                        style = com.stepup.android.ui.components.StepUpUi.type.rowTitle, color = c.label, modifier = Modifier.weight(1f),
                    )
                    Icon(Icons.Filled.ChevronRight, null, tint = c.tertiaryLabel, modifier = Modifier.size(20.dp))
                }
            }
            // 멤버 · 크루 레벨 · 이번 주 거리 — 숫자를 누르면 멤버 목록 · 레벨 설명
            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp).padding(top = 20.dp)) {
                CrewStatCell(card.memberCount.toString(), stringResource(Res.string.ui_unit_people), stringResource(Res.string.crew_stat_members),
                    Modifier.weight(1f).testTag("crew-detail-members"), actions.onOpenMembers)
                CrewStatCell(card.level?.toString() ?: "—", null, stringResource(Res.string.crew_level_label),
                    Modifier.weight(1f).testTag("crew-detail-level"), onLevel)
                CrewStatCell("${com.stepup.android.domain.formatFixed((card.weekKm).toDouble(), 1)}", "km", stringResource(Res.string.crewhome_week_this),
                    Modifier.weight(1f), null)
            }
            val sub = words.subLine(card)
            if (sub.isNotEmpty()) {
                Text(sub, style = com.stepup.android.ui.components.StepUpUi.type.rowSubtitle, color = c.secondaryLabel,
                    modifier = Modifier.padding(horizontal = 20.dp).padding(top = 12.dp), maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            if (card.leaderNote.isNotBlank()) {
                Text(card.leaderNote, style = com.stepup.android.ui.components.StepUpUi.type.body, color = c.label,
                    modifier = Modifier.padding(horizontal = 20.dp).padding(top = 12.dp))
            }
            com.stepup.android.ui.components.GroupHeader(stringResource(Res.string.crew_detail_info))
            com.stepup.android.ui.components.GroupedList(
                rows = listOfNotNull(
                    { com.stepup.android.ui.components.NavListRow(Icons.Outlined.Schedule, stringResource(Res.string.crew_detail_meet), {},
                        value = words.scheduleShort(card.schedule)) },
                    words.onceLine(card)?.let { once ->
                        { com.stepup.android.ui.components.NavListRow(Icons.AutoMirrored.Filled.DirectionsRun, stringResource(Res.string.crew_detail_once), {}, value = once) }
                    },
                    { com.stepup.android.ui.components.NavListRow(Icons.Outlined.Person, stringResource(Res.string.crew_detail_leader_row),
                        { actions.onOpenLeader(card.leaderId) }, value = card.leaderName, modifier = Modifier.testTag("crew-detail-leader")) },
                    { com.stepup.android.ui.components.NavListRow(Icons.Outlined.Groups, stringResource(Res.string.crew_detail_members), actions.onOpenMembers,
                        value = stringResource(Res.string.crew_members_only, card.memberCount), modifier = Modifier.testTag("crew-detail-members-row")) },
                ),
            )
            CrewRules.progress(card)?.let { progress ->
                Column(
                    Modifier.padding(horizontal = 16.dp).padding(top = 16.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(c.card)
                        .stepUpRim(RoundedCornerShape(16.dp), RimKind.Surface)
                        .feedbackClickable(role = Role.Button, onClick = actions.onOpenGoal)
                        .padding(horizontal = 18.dp, vertical = 18.dp).testTag("crew-detail-goal"),
                ) {
                    Text(stringResource(Res.string.crew_goal_together, progress.goalKm), style = com.stepup.android.ui.components.StepUpUi.type.rowTitle, color = c.label)
                    Spacer(Modifier.height(12.dp))
                    CrewWeeklyLine(progress)
                }
            }
            // 94 멤버 · 크루장에게만 크루 활동 — 기존 크루 채팅 · 같이 달리기 대기실 · 크루 게시판
            if (card.role == CrewRole.MEMBER || card.role == CrewRole.OWNER) {
                com.stepup.android.ui.components.GroupHeader(stringResource(Res.string.crew_blue_activity))
                com.stepup.android.ui.components.GroupedList(
                    rows = listOf(
                        { com.stepup.android.ui.components.NavListRow(Icons.Outlined.ChatBubbleOutline, stringResource(Res.string.chat_row_crew_chat), actions.onOpenChat,
                            modifier = Modifier.testTag("crew-detail-chat")) },
                        { com.stepup.android.ui.components.NavListRow(Icons.AutoMirrored.Filled.DirectionsRun, stringResource(Res.string.crew_detail_lobby), actions.onOpenLobby,
                            value = stringResource(Res.string.crew_detail_lobby_hint), modifier = Modifier.testTag("crew-detail-lobby")) },
                        { com.stepup.android.ui.components.NavListRow(Icons.AutoMirrored.Outlined.Article, stringResource(Res.string.crew_detail_board), actions.onOpenBoard,
                            modifier = Modifier.testTag("crew-detail-board")) },
                    ),
                )
            }
            Spacer(Modifier.height(24.dp))
        }
        CrewDetailFooter(card, actions, busy, joinFailed, onJoinNow)
    }
}

/** 숫자 한 칸(시안 crewdetail 숫자 줄) — 누를 수 있으면 둥근 눌림 자리 */
@Composable
private fun CrewStatCell(value: String, unit: String?, label: String, modifier: Modifier, onClick: (() -> Unit)?) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    Column(
        modifier.clip(RoundedCornerShape(12.dp)).then(if (onClick != null) Modifier.feedbackClickable(role = Role.Button, onClick = onClick) else Modifier)
            .padding(horizontal = 6.dp, vertical = 4.dp),
    ) {
        com.stepup.android.ui.components.NumberWithUnit(value, unit = unit, style = com.stepup.android.ui.components.StepUpUi.type.numberStat.copy(fontSize = 40.sp))
        Text(label, style = com.stepup.android.ui.components.StepUpUi.type.caption, color = c.secondaryLabel, modifier = Modifier.padding(top = 4.dp), maxLines = 1)
    }
}

/** 크루 포스터(시안 393 × 360) — 크루 사진(올린 사진, 없으면 활동 지역 사진) · 아래로 어둡게 · 유리 원 버튼 · 이름 · 한 줄 소개 */
@Composable
private fun CrewPoster(card: CrewCard, onBack: () -> Unit, onImage: () -> Unit, onMore: () -> Unit, onShare: () -> Unit) {
    var bitmap by remember(card.id) { mutableStateOf<androidx.compose.ui.graphics.ImageBitmap?>(null) }
    LaunchedEffect(card.id, card.imageVer, card.hasImage) {
        bitmap = if (!card.hasImage) null else runCatching {
            com.stepup.android.core.AppServices.crewImage(card.id, card.imageVer)?.asImageBitmap()
        }.getOrNull()
    }
    val place = com.stepup.android.ui.background.rememberPlacePhoto(card.area, card.lat, card.lng, seed = "crew-${card.id}")
    val custom = com.stepup.android.ui.components.rememberBitmapPainter(bitmap)
    com.stepup.android.ui.components.PhotoCard(
        custom ?: place?.painter, colorFilter = if (custom != null) null else place?.colorFilter, height = 330.dp, radius = 0.dp,
        modifier = Modifier.feedbackClickable(role = Role.Image, onClick = onImage).testTag("crew-detail-image"),
    ) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            com.stepup.android.ui.components.BackButton(onBack, onPhoto = true)
            Spacer(Modifier.weight(1f))
            com.stepup.android.ui.components.CircleIconButton(Icons.Outlined.IosShare, stringResource(Res.string.crew_share), onShare, onPhoto = true,
                modifier = Modifier.testTag("crew-share"))
            com.stepup.android.ui.components.CircleIconButton(Icons.Rounded.MoreHoriz, stringResource(Res.string.common_more), onMore, onPhoto = true,
                modifier = Modifier.testTag("crew-more"))
        }
        Column(Modifier.align(Alignment.BottomStart).padding(start = 20.dp, end = 20.dp, bottom = 20.dp)) {
            Text(card.name, style = com.stepup.android.ui.components.StepUpUi.type.largeTitle.copy(fontSize = 32.sp), color = androidx.compose.ui.graphics.Color.White,
                maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.testTag("crew-detail-name"))
            if (card.tagline.isNotBlank()) {
                Text(card.tagline, style = com.stepup.android.ui.components.StepUpUi.type.rowSubtitle.copy(fontSize = 14.5.sp),
                    color = androidx.compose.ui.graphics.Color.White.copy(alpha = .8f), maxLines = 2, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 4.dp).testTag("crew-detail-tagline"))
            }
        }
    }
}

/** 크루 초대 공유(13차 S-410) — 보내는 글은 예전 그대로(이름 · 초대 링크 — 링크를 누르면 앱이 이 크루를 연다) */
@Composable
private fun CrewInviteShareSheet(card: CrewCard, onDismiss: () -> Unit) {
    val link = com.stepup.android.core.InviteLinks.crewLink(card.id)
    val text = stringResource(Res.string.crew_invite_message, card.name, link)
    val title = stringResource(Res.string.v13_crew_invite_title)
    val members = card.capacity?.let { stringResource(Res.string.crew_members_of, card.memberCount, it) }
        ?: stringResource(Res.string.v13_members_n, card.memberCount)
    val lines = listOfNotNull(card.area.takeIf { it.isNotBlank() }, members)
    com.stepup.android.ui.components.StepUpShareSheet(
        options = listOf(
            com.stepup.android.ui.components.ShareCardOption("crew", title) { ctx ->
                com.stepup.android.ui.components.ShareCards.invite(ctx, title, card.name, lines, null)
            },
        ),
        text = text, fileName = "StepUp-crew-${card.id.take(8)}", onDismiss = onDismiss, title = title, link = link,
    )
}

@Composable
private fun CrewInfoLine(label: String, value: String) {
    val ink = crewInk()
    Row(Modifier.fillMaxWidth().heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = ink.secondary, fontSize = 15.sp, modifier = Modifier.padding(end = 12.dp))
        Text(
            value, color = ink.text, fontSize = 17.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.End,
            modifier = Modifier.weight(1f), maxLines = 2, overflow = TextOverflow.Ellipsis,
        )
    }
}

/** 아래 한 줄 설명과 큰 버튼 하나 — 역할 · 모집 상태로 고른다(OWNER → MEMBER → PENDING → VISITOR) */
@Composable
private fun CrewDetailFooter(card: CrewCard, actions: CrewDetailActions, busy: Boolean, joinFailed: Boolean, onJoinNow: () -> Unit) {
    val footer = CrewRules.footer(card)
    val caption = stringResource(
        when (footer) {
            CrewFooter.APPLY -> Res.string.crew_footer_apply
            CrewFooter.JOIN_NOW -> Res.string.crew_footer_join_now
            CrewFooter.PAUSED -> Res.string.crew_footer_paused
            CrewFooter.FULL -> Res.string.crew_footer_full
            CrewFooter.PENDING -> Res.string.crew_footer_pending
            CrewFooter.MEMBER -> Res.string.crew_footer_member
            CrewFooter.OWNER -> Res.string.crew_footer_owner
            CrewFooter.OWNER_PAUSED -> Res.string.crew_footer_owner_paused
        },
    )
    // 93 바로 가입 실패 — 역할 · 인원은 그대로, 같은 버튼으로 다시
    val failedNow = joinFailed && footer == CrewFooter.JOIN_NOW
    CrewBottomBar(caption = if (failedNow) stringResource(Res.string.crew_join_now_failed) else caption, captionError = failedNow) {
        when (footer) {
            CrewFooter.APPLY -> CrewButton(stringResource(Res.string.crew_apply_button), actions.onJoin, Modifier.testTag("crew-detail-primary"))
            CrewFooter.JOIN_NOW -> CrewButton(stringResource(Res.string.crew_join_now_button), onJoinNow, Modifier.testTag("crew-detail-primary"), busy = busy)
            CrewFooter.PAUSED -> CrewButton(stringResource(Res.string.crew_paused_button), {}, Modifier.testTag("crew-detail-primary"), CrewButtonKind.DISABLED)
            CrewFooter.FULL -> CrewButton(stringResource(Res.string.crew_full_button), {}, Modifier.testTag("crew-detail-primary"), CrewButtonKind.DISABLED)
            CrewFooter.PENDING -> CrewButton(
                stringResource(Res.string.crew_pending_button),
                { card.myApplicationId?.let(actions.onOpenApplication) },
                Modifier.testTag("crew-detail-primary"),
            )
            CrewFooter.MEMBER -> CrewButton(stringResource(Res.string.crew_members_button), actions.onOpenMembers, Modifier.testTag("crew-detail-primary"))
            CrewFooter.OWNER, CrewFooter.OWNER_PAUSED ->
                CrewButton(stringResource(Res.string.crew_manage_button), actions.onManage, Modifier.testTag("crew-detail-primary"))
        }
    }
}

/** 67 상세 로딩 — 그림 · 인원 · 목표를 채우지 않고, 신청 동작은 정보를 확인한 뒤 켠다 */
@Composable
private fun CrewDetailLoading(onBack: () -> Unit) {
    val ink = crewInk()
    CrewPage(Modifier.testTag("crew-detail-loading")) {
        CrewTopBar(stringResource(Res.string.crew_title), onBack)
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = CrewGutter)) {
            Spacer(Modifier.height(12.dp))
            Row {
                CrewSkeletonBox(Modifier.size(96.dp), 18.dp)
                Column(Modifier.padding(start = 18.dp, top = 12.dp)) {
                    CrewSkeletonBox(Modifier.width(150.dp).height(22.dp), 8.dp)
                    Spacer(Modifier.height(16.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        CrewSkeletonBox(Modifier.width(60.dp).height(20.dp), 6.dp)
                        Spacer(Modifier.width(24.dp))
                        PeopleIcon(ink.secondary.copy(alpha = 0.5f), Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                        CrewSkeletonBox(Modifier.width(60.dp).height(12.dp), 6.dp)
                    }
                    Spacer(Modifier.height(14.dp))
                    CrewSkeletonBox(Modifier.width(180.dp).height(12.dp), 6.dp)
                }
            }
            Spacer(Modifier.height(32.dp))
            CrewSkeletonBox(Modifier.fillMaxWidth(0.84f).height(22.dp), 8.dp)
            Spacer(Modifier.height(12.dp))
            CrewSkeletonBox(Modifier.fillMaxWidth(0.95f).height(22.dp), 8.dp)
            Spacer(Modifier.height(24.dp))
            Column(Modifier.fillMaxWidth().crewPanel(ink, 16.dp).padding(18.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                CrewSkeletonBox(Modifier.fillMaxWidth().height(18.dp), 6.dp)
                CrewSkeletonBox(Modifier.fillMaxWidth().height(18.dp), 6.dp)
            }
            Spacer(Modifier.height(22.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                CrewSkeletonBox(Modifier.size(40.dp), 20.dp)
                Spacer(Modifier.width(12.dp))
                CrewSkeletonBox(Modifier.width(110.dp).height(14.dp), 6.dp)
            }
            Spacer(Modifier.height(22.dp))
            Column(Modifier.fillMaxWidth().crewPanel(ink, 16.dp).padding(18.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                CrewSkeletonBox(Modifier.fillMaxWidth(0.6f).height(18.dp), 6.dp)
                CrewSkeletonBox(Modifier.fillMaxWidth().height(12.dp), 6.dp)
            }
            Spacer(Modifier.height(24.dp))
        }
        CrewBottomBar(caption = stringResource(Res.string.crew_checking)) {
            CrewButton(stringResource(Res.string.crew_blue_loading), {}, Modifier.testTag("crew-detail-loading-button"), busy = true)
        }
    }
}

/**
 * 처음 읽기 실패(캐시 없음 · 일시 통신 실패) — 접근 불가(66)와 다르게 다시 읽기. 13차 S-436: 위 사진 자리(남색 면 · 이름 자리 막대)와
 * 그 아래 "불러오기 실패 · 다시 시도" 한 줄
 */
@Composable
private fun CrewDetailFailed(onBack: () -> Unit, onRetry: () -> Unit) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    CrewPage(Modifier.testTag("crew-detail-error")) {
        Box(
            Modifier.fillMaxWidth().height(240.dp)
                .background(com.stepup.android.ui.components.StopBrush.verticalGradient(listOf(Color(0xFF1B2C5C), Color(0xFF101A3A)))),
        ) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 4.dp)) {
                com.stepup.android.ui.components.BackButton(onBack, onPhoto = true)
            }
            Column(Modifier.align(Alignment.BottomStart).padding(start = 20.dp, bottom = 20.dp)) {
                Box(Modifier.size(width = 180.dp, height = 22.dp).clip(RoundedCornerShape(8.dp)).background(Color.White.copy(alpha = .16f)))
                Spacer(Modifier.height(8.dp))
                Box(Modifier.size(width = 120.dp, height = 12.dp).clip(RoundedCornerShape(6.dp)).background(Color.White.copy(alpha = .12f)))
            }
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 18.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(Res.string.v13_bag_load_failed), color = c.label, fontSize = 17.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f).semantics { liveRegion = androidx.compose.ui.semantics.LiveRegionMode.Polite })
            Text(stringResource(Res.string.bag_retry), color = c.accentText, fontSize = 14.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.clip(RoundedCornerShape(50)).background(c.fill).feedbackClickable(role = Role.Button, onClick = onRetry)
                    .padding(horizontal = 14.dp, vertical = 7.dp).testTag("crew-detail-retry"))
        }
    }
}

/** 66 크루 접근 불가 — 해산 · 비공개 · 권한 변경(원인을 모르면 해산으로 단정하지 않는 문구) */
@Composable
fun CrewMissingPage(onBack: () -> Unit, onList: () -> Unit) {
    val ink = crewInk()
    CrewPage(Modifier.testTag("crew-missing")) {
        CrewTopBar(stringResource(Res.string.crew_title), onBack)
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = CrewGutter),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.height(140.dp))
            CrewStateIcon(Icons.Outlined.Groups, Modifier.size(96.dp))
            Spacer(Modifier.height(26.dp))
            Text(stringResource(Res.string.crew_missing_title), style = crewTitleStyle(ink.text, 27.sp), textAlign = TextAlign.Center)
            Spacer(Modifier.height(14.dp))
            Text(stringResource(Res.string.crew_missing_body), color = ink.text, fontSize = 16.sp, lineHeight = 24.sp, textAlign = TextAlign.Center)
        }
        CrewBottomBar { CrewButton(stringResource(Res.string.crew_to_list), onList, Modifier.testTag("crew-missing-list")) }
    }
}

/** 실패의 까닭을 한 줄로 — 칸 오류가 아니면 일반 문구 */
@Composable
fun crewProblemText(problem: CrewProblem): String = stringResource(
    when (problem) {
        CrewProblem.NETWORK -> Res.string.crew_problem_network
        CrewProblem.SIGN_IN -> Res.string.crew_problem_signin
        CrewProblem.CREW_LIMIT -> Res.string.crew_problem_limit
        CrewProblem.CREW_MISSING -> Res.string.crew_missing_body
        CrewProblem.NOT_OWNER -> Res.string.crew_problem_not_owner
        // 해산이 막혔다 — 달리는 중인 크루 러닝이 끝난 뒤에(서버 0117)
        CrewProblem.CREW_RUNNING -> Res.string.tlf_crew_running
        else -> Res.string.crew_action_failed
    },
)
