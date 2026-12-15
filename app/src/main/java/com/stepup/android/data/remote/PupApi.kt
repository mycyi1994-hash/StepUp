package com.stepup.android.data.remote

import com.stepup.android.domain.PupAlbum
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupFeed
import com.stepup.android.domain.PupReply
import com.stepup.android.domain.PupState
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

/**
 * 스댕이 키우기. 0129(출석): `pup_me` 는 읽기만, `pup_feed` 는 오늘 밥(또는 간식)을 한 번 준다.
 * 0140(새 경제, 기획서 24.6): pup_visit · pup_claim · pup_claim_all · pup_eat · pup_play · pup_season_start · pup_rename ·
 * pup_graduate · pup_album. 응답 모양은 기획서 24.6 이 정본이고, 쓰기 함수는 늘 지금 화면 값(view)을 함께 돌려준다.
 * 서버에 함수가 없으면(PGRST202 · 404) [PupCall.Missing] — 화면은 0129 그대로(P-36).
 */
class PupApi(private val server: StepUpServer) : PupBackend {

    suspend fun me(): PupCall<PupState> = snapshot().map { it.state }

    override suspend fun snapshot(): PupCall<PupSnapshot> = callOf(rpc("pup_me", "{}"), PupSnapshot::parse)

    suspend fun feed(): PupCall<PupFeed> = callOf(rpc("pup_feed", "{}"), PupFeed::parse)

    override suspend fun visit(pettedOn: String?): PupCall<PupReply> =
        reply("pup_visit", buildJsonObject { put("p_petted_on", pettedOn?.let { JsonPrimitive(it) } ?: JsonNull) })

    override suspend fun claim(code: String, day: String?): PupCall<PupReply> = reply("pup_claim", buildJsonObject {
        put("p_code", JsonPrimitive(code))
        if (day != null) put("p_day", JsonPrimitive(day))
    })

    override suspend fun claimAll(): PupCall<PupReply> = reply("pup_claim_all", JsonObject(emptyMap()))

    override suspend fun eat(count: Int, req: String): PupCall<PupReply> =
        reply("pup_eat", buildJsonObject { put("p_count", JsonPrimitive(count)); put("p_req", JsonPrimitive(req)) })

    override suspend fun play(count: Int, req: String): PupCall<PupReply> =
        reply("pup_play", buildJsonObject { put("p_count", JsonPrimitive(count)); put("p_req", JsonPrimitive(req)) })

    override suspend fun seasonStart(name: String, gift: String): PupCall<PupReply> =
        reply("pup_season_start", buildJsonObject { put("p_name", JsonPrimitive(name)); put("p_gift", JsonPrimitive(gift)) })

    override suspend fun rename(name: String): PupCall<PupReply> =
        reply("pup_rename", buildJsonObject { put("p_name", JsonPrimitive(name)) })

    override suspend fun graduate(): PupCall<PupReply> = reply("pup_graduate", JsonObject(emptyMap()))

    override suspend fun album(): PupCall<PupAlbum> = callOf(rpc("pup_album", "{}"), PupAlbum::parse)

    private suspend fun rpc(name: String, body: String): ServerResult<String> =
        server.authed { token -> server.http.post("${server.restUrl}/rpc/$name", body, server.headers(token)) }

    private suspend fun reply(name: String, body: JsonObject): PupCall<PupReply> =
        callOf(rpc(name, body.toString()), PupReply::parse)

    private fun <A, B> PupCall<A>.map(f: (A) -> B): PupCall<B> = when (this) {
        is PupCall.Ok -> PupCall.Ok(f(value))
        PupCall.Missing -> PupCall.Missing
        PupCall.SignIn -> PupCall.SignIn
        PupCall.Failed -> PupCall.Failed
    }

    companion object {
        internal fun <T> callOf(result: ServerResult<String>, parse: (String) -> T?): PupCall<T> = when (result) {
            is ServerResult.Ok -> parse(result.value)?.let { PupCall.Ok(it) } ?: PupCall.Failed
            is ServerResult.Rejected -> if (RunnerLevelApi.missingFunction(result.reason)) PupCall.Missing else PupCall.Failed
            is ServerResult.SignInRequired -> PupCall.SignIn
            is ServerResult.Retry -> PupCall.Failed
        }
    }
}

/** pup_me 한 번의 답 — 0129 칸([state])과, 새 경제가 켜졌으면 [economy] */
data class PupSnapshot(val state: PupState, val economy: PupEconomy?) {
    companion object {
        fun parse(body: String): PupSnapshot? {
            val state = PupState.parse(body) ?: return null
            return PupSnapshot(state, if (state.on) PupEconomy.parse(body) else null)
        }
    }
}

/** 새 경제 서버 호출 — 검사에서는 가짜로 바꾼다 */
interface PupBackend {
    suspend fun snapshot(): PupCall<PupSnapshot>
    suspend fun visit(pettedOn: String?): PupCall<PupReply>
    suspend fun claim(code: String, day: String?): PupCall<PupReply>
    suspend fun claimAll(): PupCall<PupReply>
    suspend fun eat(count: Int, req: String): PupCall<PupReply>
    suspend fun play(count: Int, req: String): PupCall<PupReply>
    suspend fun seasonStart(name: String, gift: String): PupCall<PupReply>
    suspend fun rename(name: String): PupCall<PupReply>
    suspend fun graduate(): PupCall<PupReply>
    suspend fun album(): PupCall<PupAlbum>
}

sealed interface PupCall<out T> {
    data class Ok<T>(val value: T) : PupCall<T>

    /** 서버에 함수가 없다(0129 · 0140 전) — 앱이 켜진 동안 다시 묻지 않는다 */
    data object Missing : PupCall<Nothing>

    data object SignIn : PupCall<Nothing>

    /** 연결이 끊겼거나 읽지 못했다 — 다시 */
    data object Failed : PupCall<Nothing>
}
