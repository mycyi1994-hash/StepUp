package com.stepup.android.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/** The only source of tab ownership and shared-chrome visibility. */
object AppChromePolicy {
    enum class Header { Main, Detail, Focus, Form }

    data class Destination(val route: String, val parent: Screen, val header: Header) {
        val showBottomBar: Boolean get() = header == Header.Main || header == Header.Detail
    }

    /**
     * 하단 탭 넷 — 러닝 / 함께 뛰기 / 신발 / 내 정보. 러닝은 혼자 달리기, 함께 뛰기는 크루 러닝 · 번개러닝 · 크루 · 이야기
     * (2026-10-26 사용자 "한 탭에서 다 해결" — 예전 커뮤니티 탭 자리를 둘째로 옮겼다. 길 이름 "community" 는 그대로).
     * 뽑기는 신발 탭 안의 글자 탭이다. 2026-11-17 아이템 탭(가방 — 서버 0106)을 신발과 내 정보 사이에 더해 다섯이다
     * (사용자 "아이템 탭만 추가").
     */
    val tabs: List<Screen> = listOf(Screen.Run, Screen.Community, Screen.Customize, Screen.Bag, Screen.Profile)

    /**
     * 화면이 잠깐 하단 탭을 걷는 중 — 뽑기 탭의 결과 확인 중 · 상자 열기 · 결과 · 지연 확인(신발 뽑기 디자인 04–08 · 19,
     * 로고 · 잔액 머리는 그대로 둔다). 뽑기 화면이 그 흐름에 들어갈 때 켜고, 메인으로 돌아오거나 화면을 떠나면 끈다.
     * 뽑기 길([Routes.MYSTERY_BOX])에서만 읽는다.
     */
    var immersive by mutableStateOf(false)

    /** 지금 길에서 하단 탭을 걷는가 */
    fun immersiveAt(route: String?): Boolean = immersive && destination(route)?.route == Routes.MYSTERY_BOX

