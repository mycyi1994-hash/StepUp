package com.stepup.android.data.remote

import com.stepup.android.domain.QuestBoxOpen
import com.stepup.android.domain.UrgentQuest
import com.stepup.android.domain.UrgentQuestNow
import com.stepup.android.domain.UrgentQuestResult
import java.time.Instant

/**
 * 긴급 퀘스트(서버 0146). 서버에 함수가 없으면 [ChallengeResult.Missing] — 카드를 그리지 않는다.
 * 거절 · 끊김 모양은 챌린지와 같은 [ChallengeResult] 를 쓴다.
 */
class UrgentQuestApi(private val server: StepUpServer) {

    suspend fun now(): ChallengeResult<UrgentQuestNow> = call("urgent_quest_now", "{}") { UrgentQuestNow.parse(it) }

    suspend fun join(quest: Long, join: Boolean): ChallengeResult<UrgentQuest> =
        call("urgent_quest_join", "{\"p_quest\":$quest,\"p_join\":$join}") { UrgentQuest.parseCard(it) }

    suspend fun ping(quest: Long, km: Double): ChallengeResult<UrgentQuest> =
        call("urgent_quest_ping", "{\"p_quest\":$quest,\"p_km\":${kmText(km)}}") { UrgentQuest.parseCard(it) }

    suspend fun notify(on: Boolean): ChallengeResult<Boolean> =
        call("urgent_quest_notify_set", "{\"p_on\":$on}") { it.trim().toBooleanStrictOrNull() }

    suspend fun result(startedAt: Long): ChallengeResult<UrgentQuestResult> =
        call("urgent_quest_result", "{\"p_started_at\":\"${Instant.ofEpochMilli(startedAt)}\"}") { UrgentQuestResult.parse(it) }

    /** 요청 번호가 같으면 서버는 처음 결과를 다시 준다(답을 잃고 다시 눌러도 상자 하나) */
    suspend fun openBox(request: String): ChallengeResult<QuestBoxOpen> =
        call("quest_box_open", "{\"p_request\":\"${request.filter { it.isLetterOrDigit() || it == '-' }}\"}") { QuestBoxOpen.parse(it) }

    private suspend fun <T> call(fn: String, body: String, parse: (String) -> T?): ChallengeResult<T> =
        ChallengeApi.resultOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/$fn", body, server.headers(token)) }, parse)

    companion object {
        internal fun kmText(km: Double): String = "%.3f".format(java.util.Locale.ROOT, km.coerceIn(0.0, 100.0).takeIf { it.isFinite() } ?: 0.0)
    }
}
