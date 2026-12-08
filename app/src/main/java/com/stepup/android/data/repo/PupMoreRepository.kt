package com.stepup.android.data.repo

import com.stepup.android.data.remote.PupCall
import com.stepup.android.data.remote.PupMoreBackend
import com.stepup.android.domain.PupAlbumBook
import com.stepup.android.domain.PupFriendList
import com.stepup.android.domain.PupFriendRoom
import com.stepup.android.domain.PupMoreReply
import com.stepup.android.domain.PupPhotos
import com.stepup.android.domain.PupQuests
import com.stepup.android.domain.PupWeek
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * 스댕이 키우기 1-b · 1-b+ 값 — 이번 주 도장([week]) · 도전 과제([quests]) · 같이 달린 사람 방 구경이 켜졌는지([friendsOn]).
 * 받기는 하나씩(Mutex) 보내고, 받은 뒤에는 [onChanged](키우기 방 값 — 사료 · 공 · 점) 를 다시 읽는다.
 * 키우기 방(PupRepository)과 따로 둔다 — 방 화면이 쓰는 pup_me 한 번에 이 칸들을 얹지 않으려고.
 */
class PupMoreRepository(
    private val backend: PupMoreBackend,
    private val onChanged: suspend () -> Unit = {},
) {
    private val _week = MutableStateFlow<PupWeek?>(null)
    val week: StateFlow<PupWeek?> = _week.asStateFlow()

    private val _quests = MutableStateFlow<PupQuests?>(null)
    val quests: StateFlow<PupQuests?> = _quests.asStateFlow()

    private val _friendsOn = MutableStateFlow<Boolean?>(null)

    /** 같이 달린 사람 방 구경(pup_friend_view_rule) — 모르면 null */
    val friendsOn: StateFlow<Boolean?> = _friendsOn.asStateFlow()

    private val lock = Mutex()

    suspend fun refreshWeek(): PupCall<PupWeek> = backend.week().also { if (it is PupCall.Ok) _week.value = it.value }

    suspend fun refreshQuests(): PupCall<PupQuests> = backend.quests().also { if (it is PupCall.Ok) _quests.value = it.value }

    suspend fun weekClaim(monday: String, n: Int): PupCall<PupMoreReply> = write { it.weekClaim(monday, n) }.also { refreshAfter(it, week = true) }

    suspend fun weekMissionClaim(code: String): PupCall<PupMoreReply> = write { it.weekMissionClaim(code) }.also { refreshAfter(it, week = true) }

    suspend fun questClaim(code: String): PupCall<PupMoreReply> = write { it.questClaim(code) }.also { refreshAfter(it, week = false) }

    suspend fun album(): PupCall<PupAlbumBook> = backend.album()

    suspend fun friends(): PupCall<PupFriendList> = backend.friends().also { r ->
        when (r) {
            is PupCall.Ok -> _friendsOn.value = !r.value.off
            PupCall.Missing -> _friendsOn.value = false
            else -> Unit
        }
    }

    suspend fun friendRoom(userId: String): PupCall<PupFriendRoom> = backend.friendRoom(userId)

    /** 게이지 50% 장면을 봤다고 남긴다(보상 없음 · 다시 불러도 같음). 성공하면 방 값(half.ready)을 다시 읽는다 */
    suspend fun halfSeen(stage: Int): PupCall<PupMoreReply> = write { it.halfSeen(stage) }.also { r ->
        if ((r as? PupCall.Ok)?.value?.ok == true) runCatching { onChanged() }
    }

    /** 방 사진(시즌 · null 이면 지금 시즌) */
    suspend fun photos(season: Int?): PupCall<PupPhotos> = backend.photos(season)

    private suspend fun write(call: suspend (PupMoreBackend) -> PupCall<PupMoreReply>): PupCall<PupMoreReply> = lock.withLock { call(backend) }

    private suspend fun refreshAfter(r: PupCall<PupMoreReply>, week: Boolean) {
        val v = (r as? PupCall.Ok)?.value ?: return
        v.week?.let { _week.value = it }
        if (!v.ok) return
        if (week && v.week == null) refreshWeek()
        refreshQuests()
        runCatching { onChanged() }
    }

    /** 계정이 바뀌면 앞 계정 값을 보이지 않는다 */
    fun forgetAccount() {
        _week.value = null
        _quests.value = null
        _friendsOn.value = null
    }

    /** 검사 · 캡처용 */
    fun setForTest(week: PupWeek?, quests: PupQuests?, friendsOn: Boolean? = null) {
        _week.value = week
        _quests.value = quests
        _friendsOn.value = friendsOn
    }
}