    val destinations: List<Destination> = listOf(
        Destination(Screen.Run.route, Screen.Run, Header.Main),
        Destination(Screen.Community.route, Screen.Community, Header.Main),
        Destination(Screen.Customize.route, Screen.Customize, Header.Main),
        Destination(Screen.Bag.route, Screen.Bag, Header.Main),
        Destination(Screen.Profile.route, Screen.Profile, Header.Main),
        // 신발 뽑기 — 신발 탭의 뽑기 글자 탭(2026-10-26). 결과 확인 · 상자 열기 · 결과 동안은 [immersive] 로 하단 탭을 걷는다
        Destination(Routes.MYSTERY_BOX, Screen.Customize, Header.Main),
        Destination(Routes.RUN_ROUTE, Screen.Run, Header.Focus),
        Destination(Routes.RUN_MENU, Screen.Run, Header.Detail),
        Destination(Routes.RUN_GOALS, Screen.Run, Header.Focus),
        Destination(Routes.RUN_GOAL_HISTORY, Screen.Run, Header.Focus),
        Destination(Routes.RUN_COURSE, Screen.Run, Header.Focus),
        Destination(Routes.RUN_CREW, Screen.Run, Header.Focus),
        // 크루 러닝 — 열린 대기실 · 러닝 만들기(2026-10-24). 크루 화면처럼 하단 탭 없이 자기 머리. 함께 뛰기 탭 밑(2026-10-26)
        Destination(Routes.CREW_ROOMS, Screen.Community, Header.Focus),
        Destination(Routes.CREW_ROOM_NEW, Screen.Community, Header.Focus),
        Destination(Routes.RUN_DIET, Screen.Run, Header.Focus),
        Destination(Routes.RUN_DIET_PLAN, Screen.Run, Header.Focus),
        Destination(Routes.RUN_DIET_EDIT, Screen.Run, Header.Focus),
        Destination(Routes.NEWS, Screen.Run, Header.Detail),
        Destination(Routes.EVENTS, Screen.Run, Header.Detail),
        // 코스(K09~K18) — 러닝 화면들처럼 하단 탭 없이(러닝 전체 리메이크 2026-10-02)
        Destination(Routes.COURSES, Screen.Run, Header.Focus),
        Destination(Routes.RUNNER_MARKET, Screen.Customize, Header.Detail),
        Destination(Routes.ITEMS, Screen.Customize, Header.Detail),
        Destination(Routes.SNEAKER_DEX, Screen.Customize, Header.Detail),
        Destination(Routes.SNEAKER, Screen.Customize, Header.Detail),
        Destination(Routes.SNEAKER_UPGRADE, Screen.Customize, Header.Detail),
        Destination(Routes.MARKET_MODEL, Screen.Customize, Header.Detail),
        Destination(Routes.MAP, Screen.Community, Header.Detail),
        // 크루 순위(2026-12-01 시안 ranking-01) — 러닝 시작 메뉴에서 연다. 자기 머리 · 하단 탭은 보인다
        Destination(Routes.RANKING, Screen.Run, Header.Detail),
        // 개인 순위(예전 리더보드 2026-10-17) — 늘 남색 전면 화면이라 하단 탭 없이
        Destination(Routes.RANKING_PERSONAL, Screen.Run, Header.Focus),
        Destination(Routes.CREW_BOARD, Screen.Community, Header.Detail),
        // 크루 러닝 대기실(러닝 리메이크 CR04–CR08) — 러닝 화면 머리, 하단 탭 없이
        Destination(Routes.LOBBY, Screen.Community, Header.Focus),
        Destination(Routes.FLASH_DETAIL, Screen.Community, Header.Detail),
        Destination(Routes.FLASH_LOBBY, Screen.Community, Header.Focus),
        Destination(Routes.CREW_CREATE, Screen.Community, Header.Form),
        Destination(Routes.POST_COMPOSE, Screen.Community, Header.Form),
        // 동네 이야기 — 각 화면이 자기 머리(뒤로 · 제목)를 그린다. 하단 탭 없이 댓글 입력 · 올리기가 아래에 선다
        Destination(Routes.STORY_DETAIL, Screen.Community, Header.Form),
        Destination(Routes.STORY_COMPOSE, Screen.Community, Header.Form),
        Destination(Routes.STORY_MAP, Screen.Community, Header.Form),
        Destination(Routes.STORY_LOCATION, Screen.Community, Header.Form),
        Destination(Routes.STORY_REGION, Screen.Community, Header.Form),
    ) + com.stepup.android.ui.screens.community.crew.CrewRoutes.ALL.map {
        // 크루 명함형(확정 2번) — 상세 · 신청 · 멤버 · 목표 · 만들기 · 관리는 자기 머리(뒤로 · 제목)와 아래 큰 버튼 하나
        Destination(it, Screen.Community, Header.Form)
    } + com.stepup.android.ui.screens.community.chat.ChatRoutes.ALL.map {
        // 크루 채팅 — 대화는 본문과 입력창을 넓게 쓰도록 하단 탭을 숨기고, 뒤로 가면 대화 목록(또는 들어온 곳)
        Destination(it, Screen.Community, Header.Form)
    } + com.stepup.android.ui.screens.community.home.CrewHomeRoutes.ALL.map {
        // 내 크루 홈(확정 4번) — 홈과 상세는 자기 머리(뒤로 · 제목 · 더보기)와 아래 큰 버튼 하나, 뒤로 가면 들어온 곳
        Destination(it, Screen.Community, Header.Form)
    } + com.stepup.android.ui.screens.coaching.CoachingRoutes.ALL.map {
        // AI 코칭(2026-10-16) — 러닝 탭 아래 상세. 하단 탭은 그대로 두고 머리(뒤로 · 로고 · 설정)는 화면이 공용 머리로 그린다
        Destination(it, Screen.Run, Header.Detail)
    } + listOf(
        Destination(Routes.WALLET, Screen.Profile, Header.Detail),
        Destination(Routes.CHAIN_ACTIVITY, Screen.Profile, Header.Detail),
        Destination(Routes.NOTIFICATIONS, Screen.Profile, Header.Detail),
        Destination(Routes.NOTICE, Screen.Profile, Header.Detail),
        Destination(Routes.ACHIEVEMENTS, Screen.Profile, Header.Detail),
        Destination(Routes.CHALLENGES, Screen.Run, Header.Detail),
        // 스댕이 키우기 미리보기 — 방 그림이 머리까지 덮는다(자기 머리 · 하단 탭 없이)
        Destination(Routes.PUP, Screen.Run, Header.Form),
        // 스댕이 처음 시작 · 앨범(0140 확장판) — 방과 같이 자기 머리 · 하단 탭 없이
        Destination(Routes.PUP_INTRO, Screen.Run, Header.Form),
        Destination(Routes.PUP_ALBUM, Screen.Run, Header.Form),
        // 업데이트 내역 — 내 정보 탭 밑(하단 탭 그대로)
        Destination(Routes.UPDATE_HISTORY, Screen.Profile, Header.Detail),
        Destination(Routes.ANALYTICS, Screen.Profile, Header.Detail),
        // 프로필 수정 — 하단 탭 없이 자기 머리(뒤로 가면 내 정보)
        Destination(Routes.PROFILE_EDIT, Screen.Profile, Header.Form),
        // 내 러닝 기록 — 목록 · 통계는 내 정보 탭과 함께, 상세 · 경로 확대는 뒤로 가기 중심(하단 탭 없이 자기 머리)
        Destination(Routes.RECORDS, Screen.Profile, Header.Detail),
        Destination(Routes.RECORD_STATS, Screen.Profile, Header.Detail),
        Destination(Routes.RUN_RECORD, Screen.Profile, Header.Form),
        Destination(Routes.RUN_RECORD_MAP, Screen.Profile, Header.Form),
        Destination(Routes.HISTORY_MAP, Screen.Profile, Header.Detail),
        Destination(Routes.SETTINGS, Screen.Profile, Header.Detail),
        Destination(Routes.SETTINGS_NOTIFICATIONS, Screen.Profile, Header.Detail),
        Destination(Routes.SETTINGS_PRIVACY, Screen.Profile, Header.Detail),
        Destination(Routes.SETTINGS_SUPPORT, Screen.Profile, Header.Detail),
        // 사용 안내 다시 보기(시작·로그인·첫 사용 v1 시안 20) — 설정 밑, 하단 탭 없이 자기 머리와 아래 "러닝 홈으로"
        Destination(Routes.SETTINGS_GUIDE, Screen.Profile, Header.Form),
        Destination(Routes.SETTINGS_CONNECTED, Screen.Profile, Header.Detail),
        Destination(Routes.SETTINGS_LANGUAGE, Screen.Profile, Header.Detail),
        Destination(Routes.SETTINGS_EXPERIENCE, Screen.Profile, Header.Detail),
        Destination(Routes.SETTINGS_THEME, Screen.Profile, Header.Detail),
        Destination(Routes.INVITE, Screen.Profile, Header.Detail),
        Destination(Routes.BETA_CODES, Screen.Profile, Header.Detail),
        // 챌린지 기록은 챌린지 화면(러닝 탭 아래) 안에서 연다(2026-10-17 — 내 정보 줄을 뺐다)
        Destination(Routes.CHALLENGE_HISTORY, Screen.Run, Header.Detail),
    )

    /**
     * 이 길에서 위치를 미리 잡아 둘까(`LocationWarmup`, 2026-10-17 "키자마자 잡아두면 안되냐") — 러닝 탭(앱의 첫 화면)과 그 아래
     * 화면(시작 메뉴 · 3-2-1 · 러닝 중 등), 크루 · 번개 대기실. 다른 탭에서는 GPS 를 켜 두지 않는다.
     */
    fun warmsLocation(route: String?): Boolean {
        val destination = destination(route) ?: return false
        return destination.parent == Screen.Run || destination.route == Routes.LOBBY || destination.route == Routes.FLASH_LOBBY
    }

    /** Accept both NavHost route templates and concrete/deep-link route values. */
    fun destination(route: String?): Destination? {
        if (route == null) return null
        val path = route.substringBefore('?')
        destinations.firstOrNull { it.route.substringBefore('?') == path }?.let { return it }
        val segments = path.split('/')
        return destinations.firstOrNull { entry ->
            val pattern = entry.route.substringBefore('?').split('/')
            pattern.size == segments.size && pattern.zip(segments).all { (part, value) ->
                part == value || (part.startsWith('{') && part.endsWith('}') && value.isNotBlank())
            }
        }
    }
}
