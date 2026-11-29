package com.stepup.android.data.remote

import com.stepup.android.domain.BottlePour
import com.stepup.android.domain.CrewLuckPreview
import com.stepup.android.domain.LuckOdds
import com.stepup.android.domain.RunLuckResult
import com.stepup.android.domain.StatV5State
import java.time.Instant

/**
 * 능력치 대격변(경제 5판, 서버 0130). `my_sneakers_v5` — 규칙 · 신발마다 행운 · 착화감 · 배수 · 손상(읽기만),
 * `run_luck` — 러닝 하나의 착화감 · 행운 결과(시작 시각으로 찾는다). 서버에 0130 이 없으면 [PupCall.Missing](모두 숨긴다).
 * 답의 모양은 스댕이(0129)와 같은 [PupCall] 을 쓴다.
 */
class StatV5Api(private val server: StepUpServer) {

    suspend fun me(): PupCall<StatV5State> =
        PupApi.callOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/my_sneakers_v5", "{}", server.headers(token)) }, StatV5State::parse)

    suspend fun runLuck(startedAtMillis: Long): PupCall<RunLuckResult> {
        val body = "{\"p_started_at\":\"${Instant.ofEpochMilli(startedAtMillis)}\"}"
        return PupApi.callOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/run_luck", body, server.headers(token)) }, RunLuckResult::parse)
    }

    /** 확률 표(0131) — 서버 신발 번호 */
    suspend fun luckOdds(serverId: Long): PupCall<LuckOdds> =
        PupApi.callOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/luck_odds", "{\"p_sneaker\":$serverId}", server.headers(token)) }, LuckOdds::parse)

    /** 경험치 병을 그 신발에 붓는다(0131) */
    suspend fun pourBottle(serverId: Long): PupCall<BottlePour> =
        PupApi.callOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/xp_bottle_pour", "{\"p_sneaker\":$serverId}", server.headers(token)) }, BottlePour::parse)

    /** 크루 대기실 행운 미리보기(0131) — 5판이 아니거나 내 방이 아니면 null */
    suspend fun crewLuckPreview(partyId: Long): PupCall<CrewLuckPreview?> =
        PupApi.callOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/crew_luck_preview", "{\"p_party\":$partyId}", server.headers(token)) }) { body ->
            CrewLuckPreview.parse(body) ?: NONE
        }.let { if (it is PupCall.Ok && it.value === NONE) PupCall.Ok(null) else it }

    private companion object {
        val NONE = CrewLuckPreview(-1, 0.0, 0.0, 0.0)
    }
}
