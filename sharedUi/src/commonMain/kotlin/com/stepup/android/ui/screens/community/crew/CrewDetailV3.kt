package com.stepup.android.ui.screens.community.crew

import com.stepup.android.ui.components.RunBackButton
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.outlined.IosShare
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.CrewCard
import com.stepup.android.domain.CrewFooter
import com.stepup.android.domain.CrewRules
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.walk.CrewEmblem
import com.stepup.android.ui.screens.walk.CrewV3
import com.stepup.android.ui.screens.walk.CrewV3Card
import com.stepup.android.ui.screens.walk.CrewV3Map
import com.stepup.android.ui.screens.walk.CrewV3Row
import com.stepup.android.ui.screens.walk.CrewV3Rows
import com.stepup.android.ui.screens.walk.FaceStack
import com.stepup.android.ui.screens.walk.PupFace
import com.stepup.android.ui.screens.walk.TrackScene
import com.stepup.android.ui.screens.walk.crewV3Ink
import com.stepup.android.ui.screens.walk.faceStackWidth
import com.stepup.android.ui.screens.walk.v3Number
import com.stepup.android.ui.screens.walk.v3Text

/*
 * 크루 보기(2026-12-01 시안 crew-02 가입 전 · crew-03 가입 신청 · crew-04 확인 기다림 · crew-06 크루 홈의 머리).
 *
 * 트랙 그림 머리(크루 색 첫 글자 · 스댕이) · 이름 · 한 줄(동네 · 크루원 · 크루 레벨) · 이번 주 숫자 · 크루 소개(+ 분위기 칩) ·
 * 모이는 곳 · 달리는 때 · 가입 방식 · 크루원 줄 → 아래 큰 버튼 하나. "다음 러닝" 목록은 두지 않는다.
 * 서버에 없는 값(크루가 실제로 달린 기록에서 채우는 곳 · 때 · 페이스 · 지역 순위)은 만들지 않는다 — 크루장이 적은 동네 · 정기 모임만, 없으면 그 줄을 숨긴다.
 */

/** 머리 그림 — 트랙 · 뒤로 · ⋯ · 스댕이, 아래에 크루 색 큰 첫 글자 */
@Composable
internal fun CrewCoverV3(
    card: CrewCard,
    onBack: () -> Unit,
    onMore: (() -> Unit)?,
    height: Dp = 206.dp,
    inCard: Boolean = false,
    /** 크루 초대 공유(링크 · 카드) — null 이면 버튼을 두지 않는다 */
    onShare: (() -> Unit)? = null,
) {
    val emblem = if (inCard) 96.dp else 112.dp
    Box(Modifier.fillMaxWidth().height(height + emblem / 2)) {
        Box(Modifier.fillMaxWidth().height(height)) {
            TrackScene(Modifier.fillMaxSize())
            if (!inCard) {
                Row(Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 12.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    RunBackButton(onBack, tag = "crew3-back", tint = Color(0xFF10192C), size = 52.dp, iconSize = 26.dp, background = Color.White)
                    Spacer(Modifier.weight(1f))
                    if (onShare != null) {
                        CoverButton(Icons.Outlined.IosShare, stringResource(Res.string.crew_share), onShare, "crew-share")
                        if (onMore != null) Spacer(Modifier.width(10.dp))
                    }
                    if (onMore != null) CoverButton(Icons.Rounded.MoreHoriz, stringResource(Res.string.common_more), onMore, "crew-more")
                }
            }
            PupFace(if (inCard) 96.dp else 110.dp, Modifier.align(Alignment.BottomEnd).padding(end = 18.dp, bottom = 14.dp), ring = Color.White, ringWidth = 5.dp)
        }
        CrewEmblem(card.name.trim().take(1), CrewV3.emblem(card.bg), emblem, Modifier.align(Alignment.BottomStart).padding(start = 16.dp), raised = true)
    }
}

@Composable
private fun CoverButton(icon: androidx.compose.ui.graphics.vector.ImageVector, label: String, onClick: () -> Unit, tag: String) {
    Box(
        Modifier.size(52.dp).clip(CircleShape).background(Color.White).feedbackClickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label }.testTag(tag),
        contentAlignment = Alignment.Center,
    ) { Icon(icon, contentDescription = null, tint = Color(0xFF10192C), modifier = Modifier.size(26.dp)) }
}

