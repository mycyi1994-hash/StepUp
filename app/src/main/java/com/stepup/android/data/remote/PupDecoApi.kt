package com.stepup.android.data.remote

import com.stepup.android.domain.PupDecoItem
import com.stepup.android.domain.PupReply
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

/**
 * 스댕이 꾸미기 · 방 테마 · 성격(서버 0141 · 0142 — docs/pup-economy-contract-2026-12.md).
 * 쓰기는 늘 {ok, reason?} + 지금 화면 값(pup_me 모양)을 돌려준다. 서버에 함수가 없으면 [PupCall.Missing] — 꾸미기만 숨긴다.
 */
interface PupDecoBackend {
    suspend fun list(): PupCall<List<PupDecoItem>>
    suspend fun wear(slot: String, code: String?, color: Int): PupCall<PupReply>
    suspend fun colorSet(color: String): PupCall<PupReply>
    suspend fun roomColorSet(color: String): PupCall<PupReply>
    suspend fun roomPlace(spot: String, code: String?, color: Int): PupCall<PupReply>
    /** 졸업 액자 — p_item {"frame": 시즌} */
    suspend fun roomPlaceFrame(spot: String, season: Int): PupCall<PupReply>
    suspend fun photoSave(): PupCall<PupReply>
    suspend fun themeSet(theme: String): PupCall<PupReply>
    suspend fun themePick(theme: String): PupCall<PupReply>
    suspend fun personaSet(persona: String): PupCall<PupReply>
    suspend fun propLog(day: String, uses: JsonObject): PupCall<PupReply>
    suspend fun exchange(code: String, req: String): PupCall<PupReply>
}

class PupDecoApi(private val server: StepUpServer) : PupDecoBackend {

    override suspend fun list(): PupCall<List<PupDecoItem>> = PupApi.callOf(rpc("pup_deco_list", "{}"), PupDecoItem::parseList)

    override suspend fun wear(slot: String, code: String?, color: Int) = reply("pup_deco_wear", buildJsonObject {
        put("p_slot", JsonPrimitive(slot)); put("p_code", code.json()); put("p_color", JsonPrimitive(color))
    })

    override suspend fun colorSet(color: String) = reply("pup_color_set", buildJsonObject { put("p_color", JsonPrimitive(color)) })

    override suspend fun roomColorSet(color: String) = reply("pup_room_color_set", buildJsonObject { put("p_color", JsonPrimitive(color)) })

    override suspend fun roomPlace(spot: String, code: String?, color: Int) = reply("pup_room_place", buildJsonObject {
        put("p_spot", JsonPrimitive(spot))
        put("p_item", code?.let { buildJsonObject { put("code", JsonPrimitive(it)); put("c", JsonPrimitive(color)) } } ?: JsonNull)
    })

    override suspend fun roomPlaceFrame(spot: String, season: Int) = reply("pup_room_place", buildJsonObject {
        put("p_spot", JsonPrimitive(spot)); put("p_item", buildJsonObject { put("frame", JsonPrimitive(season)) })
    })

    override suspend fun photoSave() = reply("pup_photo_save", JsonObject(emptyMap()))

    override suspend fun themeSet(theme: String) = reply("pup_room_theme_set", buildJsonObject { put("p_theme", JsonPrimitive(theme)) })

    override suspend fun themePick(theme: String) = reply("pup_room_theme_pick", buildJsonObject { put("p_theme", JsonPrimitive(theme)) })

    override suspend fun personaSet(persona: String) = reply("pup_persona_set", buildJsonObject { put("p_persona", JsonPrimitive(persona)) })

    override suspend fun propLog(day: String, uses: JsonObject) = reply("pup_prop_log", buildJsonObject {
        put("p_day", JsonPrimitive(day)); put("p_uses", uses)
    })

    override suspend fun exchange(code: String, req: String) = reply("pup_exchange", buildJsonObject {
        put("p_code", JsonPrimitive(code)); put("p_req", JsonPrimitive(req))
    })

    private fun String?.json(): JsonElement = this?.let { JsonPrimitive(it) } ?: JsonNull

    private suspend fun rpc(name: String, body: String): ServerResult<String> =
        server.authed { token -> server.http.post("${server.restUrl}/rpc/$name", body, server.headers(token)) }

    private suspend fun reply(name: String, body: JsonObject): PupCall<PupReply> = PupApi.callOf(rpc(name, body.toString()), PupReply::parse)
}
