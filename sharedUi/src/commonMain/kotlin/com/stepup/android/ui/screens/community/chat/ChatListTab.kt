package com.stepup.android.ui.screens.community.chat

import kotlinx.datetime.toLocalDateTime
import com.stepup.android.domain.formatPattern
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.ui.res.*
import com.stepup.android.data.repo.ChatRoomsState
import com.stepup.android.domain.ChatPreview
import com.stepup.android.domain.ChatRoomSummary
import com.stepup.android.domain.ChatRules
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.screens.walk.CrewEmblem
import com.stepup.android.ui.screens.walk.CrewV3
import com.stepup.android.ui.theme.StepUpColors
import kotlin.time.Instant

/** 채팅 탭에서 나가는 곳 */
class ChatListActions(
    val onOpenRoom: (String) -> Unit,
    /** 크루가 없을 때 "크루 찾기" — 함께 뛰기의 크루 탭으로 */
    val onFindCrews: () -> Unit,
)

/** 미확인 수의 빨간 동그라미 — 위 탭 "채팅" 옆과 방 줄에 같은 모양(100 이상은 99+) */
@Composable
internal fun ChatCountBadge(count: Int, modifier: Modifier = Modifier, size: Dp = 26.dp) {
    Box(
        modifier.heightIn(min = size).widthIn(min = size).clip(RoundedCornerShape(size / 2)).background(ChatBadgeRed)
            .padding(horizontal = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            if (count > 99) "99+" else count.toString(),
            style = StepUpUi.type.caption.copy(fontSize = (size.value * 0.52f).sp, fontWeight = FontWeight.Bold, lineHeight = (size.value * 0.6f).sp),
            color = Color.White, maxLines = 1,
        )
    }
}

private val ChatBadgeRed = Color(0xFFF0443A)

/** 내 크루 대화의 미확인 수 합 — 목록을 아직 못 받았으면 0 */
internal fun ChatRoomsState.unreadTotal(): Int =
    (this as? ChatRoomsState.Ready)?.rooms?.sumOf { it.unread.coerceAtLeast(0) } ?: 0

/**
 * 함께 뛰기 위 탭 "채팅"(2026-12-02) — 내 크루 대화. 지금 가입한 실제 크루의 방만 보인다.
 * 흰 카드 안 줄(크루 상징 · 이름 · 마지막 메시지 · 시각 · 미확인 수), 누르면 그 크루의 채팅방.
 * 방이 없으면 스댕이 그림 · 한 줄 · "크루 찾기"(찾기로 거른 결과가 비면 카드만 없다). 목록이 보이는 동안만 미확인 수 · 마지막 메시지를 다시 읽는다.
 */
@Composable
fun ChatListTab(
    actions: ChatListActions,
    /** 머리의 찾기 — 크루 이름으로 거른다 */
    query: String = "",
    viewModel: ChatListViewModel = viewModel(factory = ChatListViewModel.Factory),
) {
    val rooms by viewModel.rooms.collectAsStateWithLifecycle()
    LifecycleResumeEffect(viewModel) {
        viewModel.setActive(true)
        onPauseOrDispose { viewModel.setActive(false) }
    }
    ChatListBody(rooms, query, actions, onRetry = viewModel::retry)
}

