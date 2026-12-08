package com.stepup.android.ui.screens.pup.anim

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import com.airbnb.lottie.LottieComposition
import com.airbnb.lottie.LottieCompositionFactory

/**
 * 스댕이 로티 읽기. 파일은 [PupAssetStore] 로 열고, 그림(anim/img/<해시>.webp — 같은 그림은 한 장)은
 * 한 곳의 비트맵 캐시에서 미리 채워 둔다(Lottie 가 asset 의 bitmap 을 먼저 본다). 부르는 쪽은 IO 스레드에서.
 */
object PupLottieLoader {
    @Volatile private var cachedIndex: PupAnimIndex? = null
    private val bitmaps = object : LruCache<String, Bitmap>(cacheBytes()) {
        override fun sizeOf(key: String, value: Bitmap): Int = value.allocationByteCount
    }
    private val compositions = LruCache<String, LottieComposition>(24)
    private val dressSizes = HashMap<String, Pair<Int, Int>>()

    private fun cacheBytes(): Int = (Runtime.getRuntime().maxMemory() / 8).coerceIn(16L shl 20, 96L shl 20).toInt()

    fun index(ctx: Context): PupAnimIndex? = cachedIndex ?: synchronized(this) {
        cachedIndex ?: runCatching {
            PupAssetStore.open(ctx, "anim/index.json")?.use { PupAnimIndex.parse(it.readBytes().decodeToString()) }
        }.getOrNull()?.also { cachedIndex = it }
    }

    /** [file] 은 anim/ 기준. [dress] 는 입힐 소품(PupDress — 단계 [stage] 값으로 붙인다), [color] 는 내 색([PupMyColor]) */
    fun load(ctx: Context, file: String, stage: Int, dress: List<String> = emptyList(), color: String = PupMyColor.BASE): LottieComposition? {
        val tint = PupMyColor.colored(color, stage)
        val key = "$file|${dress.joinToString(",")}|${if (tint) color else PupMyColor.BASE}"
        compositions.get(key)?.let { return it }
        val raw = PupAssetStore.open(ctx, "anim/$file")?.use { it.readBytes().decodeToString() } ?: return null
        val json = if (dress.isEmpty()) raw else PupDress.config(ctx)?.let { cfg ->
            runCatching { PupDress.dress(raw, dress, stage, cfg) { name -> dressSize(ctx, name) } }.getOrNull()
        } ?: raw
        val comp = runCatching { LottieCompositionFactory.fromJsonStringSync(json, null).value }.getOrNull() ?: return null
        attachImages(ctx, comp)
        if (tint) runCatching { PupMyColor.paint(ctx, comp, raw, file, stage, color) }
        compositions.put(key, comp)
        return comp
    }

    /** 효과 로티(anim/index.json fx — 그림은 파일 안에 담겨 있다) */
    fun loadFx(ctx: Context, name: String): LottieComposition? {
        val file = index(ctx)?.fx?.get(name) ?: return null
        return load(ctx, file, 0)
    }

    private fun attachImages(ctx: Context, comp: LottieComposition) {
        comp.images.values.forEach { asset ->
            if (asset.bitmap != null) return@forEach
            val name = asset.fileName ?: return@forEach
            if (name.startsWith("data:")) return@forEach
            val rel = if (asset.dirName == PupDress.DIR) "${PupDress.ASSET_DIR}/$name" else "anim/${asset.dirName.orEmpty()}$name"
            bitmap(ctx, rel)?.let { asset.bitmap = it }
        }
    }

    fun bitmap(ctx: Context, rel: String): Bitmap? {
        bitmaps.get(rel)?.let { return it }
        val bmp = runCatching { PupAssetStore.open(ctx, rel)?.use { BitmapFactory.decodeStream(it) } }.getOrNull() ?: return null
        bitmaps.put(rel, bmp)
        return bmp
    }

    private fun dressSize(ctx: Context, name: String): Pair<Int, Int>? = synchronized(dressSizes) {
        dressSizes[name] ?: runCatching {
            PupAssetStore.open(ctx, "${PupDress.ASSET_DIR}/$name.webp")?.use {
                val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeStream(it, null, o)
                if (o.outWidth > 0) o.outWidth to o.outHeight else null
            }
        }.getOrNull()?.also { dressSizes[name] = it }
    }

    /** 메모리가 모자랄 때(앱이 뒤로 갔을 때 등) */
    fun trim() { bitmaps.evictAll(); compositions.evictAll() }
}
