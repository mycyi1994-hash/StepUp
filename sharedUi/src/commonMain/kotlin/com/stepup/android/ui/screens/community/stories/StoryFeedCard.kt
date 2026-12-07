package com.stepup.android.ui.screens.community.stories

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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.Post
import com.stepup.android.domain.StoryPlace
import com.stepup.android.domain.StoryRun
import com.stepup.android.domain.StoryText
import com.stepup.android.ui.components.LiveRouteMap
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.StepUpMap
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.screens.community.faceColor
import com.stepup.android.ui.screens.community.relativeTime

/**
 * 커뮤니티 이야기 카드(2026-12-01 community-01) — 글쓴이 줄(얼굴 동그라미 · 이름 · 장소와 때), 코스 지도(붙인 러닝이 있으면 경로와
 * 거리 · 시간 · 페이스 칩, 없으면 장소 지도), 글, 좋아요 · 댓글 수.
 * 카드를 누르면 상세(댓글도 거기서), 지도를 누르면 그 장소의 이야기 지도. 사진은 서버에 없어 두지 않는다.
 */
@Composable
fun StoryFeedCard(
    post: Post,
    place: StoryPlace?,
    onOpen: () -> Unit,
    onOpenPlace: (() -> Unit)?,
    onLike: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(26.dp)
    val run = post.run
    Column(
        modifier.fillMaxWidth().clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface)
            .pressable(onClick = onOpen).testTag("story-row-${post.id}"),
    ) {
        Row(Modifier.fillMaxWidth().padding(start = 18.dp, end = 18.dp, top = 16.dp, bottom = 14.dp), verticalAlignment = Alignment.CenterVertically) {
            val name = storyAuthor(post)
            Box(Modifier.size(46.dp).clip(CircleShape).background(faceColor(post.authorId.ifBlank { name })), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.Person, null, tint = Color.White, modifier = Modifier.size(30.dp))
            }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(name, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(
                    listOfNotNull(
                        place?.name,
                        relativeTime(post.createdAt),
                        if (post.mine) stringResource(Res.string.story_mine_tag) else null,
                    ).joinShown(),
                    style = StepUpUi.type.rowSubtitle.copy(fontSize = 13.5.sp), color = c.secondaryLabel, maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        when {
            run != null && run.hasRoute -> StoryFeedMap(onClick = onOpenPlace ?: onOpen, tag = "story-thumb-${post.id}") {
                StoryMapTone { LiveRouteMap(run.route, Modifier.fillMaxSize(), seed = run.endedAt.hashCode()) }
                StoryRunChips(run, Modifier.align(Alignment.BottomStart).padding(start = 14.dp, bottom = 24.dp))
            }
            place != null -> StoryFeedMap(onClick = onOpenPlace ?: onOpen, tag = "story-thumb-${post.id}") {
                StoryMapTone { StepUpMap(focus = listOf(place.point), modifier = Modifier.fillMaxSize(), seed = place.key.hashCode()) }
                Icon(
                    Icons.Filled.LocationOn, null, tint = c.primary,
                    modifier = Modifier.align(Alignment.Center).padding(bottom = 22.dp).size(40.dp),
                )
                if (run != null) StoryRunChips(run, Modifier.align(Alignment.BottomStart).padding(start = 14.dp, bottom = 24.dp))
            }
            run != null -> StoryRunChips(run, Modifier.padding(start = 18.dp, bottom = 4.dp), onCard = true)
        }
        Column(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 14.dp)) {
            Text(
                post.title, style = StepUpUi.type.body.copy(fontSize = 17.sp, fontWeight = FontWeight.SemiBold), color = c.label,
                maxLines = 2, overflow = TextOverflow.Ellipsis,
            )
            val body = StoryText.bodyForDisplay(post.body).lineSequence().firstOrNull().orEmpty()
            if (body.isNotBlank()) {
                Text(body, style = StepUpUi.type.body.copy(fontSize = 15.sp), color = c.secondaryLabel, maxLines = 2,
                    overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 3.dp))
            }
            StoryReactions(post.likes, post.liked, post.commentCount, size = 16, onLike = onLike, modifier = Modifier.padding(bottom = 4.dp))
        }
    }
}

/** 카드 안 지도 칸 — 화면 폭에 맞춘 높이, 누르면 그 장소의 지도 */
@Composable
private fun StoryFeedMap(onClick: () -> Unit, tag: String, content: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit) {
    val label = stringResource(Res.string.story_blue_course_label)
    Box(
        Modifier.fillMaxWidth().height(204.dp).background(StepUpUi.colors.mapBackground).pressable(onClick = onClick)
            .semantics { contentDescription = label }.testTag(tag),
        content = content,
    )
}

/** 거리 · 시간 · 페이스 칩 — 서버 기록의 값 그대로 */
@Composable
private fun StoryRunChips(run: StoryRun, modifier: Modifier = Modifier, onCard: Boolean = false) {
    val values = listOfNotNull(
        run.distanceMeters.takeIf { it > 0 }?.let { "${com.stepup.android.domain.formatFixed((it / 1000.0).toDouble(), 2)}km" },
        run.durationSec.takeIf { it > 0 }?.let(::clock),
        run.paceSecPerKm?.let { "${it.toInt() / 60}'${com.stepup.android.domain.zeroPad((it.toInt() % 60).toLong(), 2)}\"" },
    )
    if (values.isEmpty()) return
    Row(modifier, horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
        values.forEach { value ->
            Text(
                value, style = StepUpUi.type.numberRow.copy(fontSize = 19.sp),
                color = if (onCard) StepUpUi.colors.label else Color.White,
                modifier = Modifier.clip(RoundedCornerShape(12.dp))
                    .background(if (onCard) StepUpUi.colors.fill else Color(0xD91B2333))
                    .heightIn(min = 38.dp).padding(horizontal = 12.dp, vertical = 8.dp),
            )
        }
    }
}

private fun clock(sec: Int): String =
    if (sec >= 3600) "${sec / 3600}:${com.stepup.android.domain.zeroPad((sec / 60 % 60).toLong(), 2)}:${com.stepup.android.domain.zeroPad((sec % 60).toLong(), 2)}"
    else "${sec / 60}:${com.stepup.android.domain.zeroPad((sec % 60).toLong(), 2)}"
