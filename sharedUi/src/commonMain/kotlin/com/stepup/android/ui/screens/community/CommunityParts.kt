package com.stepup.android.ui.screens.community

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChatBubbleOutline
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.ExternalIntents
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.Post
import com.stepup.android.domain.PostCategory
import com.stepup.android.ui.components.GlowCard
import com.stepup.android.ui.components.quietClickable
import com.stepup.android.ui.theme.Alert
import com.stepup.android.ui.theme.CarbonHigh
import com.stepup.android.ui.theme.Silver
import com.stepup.android.ui.theme.Slate
import com.stepup.android.ui.theme.Snow
import com.stepup.android.ui.theme.Volt


// ─────────────────────────────────────────────────────────────
// 세그먼트 컨트롤 — "게시판 / 크루"
// ─────────────────────────────────────────────────────────────

/** 두 개짜리 세그먼트. 선택된 쪽만 볼트 플레이트가 미끄러지듯 붙는다. */
@Composable
fun SegmentedTabs(
    labels: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    com.stepup.android.ui.components.TwoWaySwitch(labels = labels, selected = selected, onSelect = onSelect, modifier = modifier)
}

// ─────────────────────────────────────────────────────────────
// 카테고리
// ─────────────────────────────────────────────────────────────

/** 게시판 필터 칩에 쓰는 이름 */
@Composable
fun BoardFilter.label(): String = stringResource(
    when (this) {
        BoardFilter.ALL -> Res.string.post_cat_all
        BoardFilter.FLASH -> Res.string.post_cat_flash
        BoardFilter.HOT -> Res.string.post_cat_hot
        BoardFilter.FREE -> Res.string.post_cat_free
        BoardFilter.TIP -> Res.string.post_cat_tip
    }
)

@Composable
fun PostCategory.label(): String = stringResource(
    when (this) {
        PostCategory.FLASH -> Res.string.post_cat_flash
        PostCategory.FREE -> Res.string.post_cat_free
        PostCategory.TIP -> Res.string.post_cat_tip
    }
)

fun PostCategory.tint(): Color = when (this) {
    PostCategory.FLASH -> Volt
    PostCategory.FREE -> Color(0xFF1E8FE8)
    PostCategory.TIP -> Color(0xFFD99A00)
}

@Composable
fun CategoryChip(category: PostCategory, modifier: Modifier = Modifier) {
    val c = category.tint()
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(50))
            .background(c.copy(alpha = 0.14f))
            .padding(horizontal = 8.dp, vertical = 3.dp),
    ) {
        Text(
            text = category.label(),
            color = c,
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
            letterSpacing = 0.4.sp,
        )
    }
}

// ─────────────────────────────────────────────────────────────
// 게시글 카드
// ─────────────────────────────────────────────────────────────