/** 채팅 탭의 몸 — 받은 목록 상태만 그린다(화면 검사가 이 함수를 바로 그린다) */
@Composable
internal fun ChatListBody(rooms: ChatRoomsState, query: String, actions: ChatListActions, onRetry: () -> Unit) {
    val c = StepUpUi.colors
    Box(Modifier.fillMaxSize().testTag("chat-list")) {
        when (val state = rooms) {
            ChatRoomsState.SignIn -> BlueEmptyState(
                icon = { BlueStateIcon(Icons.Filled.Search) },
                title = stringResource(Res.string.chat_signin_title),
                body = stringResource(Res.string.chat_signin_body),
                modifier = Modifier.padding(top = 72.dp).testTag("chat-list-signin"),
            ) { com.stepup.android.ui.components.SignInAgainButton() }
            ChatRoomsState.Loading -> Column(
                Modifier.fillMaxWidth().padding(horizontal = StepUpUi.TitleGutter, vertical = 18.dp).testTag("chat-list-loading"),
            ) {
                repeat(3) {
                    Row(Modifier.fillMaxWidth().padding(vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                        BlueSkeleton(Modifier.size(62.dp), 16.dp)
                        Column(Modifier.weight(1f).padding(start = 16.dp)) {
                            BlueSkeleton(Modifier.width(120.dp).height(18.dp))
                            Spacer(Modifier.height(10.dp))
                            BlueSkeleton(Modifier.fillMaxWidth().height(14.dp))
                        }
                    }
                }
            }
            is ChatRoomsState.Failed -> BlueEmptyState(
                icon = { BlueStateIcon(Icons.Filled.Refresh, ring = false) },
                title = stringResource(Res.string.chat_list_error),
                body = stringResource(Res.string.chat_error_body),
                modifier = Modifier.padding(top = 72.dp).testTag("chat-list-error"),
            ) { BlueButton(stringResource(Res.string.chat_error_retry), onRetry, Modifier.testTag("chat-list-retry")) }
            is ChatRoomsState.Ready -> if (state.rooms.isEmpty()) {
                ChatNoCrew(onFind = actions.onFindCrews)
            } else {
                val shape = RoundedCornerShape(26.dp)
                val shown = if (query.isBlank()) state.rooms else state.rooms.filter { it.name.contains(query, ignoreCase = true) }
                LazyColumn(
                    Modifier.fillMaxSize().testTag("chat-list-scroll"),
                    contentPadding = PaddingValues(start = StepUpUi.Gutter, end = StepUpUi.Gutter, top = 16.dp, bottom = 40.dp),
                ) {
                    if (shown.isNotEmpty()) item(key = "rooms") {
                        Column(Modifier.fillMaxWidth().clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface)) {
                            shown.forEachIndexed { i, room ->
                                if (i > 0) Box(Modifier.fillMaxWidth().padding(horizontal = 18.dp).height(1.dp).background(c.separator))
                                ChatRoomRow(room) { actions.onOpenRoom(room.crewId) }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** 방 한 줄 — 크루 상징 · 크루 이름 · 마지막 메시지 · 시각 · 미확인 수 */
@Composable
private fun ChatRoomRow(room: ChatRoomSummary, onClick: () -> Unit) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 96.dp).pressable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 18.dp, vertical = 16.dp).testTag("chat-row-${room.crewId}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CrewEmblem(room.name.take(1), CrewV3.emblem(room.card.bg), 62.dp)
        Column(Modifier.weight(1f).padding(start = 16.dp)) {
            Text(
                room.name, style = StepUpUi.type.rowTitle.copy(fontSize = 18.sp, fontWeight = FontWeight.ExtraBold), color = c.label,
                maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(6.dp))
            Text(
                chatPreviewText(room), style = StepUpUi.type.rowSubtitle.copy(fontSize = 15.sp), color = c.secondaryLabel,
                maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.testTag("chat-row-preview"),
            )
        }
        Column(horizontalAlignment = Alignment.End, modifier = Modifier.padding(start = 10.dp)) {
            val last = room.last
            Text(
                if (last == null) stringResource(Res.string.chat_list_new) else chatListTime(last.createdAt),
                style = StepUpUi.type.caption.copy(fontSize = 13.sp), color = c.tertiaryLabel, maxLines = 1,
            )
            if (room.unread > 0) {
                Spacer(Modifier.height(8.dp))
                ChatCountBadge(room.unread, Modifier.testTag("chat-unread"))
            }
        }
    }
}

/** 목록 미리보기 한 줄 — 지웠거나 숨긴 메시지는 그 상태로(내용을 다시 보이지 않는다) */
@Composable
private fun chatPreviewText(room: ChatRoomSummary): String = when (val preview = ChatRules.preview(room.last)) {
    ChatPreview.Empty -> stringResource(Res.string.chat_list_empty_line)
    is ChatPreview.Text -> stringResource(Res.string.chat_preview_text, preview.author.ifBlank { stringResource(Res.string.chat_unknown_name) }, preview.body)
    is ChatPreview.Photo -> stringResource(Res.string.chat_preview_photo, preview.author.ifBlank { stringResource(Res.string.chat_unknown_name) })
    ChatPreview.Deleted -> stringResource(Res.string.chat_deleted)
    ChatPreview.Hidden -> stringResource(Res.string.chat_hidden)
    is ChatPreview.Notice -> stringResource(Res.string.chat_line_notice, preview.name.ifBlank { stringResource(Res.string.chat_unknown_name) })
    is ChatPreview.Left -> stringResource(Res.string.chat_line_left, preview.name.ifBlank { stringResource(Res.string.chat_unknown_name) })
}

/** 오늘이면 "19:12", 올해면 "9월 28일", 그 전이면 "2025. 9. 28." */
fun chatListTime(millis: Long, now: Long = com.stepup.android.domain.epochMillis(), zone: kotlinx.datetime.TimeZone = kotlinx.datetime.TimeZone.currentSystemDefault(), locale: androidx.compose.ui.text.intl.Locale = androidx.compose.ui.text.intl.Locale.current): String {
    val at = kotlin.time.Instant.fromEpochMilliseconds(millis).toLocalDateTime(zone)
    val today = kotlin.time.Instant.fromEpochMilliseconds(now).toLocalDateTime(zone)
    return when {
        at.date == today.date -> chatTime(millis, zone)
        at.year == today.year -> chatDate(millis, locale, zone)
        else -> at.formatPattern(com.stepup.android.core.bestDatePattern(androidx.compose.ui.text.intl.Locale.current.language, "yMd"), androidx.compose.ui.text.intl.Locale.current.language)
    }
}

/** 가입한 크루가 없다 — 스댕이 그림 · 한 줄 · "크루 찾기"(함께 뛰기의 크루 탭) */
@Composable
private fun ChatNoCrew(onFind: () -> Unit) {
    val c = StepUpUi.colors
    val dark = StepUpColors.dark
    // 가운데 놓되, 큰 글씨 · 작은 화면에서는 넘겨 본다. 주 버튼은 아래에
    Column(Modifier.fillMaxSize().testTag("chat-none")) {
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            Column(
                Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).heightIn(min = maxHeight)
                    .padding(horizontal = StepUpUi.TitleGutter, vertical = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Image(
                    painterResource(if (dark) Res.drawable.home_pup_night else Res.drawable.home_pup_track), null,
                    Modifier.size(150.dp).clip(CircleShape).border(5.dp, c.card, CircleShape),
                    contentScale = ContentScale.Crop,
                )
                Spacer(Modifier.height(26.dp))
                Text(
                    stringResource(Res.string.chat_none_title),
                    style = StepUpUi.type.section.copy(fontSize = 22.sp, fontWeight = FontWeight.ExtraBold),
                    color = c.label, textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() },
                )
                Spacer(Modifier.height(8.dp))
                Text(
                    stringResource(Res.string.chat_none_body), style = StepUpUi.type.body.copy(fontSize = 16.sp),
                    color = c.secondaryLabel, textAlign = TextAlign.Center,
                )
            }
        }
        PrimaryButton(
            stringResource(Res.string.chat_none_find), onClick = onFind,
            modifier = Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter).padding(top = 6.dp, bottom = 12.dp)
                .testTag("chat-none-find"),
        )
    }
}
