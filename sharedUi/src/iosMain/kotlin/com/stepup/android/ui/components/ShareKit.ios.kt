package com.stepup.android.ui.components

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import com.stepup.android.domain.GeoPoint
import org.jetbrains.compose.resources.DrawableResource

/** iOS — 그림 카드는 아직 없다(ShareKit.kt). 시트는 같은 글 · 링크를 기기 공유 창으로 보낸다 */
actual abstract class ShareContext

actual class ShareImage

@Composable
actual fun StepUpShareSheet(
    options: List<ShareCardOption>,
    text: String,
    fileName: String,
    onDismiss: () -> Unit,
    title: String,
    link: String?,
) {
    LaunchedEffect(Unit) {
        val body = if (link.isNullOrBlank() || text.contains(link)) text else "$text\n$link"
        runCatching { com.stepup.android.core.ExternalIntents.shareText(body) }
        onDismiss()
    }
}

actual object ShareCardRenderer {
    actual fun runMap(context: ShareContext, track: List<GeoPoint>, km: String, time: String, pace: String, footer: String): ShareImage? = null
    actual fun runRecord(context: ShareContext, title: String, km: String, stats: List<ShareCards.Stat>): ShareImage? = null
    actual fun runShoe(context: ShareContext, shoe: ShareCards.ShoeFace, line: String, km: String, time: String, pace: String): ShareImage? = null
    actual fun ranking(context: ShareContext, title: String, rank: String, change: String?, name: String, stats: List<ShareCards.Stat>): ShareImage? = null
    actual fun newShoe(context: ShareContext, shoe: ShareCards.ShoeFace, line: String): ShareImage? = null
    actual fun drawTen(context: ShareContext, best: ShareCards.ShoeFace, summary: String, title: String): ShareImage? = null
    actual fun invite(context: ShareContext, title: String, name: String, lines: List<String>, code: String?, photo: ShareImage?): ShareImage? = null
    actual fun shoeArt(context: ShareContext, res: DrawableResource?): ShareImage? = null
}
