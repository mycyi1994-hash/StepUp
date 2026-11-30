package com.stepup.android.data.repo

/**
 * 저장소가 남기는 사용 기록(안드로이드 core/Analytics 의 저장소 쪽 자리, 2026-11-03 iOS C5) — 앱이 [sink] 를 채운다.
 * 안드로이드는 Firebase Analytics 로, iOS 는 붙이기 전까지 아무것도 남기지 않는다.
 */
interface RepoEventSink {
    fun crewJoined(requested: Boolean) {}
    fun crewCreated() {}
    fun postWritten(category: String) {}
    fun flashJoined() {}
    fun partyStarted(size: Int) {}
    fun courseShared() {}
    fun crewInviteShared() {}
}

object RepoEvents {
    var sink: RepoEventSink = object : RepoEventSink {}
}

/** 이 폰이 지금 뛰는 러닝(안드로이드 WalkSessionService · iOS 러닝 세션) — 모임 방에 위치를 보낼지 정한다 */
data class GroupRunState(val active: Boolean, val paused: Boolean, val inGroup: Boolean) {
    companion object {
        val NONE = GroupRunState(active = false, paused = false, inGroup = false)
    }
}

/**
 * 저장소가 화면 밖에서 읽는 앱 상태(안드로이드 ServiceLocator · WalkSessionService 를 바로 보던 자리 — 공용 코드). 앱이 켜질 때 채운다.
 */
object RepoHooks {
    /** 지금 러닝이 켜져 있는가 — 신발을 바꾸지 않는다(서버는 올릴 때 신은 신발로 매긴다). 모르면 false */
    @kotlin.concurrent.Volatile
    var runActive: () -> Boolean = { false }

    /** 지금의 신발 규칙 저장소(경제 4판) — 앱이 만들면 넣는다. 없으면 [shoeRulesNow] 가 서버 0116 과 같은 기본값 */
    @kotlin.concurrent.Volatile
    var shoeRules: ShoeRulesRepository? = null
}
