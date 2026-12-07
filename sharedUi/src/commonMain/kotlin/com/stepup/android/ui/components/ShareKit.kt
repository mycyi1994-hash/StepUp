package com.stepup.android.ui.components

import androidx.compose.runtime.Composable
import com.stepup.android.domain.GeoPoint
import com.stepup.ui.res.*
import org.jetbrains.compose.resources.DrawableResource
import org.jetbrains.compose.resources.stringResource

/**
 * 13차 공유(자랑하기) — 공용 화면이 쓰는 모양(2026-11-30 main 합치기). 그림 · 시트는 기기마다:
 * 안드로이드는 main 의 그림 그대로(android.graphics — ShareCards.android.kt · ShareSheet.android.kt),
 * iOS 는 아직 그림 카드 없이 글만 기기 공유 창으로 보낸다(같은 글 · 링크).
 */
expect abstract class ShareContext

/** 보낼 그림 한 장(안드로이드 Bitmap) */
expect class ShareImage

data class ShareCardOption(
    val key: String,
    val label: String,
    val render: suspend (ShareContext) -> ShareImage?,
)

/** 모든 공유가 같은 시트 — 위에 보낼 카드 미리보기, 아래 보낼 곳(안드로이드). iOS 는 기기 공유 창 */
@Composable
expect fun StepUpShareSheet(
    options: List<ShareCardOption>,
    text: String,
    fileName: String,
    onDismiss: () -> Unit,
    title: String = stringResource(Res.string.share_sheet_title),
    link: String? = null,
)

/** 9:16(1080 × 1920) 공유 카드 — 글은 부르는 쪽이 현지화해 넘긴다. SUP 는 적지 않는다 */
object ShareCards {
    const val W = 1080
    const val H = 1920

    /** 줄 하나 — 작은 이름표 위 큰 값 */
    data class Stat(val label: String, val value: String)

    /** 카드 안 신발 얼굴(그림은 그릴 때 읽는다) */
    data class ShoeFace(val art: ShareImage?, val tier: String, val number: String, val name: String, val rim: Int)

    fun runMap(context: ShareContext, track: List<GeoPoint>, km: String, time: String, pace: String, footer: String): ShareImage? =
        ShareCardRenderer.runMap(context, track, km, time, pace, footer)

    fun runRecord(context: ShareContext, title: String, km: String, stats: List<Stat>): ShareImage? =
        ShareCardRenderer.runRecord(context, title, km, stats)

    fun runShoe(context: ShareContext, shoe: ShoeFace, line: String, km: String, time: String, pace: String): ShareImage? =
        ShareCardRenderer.runShoe(context, shoe, line, km, time, pace)

    fun ranking(context: ShareContext, title: String, rank: String, change: String?, name: String, stats: List<Stat>): ShareImage? =
        ShareCardRenderer.ranking(context, title, rank, change, name, stats)

    fun newShoe(context: ShareContext, shoe: ShoeFace, line: String): ShareImage? = ShareCardRenderer.newShoe(context, shoe, line)

    fun drawTen(context: ShareContext, best: ShoeFace, summary: String, title: String): ShareImage? =
        ShareCardRenderer.drawTen(context, best, summary, title)

    fun invite(context: ShareContext, title: String, name: String, lines: List<String>, code: String?, photo: ShareImage? = null): ShareImage? =
        ShareCardRenderer.invite(context, title, name, lines, code, photo)

    fun shoeArt(context: ShareContext, res: DrawableResource?): ShareImage? = ShareCardRenderer.shoeArt(context, res)
}

/** 카드 그리기(기기마다) — 못 그리면 null(시트가 "그림을 만들지 못했어요") */
expect object ShareCardRenderer {
    fun runMap(context: ShareContext, track: List<GeoPoint>, km: String, time: String, pace: String, footer: String): ShareImage?
    fun runRecord(context: ShareContext, title: String, km: String, stats: List<ShareCards.Stat>): ShareImage?
    fun runShoe(context: ShareContext, shoe: ShareCards.ShoeFace, line: String, km: String, time: String, pace: String): ShareImage?
    fun ranking(context: ShareContext, title: String, rank: String, change: String?, name: String, stats: List<ShareCards.Stat>): ShareImage?
    fun newShoe(context: ShareContext, shoe: ShareCards.ShoeFace, line: String): ShareImage?
    fun drawTen(context: ShareContext, best: ShareCards.ShoeFace, summary: String, title: String): ShareImage?
    fun invite(context: ShareContext, title: String, name: String, lines: List<String>, code: String?, photo: ShareImage?): ShareImage?
    fun shoeArt(context: ShareContext, res: DrawableResource?): ShareImage?
}