/** 이름 · 한 줄 */
@Composable
internal fun CrewTitleV3(card: CrewCard) {
    val ink = crewV3Ink()
    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp)) {
        Text(card.name, style = v3Text(30.sp, ink.label, FontWeight.ExtraBold, 1.25f), maxLines = 2, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.testTag("crew-detail-name"))
        Text(
            listOf(
                card.area.takeIf { it.isNotBlank() },
                stringResource(Res.string.crew3_members_n, card.memberCount),
                card.level?.let { stringResource(Res.string.crew3_level, it) },
            ).joinShown(),
            style = v3Text(16.sp, ink.sub), maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
    }
}

/** 숫자 칸 줄 — 서버 값만(없는 칸은 두지 않는다) */
@Composable
internal fun CrewStatsV3(cells: List<Pair<String, String>>, modifier: Modifier = Modifier) {
    val ink = crewV3Ink()
    if (cells.isEmpty()) return
    CrewV3Card(modifier) {
        Row(Modifier.fillMaxWidth().padding(vertical = 18.dp), verticalAlignment = Alignment.CenterVertically) {
            cells.forEachIndexed { i, (value, label) ->
                if (i > 0) Box(Modifier.width(1.dp).height(56.dp).background(ink.line))
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(value, style = v3Number(32.sp, ink.label), maxLines = 1)
                    Text(label, style = v3Text(14.sp, ink.sub), maxLines = 1, textAlign = TextAlign.Center)
                }
            }
        }
    }
}

