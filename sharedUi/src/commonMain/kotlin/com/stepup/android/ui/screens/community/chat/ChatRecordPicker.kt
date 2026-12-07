package com.stepup.android.ui.screens.community.chat

import kotlinx.datetime.toLocalDateTime
import android.content.Context
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.local.RunRecordRow
import com.stepup.android.data.repo.ChatPhoto
import com.stepup.android.domain.TimeRange
import com.stepup.android.ui.components.RunShareCard
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.walk.formatDuration
import com.stepup.android.ui.screens.walk.formatPacePrime
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.time.Instant
import java.time.format.FormatStyle

/**
 * 크루 채팅의 사진 = 내 러닝 기록 카드(2026-12-01 — 사용자 "사진으로는 우리 기록만"). 갤러리 · 카메라 사진은 받지 않는다.
 * 기록을 고르면 기록 공유 카드([RunShareCard] — 거리 · 시간 · 페이스, 경로가 있으면 지도)를 앱이 그려 보낸다.
 */
private const val RECORD_LIMIT = 30

/** 보낼 수 있는 기록 — 최근 [RECORD_LIMIT] 개(무효 러닝은 기록 목록이 이미 뺀다) */
@Composable
internal fun ChatRecordList(onPick: (RunRecordRow) -> Unit) {
    val staged = ChatRecordPickerForTest.rows
    val flow = remember { AppServices.runRecordsRepository.rows(TimeRange(0L, Long.MAX_VALUE), RECORD_LIMIT) }
    val mine by flow.collectAsStateWithLifecycle(initialValue = null)
    val rows = (staged ?: mine)?.filter { it.distanceMeters > 0.0 || it.durationSec > 0 }
    val ink = blueInk()
    when {
        rows == null -> Unit
        rows.isEmpty() -> Text(
            stringResource(Res.string.chat_record_empty), style = blueText(16.sp, ink.secondary, FontWeight.Medium),
            modifier = Modifier.padding(vertical = 16.dp).testTag("chat-record-empty"),
        )
        else -> LazyColumn(Modifier.fillMaxWidth().heightIn(max = 360.dp)) {
            items(rows, key = { it.id }) { row -> ChatRecordRow(row) { onPick(row) } }
        }
    }
}

@Composable
private fun ChatRecordRow(row: RunRecordRow, onClick: () -> Unit) {
    val ink = blueInk()
    val day = remember(row.startedAt) {
        com.stepup.android.domain.DatePattern.mediumDate(androidx.compose.ui.text.intl.Locale.current.language, kotlin.time.Instant.fromEpochMilliseconds(row.startedAt).toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault()))
    }
    val km = "${com.stepup.android.domain.formatFixed((row.distanceMeters / 1000.0).toDouble(), 2)}"
    Row(
        Modifier.fillMaxWidth().heightIn(min = 60.dp)
            .feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(start = 4.dp, end = 2.dp, top = 10.dp, bottom = 10.dp)
            .testTag("chat-record-${row.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(stringResource(Res.string.chat_record_line, km, formatDuration(row.durationSec)),
                style = blueText(17.sp, ink.text, FontWeight.SemiBold))
            Text(day, style = blueText(14.sp, ink.secondary, FontWeight.Medium))
        }
    }
}

/** 기록 하나 → 보낼 사진(기록 카드). 그리지 못하면 null */
internal suspend fun recordChatPhoto(context: Context, row: RunRecordRow, labels: RunShareCard.Labels): ChatPhoto? {
    val route = if (row.hasTrack && ChatRecordPickerForTest.rows == null) {
        runCatching { AppServices.runRecordsRepository.route(row.id) }.getOrDefault(emptyList())
    } else emptyList()
    val km = row.distanceMeters / 1000.0
    val pace = if (km >= 0.05 && row.durationSec > 0) formatPacePrime((row.durationSec / km).toLong()) else "—"
    val bitmap = withContext(Dispatchers.Default) {
        runCatching { RunShareCard.render(context, km, formatDuration(row.durationSec), pace, route, labels) }.getOrNull()
    } ?: return null
    return AppServices.crewChat.photoOf(bitmap)
}