/** 번개러닝 카드 — 거리·시간·정원이 앞에 오고 참가 버튼이 붙는다. */
@Composable
fun FlashRunCard(
    post: Post,
    onJoin: () -> Unit,
    onLike: () -> Unit,
    onComment: () -> Unit,
    onDelete: (() -> Unit)? = null,
    onOpen: () -> Unit = {},
    onReport: (() -> Unit)? = null,
    here: GeoPoint? = null,
) {
    val hasPlace = post.place.isNotBlank()
    // 모임 장소까지의 거리는 읽는 사람의 자리에서 잰다. 둘 중 하나라도 모르면
    // 대신 함께 달릴 거리를 적는다 — 지어낸 거리보다 낫다.
    val awayKm = post.awayKmFrom(here)
    GlowCard(
        // 카드 어디를 눌러도 상세로 — 참가/좋아요/장소 등 안쪽 클릭이 우선한다
        modifier = Modifier.quietClickable(onOpen),
        contentPadding = PaddingValues(15.dp),
        spacing = 10.dp,
        accent = post.joined,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(7.dp),
        ) {
            CategoryChip(PostCategory.FLASH)
            Text(
                text = if (awayKm != null) {
                    stringResource(Res.string.post_km_away, "${com.stepup.android.domain.formatFixed((awayKm).toDouble(), 1)}")
                } else {
                    stringResource(Res.string.post_run_km, "${com.stepup.android.domain.formatFixed((post.distanceKm).toDouble(), 1)}")
                },
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                color = Volt,
            )
            Spacer(Modifier.weight(1f))
            Text(
                text = relativeTime(post.createdAt),
                fontSize = 12.sp,
                color = Slate,
            )
            if (onDelete != null && post.mine) {
                var askDelete by remember { mutableStateOf(false) }
                if (askDelete) PostDeleteConfirmSheet(post, onConfirm = { askDelete = false; onDelete() }, onDismiss = { askDelete = false })
                androidx.compose.material3.IconButton(onClick = { askDelete = true }) {
                    Icon(Icons.Filled.Delete, stringResource(Res.string.post_delete), tint = Silver, modifier = Modifier.size(20.dp))
                }
            }
            // 남의 글에는 신고. 신고가 5건 모이면 서버가 모두의 목록에서 내린다.
            if (onReport != null && !post.mine) {
                androidx.compose.material3.IconButton(onClick = onReport) {
                    Icon(Icons.Filled.Flag, stringResource(Res.string.report_title), tint = Silver, modifier = Modifier.size(20.dp))
                }
            }
        }

        Text(
            text = post.title,
            style = MaterialTheme.typography.titleLarge,
            color = Snow,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        if (post.body.isNotBlank()) {
            Text(
                text = post.body,
                style = MaterialTheme.typography.bodyMedium,
                color = Silver,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }

        // 장소를 누르면 구글 지도에서 집결지를 연다
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(CarbonHigh.copy(alpha = 0.55f))
                .then(
                    if (hasPlace) {
                        Modifier.quietClickable {
                            ExternalIntents.openPlaceInMaps(post.place)
                        }
                    } else {
                        Modifier
                    }
                )
                .padding(horizontal = 11.dp, vertical = 9.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Icon(
                Icons.Filled.LocationOn,
                contentDescription = null,
                tint = if (hasPlace) Volt else Slate,
                modifier = Modifier.size(12.dp),
            )
            Text(
                text = if (post.remote) stringResource(Res.string.d26_room_remote_line) else post.place.ifBlank { stringResource(Res.string.post_place_tbd) },
                fontSize = 14.sp,
                color = Silver,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            if (hasPlace) {
                Icon(
                    Icons.Filled.Map,
                    contentDescription = stringResource(Res.string.post_open_map),
                    tint = Volt,
                    modifier = Modifier.size(12.dp),
                )
            }
            Icon(
                Icons.Filled.Schedule,
                contentDescription = null,
                tint = Slate,
                modifier = Modifier.size(12.dp),
            )
            Text(
                text = startsInLabel(post.meetAt),
                fontSize = 14.sp,
                fontWeight = FontWeight.Bold,
                color = if (post.isClosed) Slate else Volt,
            )
        }

        Text(stringResource(Res.string.post_slots, post.joinedCount, post.capacity), style = MaterialTheme.typography.bodyMedium, color = Silver)
        com.stepup.android.ui.components.HairlineDivider()
        LikeRow(post = post, onLike = onLike, onComment = onComment)
        JoinPill(joined = post.joined, enabled = !post.isClosed && (post.joined || !post.isFull), onClick = onJoin)

    }
}

/**
 * 글 지우기 확인 — 휴지통을 한 번 잘못 눌러 글(번개면 모임까지)이 사라지지 않게 한 번 묻는다.
 * 번개는 참가한 사람 수를 함께 보인다(그 사람들 목록에서도 사라진다).
 */
@Composable
internal fun PostDeleteConfirmSheet(post: Post, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    com.stepup.android.ui.components.RunSheet(onDismiss = onDismiss, modifier = Modifier.testTag("post-delete-confirm")) {
        com.stepup.android.ui.components.RunSheetText(
            title = stringResource(if (post.isFlash) Res.string.fx_flash_delete_title else Res.string.fx_post_delete_title),
            body = if (post.isFlash && post.joinedCount > 1) stringResource(Res.string.fx_flash_delete_body, post.joinedCount)
            else stringResource(Res.string.fx_post_delete_body),
        )
        Spacer(Modifier.height(20.dp))
        com.stepup.android.ui.components.DangerButton(
            stringResource(if (post.isFlash) Res.string.fx_flash_cancel_host else Res.string.post_delete), onClick = onConfirm,
            modifier = Modifier.fillMaxWidth().testTag("post-delete-yes"),
        )
        Spacer(Modifier.height(10.dp))
        com.stepup.android.ui.components.SecondaryButton(
            stringResource(Res.string.common_cancel), onClick = onDismiss, modifier = Modifier.fillMaxWidth(),
        )
    }
}

/** 자유/꿀팁 글 카드 */
@Composable
fun TextPostCard(
    post: Post,
    onLike: () -> Unit,
    onComment: () -> Unit,
    onDelete: (() -> Unit)? = null,
    onReport: (() -> Unit)? = null,
) {
    GlowCard(contentPadding = PaddingValues(18.dp), spacing = 12.dp) {
        // 글쓴이 사진은 글 목록이 받지 않는다 — 이니셜 동그라미 대신 아바타 없이 이름 · 시각만(2026-11-07)
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(post.author, style = MaterialTheme.typography.titleSmall, color = Snow, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(relativeTime(post.createdAt), style = MaterialTheme.typography.bodySmall, color = Silver)
            }
            CategoryChip(post.category)
            if (post.mine && onDelete != null) {
                var askDelete by remember { mutableStateOf(false) }
                if (askDelete) PostDeleteConfirmSheet(post, onConfirm = { askDelete = false; onDelete() }, onDismiss = { askDelete = false })
                androidx.compose.material3.IconButton(onClick = { askDelete = true }) {
                    Icon(Icons.Filled.Delete, stringResource(Res.string.post_delete), tint = Silver, modifier = Modifier.size(20.dp))
                }
            } else if (!post.mine && onReport != null) {
                androidx.compose.material3.IconButton(onClick = onReport) {
                    Icon(Icons.Filled.Flag, stringResource(Res.string.report_title), tint = Silver, modifier = Modifier.size(20.dp))
                }
            }
        }

        Text(
            text = post.title,
            style = MaterialTheme.typography.titleLarge,
            color = Snow,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        if (post.body.isNotBlank()) {
            Text(
                text = post.body,
                style = MaterialTheme.typography.bodyMedium,
                color = Silver,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )
        }
        com.stepup.android.ui.components.HairlineDivider()
        LikeRow(post = post, onLike = onLike, onComment = onComment)
    }
}

@Composable
private fun LikeRow(
    post: Post,
    onLike: () -> Unit,
    onComment: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(
            modifier = Modifier.heightIn(min = 48.dp).quietClickable(onLike).padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(
                imageVector = if (post.liked) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder,
                contentDescription = null,
                tint = if (post.liked) Alert else Silver,
                modifier = Modifier.size(15.dp),
            )
            Text("${post.likes}", fontSize = 14.sp, color = Silver)
        }
        Row(
            modifier = Modifier.heightIn(min = 48.dp).quietClickable(onComment).padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(
                Icons.Filled.ChatBubbleOutline,
                contentDescription = stringResource(Res.string.comments_open),
                tint = Silver,
                modifier = Modifier.size(14.dp),
            )
            Text("${post.commentCount}", fontSize = 14.sp, color = Silver)
        }
    }
}

@Composable
private fun JoinPill(joined: Boolean, enabled: Boolean, onClick: () -> Unit) {
    com.stepup.android.ui.components.GhostButton(
        text = stringResource(when {
            joined -> Res.string.post_joined
            !enabled -> Res.string.post_closed
            else -> Res.string.post_join
        }),
        onClick = onClick, enabled = enabled, modifier = Modifier.fillMaxWidth(),
    )
}

// ─────────────────────────────────────────────────────────────
// 입력 필드
// ─────────────────────────────────────────────────────────────

@Composable
fun LabeledField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "",
    minHeight: Int = 0,
    singleLine: Boolean = true,
    keyboardType: androidx.compose.ui.text.input.KeyboardType = androidx.compose.ui.text.input.KeyboardType.Text,
) {
    com.stepup.android.ui.components.FormField(
        label = label, value = value, onValueChange = onValueChange, modifier = modifier,
        placeholder = placeholder, singleLine = singleLine,
        minHeight = maxOf(56, minHeight).dp, keyboardType = keyboardType, labelAbove = true,
    )
}