/** 크루 보기 본문 — [footer] 는 아래 큰 버튼 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun CrewDetailV3Content(
    card: CrewCard,
    words: CrewWords,
    onBack: () -> Unit,
    onMore: () -> Unit,
    onMembers: () -> Unit,
    activity: (@Composable () -> Unit)?,
    banner: (@Composable () -> Unit)?,
    footer: @Composable () -> Unit,
    /** 크루 초대 공유 — 머리 그림의 공유 버튼(크루를 링크로 알린다). null 이면 두지 않는다 */
    onShare: (() -> Unit)? = null,
) {
    val ink = crewV3Ink()
    // 아래 큰 버튼 칸의 높이 — 본문 끝을 그만큼 비워 마지막 카드가 버튼 뒤에 숨지 않게
    var footerHeight by remember { mutableIntStateOf(0) }
    val density = LocalDensity.current
    Box(Modifier.fillMaxSize().background(ink.screen).testTag("crew-detail")) {
        Column(Modifier.fillMaxSize()) {
            Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(bottom = with(density) { footerHeight.toDp() })) {
                CrewCoverV3(card, onBack, onMore, onShare = onShare)
                Spacer(Modifier.height(10.dp))
                CrewTitleV3(card)
                Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
                    banner?.let { Spacer(Modifier.height(12.dp)); it() }
                    Spacer(Modifier.height(16.dp))
                    CrewStatsV3(
                        listOfNotNull(
                            CrewRules.km(card.weekKm) to stringResource(Res.string.crew3_stat_week_km),
                            card.weekRunners.toString() to stringResource(Res.string.crew3_stat_week_runners),
                            CrewRules.progress(card)?.let { "${it.percent}%" to stringResource(Res.string.crew3_stat_goal) },
                        ),
                    )
                    val intro = listOf(card.tagline, card.leaderNote).filter { it.isNotBlank() }.joinToString("\n")
                    val chips = words.styleChips(card)
                    if (intro.isNotBlank() || chips.isNotEmpty()) {
                        Spacer(Modifier.height(14.dp))
                        CrewV3Card(Modifier.testTag("crew3-intro")) {
                            Column(Modifier.padding(horizontal = 22.dp, vertical = 20.dp)) {
                                Text(stringResource(Res.string.crew3_intro), style = v3Text(17.sp, ink.label, FontWeight.ExtraBold))
                                if (intro.isNotBlank()) {
                                    Spacer(Modifier.height(8.dp))
                                    Text(intro, style = v3Text(16.sp, ink.label.copy(alpha = 0.85f), FontWeight.Medium, 1.55f))
                                }
                                if (chips.isNotEmpty()) {
                                    Spacer(Modifier.height(14.dp))
                                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                        chips.forEach { chip ->
                                            Text(chip, style = v3Text(15.sp, ink.violetText, FontWeight.Bold),
                                                modifier = Modifier.clip(RoundedCornerShape(50)).background(ink.violetSoft).padding(horizontal = 14.dp, vertical = 7.dp))
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Spacer(Modifier.height(14.dp))
                    WhereWhenCard(card, words)
                    Spacer(Modifier.height(14.dp))
                    CrewV3Card(Modifier.testTag("crew-detail-members"), onClick = onMembers) {
                        Row(Modifier.fillMaxWidth().heightIn(min = 80.dp).padding(horizontal = 20.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                            val faces = (0 until card.memberCount.coerceIn(1, 5)).map { "${card.id}-$it" }
                            FaceStack(faces, 44.dp, Modifier.width(faceStackWidth(faces.size, 44.dp)), max = 5)
                            Spacer(Modifier.width(14.dp))
                            Column(Modifier.weight(1f)) {
                                Text(stringResource(Res.string.crew3_members_n, card.memberCount), style = v3Text(18.sp, ink.label, FontWeight.ExtraBold))
                                if (card.leaderName.isNotBlank()) {
                                    Text(stringResource(Res.string.crew3_leader_is, card.leaderName), style = v3Text(14.sp, ink.sub), maxLines = 1)
                                }
                            }
                            Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = ink.faint, modifier = Modifier.size(22.dp))
                        }
                    }
                    activity?.let { Spacer(Modifier.height(14.dp)); it() }
                    Spacer(Modifier.height(16.dp))
                }
            }
        }
        // 아래 큰 버튼 — 화면 바닥에 겹쳐 두고 바탕을 깐다(위 24dp 는 흐려지며). 예전에는 버튼 칸이 바탕 없이 본문 밑에 붙어 있어
        // 본문이 버튼 바로 위에서 칼같이 잘렸다 — 카드 윗변이 버튼(회색 알약 · 테두리)과 겹쳐 카드 두 장이 포개진 것처럼 보였다(2026-12-02 테스터).
        // 바닥 칸은 내비 바 · 키보드만 비운다(safeDrawing 은 상태 막대 높이까지 위에 비웠다)
        Box(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth()
                .onSizeChanged { footerHeight = it.height }
                .background(Brush.verticalGradient(0f to ink.screen.copy(alpha = 0f), 0.22f to ink.screen, 1f to ink.screen))
                .navigationBarsPadding().imePadding()
                .padding(horizontal = 16.dp).padding(top = 24.dp, bottom = 12.dp)
                .testTag("crew-detail-footer"),
        ) { footer() }
    }
}

/** 모이는 곳 · 달리는 때 · 가입 — 크루장이 적은 동네 · 정기 모임만(없으면 그 줄을 숨긴다), 가입 방식은 늘 */
@Composable
private fun WhereWhenCard(card: CrewCard, words: CrewWords) {
    val ink = crewV3Ink()
    CrewV3Card(Modifier.testTag("crew3-where")) {
        Row(Modifier.fillMaxWidth().padding(18.dp), verticalAlignment = Alignment.CenterVertically) {
            val point = card.point
            if (point != null) {
                Box(Modifier.size(width = 132.dp, height = 132.dp).clip(RoundedCornerShape(18.dp))) {
                    CrewV3Map(point, Modifier.fillMaxSize(), spanMeters = 500) {
                        Icon(Icons.Rounded.Place, contentDescription = null, tint = CrewV3.Violet, modifier = Modifier.size(44.dp).align(Alignment.Center))
                    }
                }
                Spacer(Modifier.width(16.dp))
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (card.area.isNotBlank()) InfoPair(stringResource(Res.string.crew3_where), card.area)
                if (!card.schedule.none) InfoPair(stringResource(Res.string.crew3_when_run), words.scheduleShort(card.schedule))
                InfoPair(
                    stringResource(Res.string.crew3_join_policy),
                    stringResource(if (card.openJoin) Res.string.crew3_join_open_long else Res.string.crew3_join_approval_long),
                )
            }
        }
    }
}

@Composable
private fun InfoPair(label: String, value: String) {
    val ink = crewV3Ink()
    Column {
        Text(label, style = v3Text(13.sp, ink.sub, FontWeight.SemiBold))
        Text(value, style = v3Text(17.sp, ink.label, FontWeight.ExtraBold), maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

/** 아래 큰 버튼 하나 — 역할 · 모집 상태로(가입 신청은 시트로) */
@Composable
internal fun CrewDetailFooterV3(
    card: CrewCard,
    busy: Boolean,
    onApply: () -> Unit,
    onJoinNow: () -> Unit,
    onPending: () -> Unit,
    onMembers: () -> Unit,
    onManage: () -> Unit,
) {
    val footer = CrewRules.footer(card)
    val tag = Modifier.fillMaxWidth().testTag("crew-detail-primary")
    when (footer) {
        CrewFooter.APPLY -> PrimaryButton(stringResource(Res.string.crew3_apply), onApply, modifier = tag)
        CrewFooter.JOIN_NOW -> PrimaryButton(stringResource(Res.string.crew3_join_now), onJoinNow, state = if (busy) ButtonState.Loading else ButtonState.Idle, modifier = tag)
        CrewFooter.PAUSED -> PrimaryButton(stringResource(Res.string.crew_paused_button), {}, state = ButtonState.Disabled, modifier = tag)
        CrewFooter.FULL -> PrimaryButton(stringResource(Res.string.crew_full_button), {}, state = ButtonState.Disabled, modifier = tag)
        // 확인을 기다리는 중(crew-04) — 회색. 누르면 보낸 신청(취소할 수 있다)
        CrewFooter.PENDING -> PrimaryButton(
            stringResource(Res.string.crew3_pending), onPending, state = ButtonState.Waiting, waitingText = stringResource(Res.string.crew3_pending),
            tappableWhenDone = true, modifier = tag,
        )
        CrewFooter.MEMBER -> PrimaryButton(stringResource(Res.string.crew_members_button), onMembers, modifier = tag)
        CrewFooter.OWNER, CrewFooter.OWNER_PAUSED -> PrimaryButton(stringResource(Res.string.crew_manage_button), onManage, modifier = tag)
    }
}

/** 가입 신청(crew-03) — 크루에 한마디 → 신청하기 */
@Composable
internal fun CrewJoinSheetV3(
    crewName: String,
    message: String,
    onMessage: (String) -> Unit,
    busy: Boolean,
    failed: Boolean,
    onSend: () -> Unit,
    onDismiss: () -> Unit,
) {
    val ink = crewV3Ink()
    RunSheet(onDismiss = onDismiss, showClose = false, dismissible = !busy, modifier = Modifier.imePadding().testTag("crew-join")) {
        Text(stringResource(Res.string.crew3_join_title, crewName), style = v3Text(21.sp, ink.label, FontWeight.ExtraBold), modifier = Modifier.fillMaxWidth())
        Spacer(Modifier.height(16.dp))
        Column(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(if (ink.dark) ink.chip else Color(0xFFF2F3F7))
                .padding(horizontal = 20.dp, vertical = 18.dp),
        ) {
            val hint = stringResource(Res.string.crew3_join_hint)
            BasicTextField(
                value = message, onValueChange = { onMessage(it.take(MESSAGE_SHOWN_MAX)) },
                textStyle = v3Text(17.sp, ink.label, FontWeight.Medium, 1.5f), cursorBrush = SolidColor(StepUpUi.colors.primary),
                modifier = Modifier.fillMaxWidth().heightIn(min = 84.dp).semantics { contentDescription = hint }.testTag("crew-join-message"),
                decorationBox = { inner ->
                    Box {
                        if (message.isEmpty()) Text(hint, style = v3Text(17.sp, ink.faint, FontWeight.Medium, 1.5f))
                        inner()
                    }
                },
            )
            Text("${message.length}/$MESSAGE_SHOWN_MAX", style = v3Text(14.sp, ink.faint), modifier = Modifier.align(Alignment.End))
        }
        if (failed) {
            Text(stringResource(Res.string.crew_join_failed), style = v3Text(14.sp, StepUpUi.colors.live, FontWeight.SemiBold),
                modifier = Modifier.padding(top = 10.dp).testTag("crew-join-error"))
        }
        Spacer(Modifier.height(18.dp))
        PrimaryButton(
            stringResource(Res.string.crew3_join_send), onSend, state = if (busy) ButtonState.Loading else ButtonState.Idle,
            modifier = Modifier.fillMaxWidth().testTag("crew-join-send"),
        )
    }
}

/** 한마디 글자 수(시안 100자 — 서버는 300자까지 받는다) */
internal const val MESSAGE_SHOWN_MAX = 100

