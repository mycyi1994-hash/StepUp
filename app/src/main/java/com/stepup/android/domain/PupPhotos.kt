package com.stepup.android.domain

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/*
 * 방 사진(서버 0143 pup_photos, 기획서 14.15 · P-22 X24_photo_album). 사진은 그림 파일이 아니라 그 단계에 이르렀을 때의 방 상태
 * (0142 economy.pup_photo_state — room_color · room_slots · wear · color · name · room_theme · persona)이고, 앱이 그 값으로 방을 다시 그린다.
 */

/** 한 단계의 사진 — [look] 은 상태 칸을 방 그리기 값으로 읽은 것(칸이 없으면 기본 방) */
data class PupPhoto(val stage: Int, val at: String?, val look: PupLook, val name: String?)

data class PupPhotos(val ok: Boolean, val reason: String?, val season: Int?, val photos: List<PupPhoto>) {
    /** 단계 → 사진(같은 단계가 둘이면 뒤의 것) */
    val byStage: Map<Int, PupPhoto> get() = photos.associateBy { it.stage }

    companion object {
        fun parse(body: String): PupPhotos? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            val ok = (o["ok"] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content?.let { it == "true" } ?: o.containsKey("photos")
            val photos = (o["photos"] as? JsonArray).orEmpty().mapNotNull { e ->
                val p = e as? JsonObject ?: return@mapNotNull null
                val stage = p.num("stage")?.takeIf { it in 1..7 } ?: return@mapNotNull null
                val state = p["state"] as? JsonObject ?: JsonObject(emptyMap())
                PupPhoto(stage, p.text("at"), PupLook.of(state), state.text("name"))
            }.sortedBy { it.stage }
            PupPhotos(ok, o.text("reason"), o.num("season"), photos)
        }.getOrNull()

        private fun JsonObject.text(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull && it.isString }?.content
        private fun JsonObject.num(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content?.toDoubleOrNull()?.toInt()
    }
}