// ─────────────────────────────────────────────────────────────
// 시간 포맷
// ─────────────────────────────────────────────────────────────

/** "방금 · 3시간 전 · 2일 전" */
@Composable
fun relativeTime(timestamp: Long): String {
    val diff = (com.stepup.android.domain.epochMillis() - timestamp).coerceAtLeast(0L)
    val minutes = diff / 60_000
    val hours = minutes / 60
    val days = hours / 24
    return when {
        minutes < 1 -> stringResource(Res.string.time_just_now)
        hours < 1 -> stringResource(Res.string.time_minutes_ago, minutes.toInt())
        days < 1 -> stringResource(Res.string.time_hours_ago, hours.toInt())
        else -> stringResource(Res.string.time_days_ago, days.toInt())
    }
}

/** 번개러닝 시작까지 남은 시간 */
@Composable
fun startsInLabel(meetAt: Long): String {
    val diff = meetAt - com.stepup.android.domain.epochMillis()
    if (diff <= 0) return stringResource(Res.string.post_started)
    val minutes = diff / 60_000
    val hours = minutes / 60
    return if (hours >= 1) {
        stringResource(Res.string.post_starts_in_hours, hours.toInt(), (minutes % 60).toInt())
    } else {
        stringResource(Res.string.post_starts_in_minutes, minutes.toInt())
    }
}
