package com.stepup.android.data.remote

import com.stepup.android.domain.PupAlbumBook
import com.stepup.android.domain.PupFriendList
import com.stepup.android.domain.PupFriendRoom
import com.stepup.android.domain.PupMoreReply
import com.stepup.android.domain.PupPhotos
import com.stepup.android.domain.PupQuests
import com.stepup.android.domain.PupWeek
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

/**
 * 스댕이 키우기 1-b · 1-b+ 서버 호출(0140 ~ 0142, docs/pup-economy-contract-2026-12.md 4 · 8절):
 * pup_me 의 week 칸 · pup_week_claim · pup_claim(주간 미션 코드) · pup_quests · pup_quest_claim · pup_album · pup_friends · pup_friend_room ·
 * pup_half_seen · pup_photos(0143).
 * 함수가 없으면(PGRST202 · 404) [PupCall.Missing].
 */
class PupMoreApi(private val server: StepUpServer) : PupMoreBackend {

    override suspend fun week(): PupCall<PupWeek> = PupApi.callOf(rpc("pup_me", "{}"), PupWeek::parse)

    override suspend fun weekClaim(monday: String, n: Int): PupCall<PupMoreReply> = reply("pup_week_claim", buildJsonObject {
        put("p_monday", JsonPrimitive(monday)); put("p_n", JsonPrimitive(n))
    })

    override suspend fun weekMissionClaim(code: String): PupCall<PupMoreReply> =
        reply("pup_claim", buildJsonObject { put("p_code", JsonPrimitive(code)) })

    override suspend fun quests(): PupCall<PupQuests> = PupApi.callOf(rpc("pup_quests", "{}"), PupQuests::parse)

    override suspend fun questClaim(code: String): PupCall<PupMoreReply> =
        reply("pup_quest_claim", buildJsonObject { put("p_code", JsonPrimitive(code)) })

    override suspend fun album(): PupCall<PupAlbumBook> = PupApi.callOf(rpc("pup_album", "{}"), PupAlbumBook::parse)

    override suspend fun friends(): PupCall<PupFriendList> = PupApi.callOf(rpc("pup_friends", "{}"), PupFriendList::parse)

    override suspend fun friendRoom(userId: String): PupCall<PupFriendRoom> =
        PupApi.callOf(rpc("pup_friend_room", buildJsonObject { put("p_friend", JsonPrimitive(userId)) }.toString()), PupFriendRoom::parse)

    override suspend fun halfSeen(stage: Int): PupCall<PupMoreReply> =
        reply("pup_half_seen", buildJsonObject { put("p_stage", JsonPrimitive(stage)) })

    override suspend fun photos(season: Int?): PupCall<PupPhotos> = PupApi.callOf(
        rpc("pup_photos", buildJsonObject { put("p_season", season?.let { JsonPrimitive(it) } ?: kotlinx.serialization.json.JsonNull) }.toString()),
        PupPhotos::parse,
    )

    private suspend fun rpc(name: String, body: String): ServerResult<String> =
        server.authed { token -> server.http.post("${server.restUrl}/rpc/$name", body, server.headers(token)) }

    private suspend fun reply(name: String, body: JsonObject): PupCall<PupMoreReply> =
        PupApi.callOf(rpc(name, body.toString()), PupMoreReply::parse)
}

/** 1-b · 1-b+ 서버 호출 — 검사에서는 가짜로 바꾼다 */
interface PupMoreBackend {
    suspend fun week(): PupCall<PupWeek>
    suspend fun weekClaim(monday: String, n: Int): PupCall<PupMoreReply>
    suspend fun weekMissionClaim(code: String): PupCall<PupMoreReply>
    suspend fun quests(): PupCall<PupQuests>
    suspend fun questClaim(code: String): PupCall<PupMoreReply>
    suspend fun album(): PupCall<PupAlbumBook>
    suspend fun friends(): PupCall<PupFriendList>
    suspend fun friendRoom(userId: String): PupCall<PupFriendRoom>

    /** 게이지 50% 장면을 봤다(0143) — 서버에 함수가 없으면 Missing */
    suspend fun halfSeen(stage: Int): PupCall<PupMoreReply> = PupCall.Missing

    /** 방 사진(0143) — [season] null 이면 지금 시즌 */
    suspend fun photos(season: Int?): PupCall<PupPhotos> = PupCall.Missing
}
