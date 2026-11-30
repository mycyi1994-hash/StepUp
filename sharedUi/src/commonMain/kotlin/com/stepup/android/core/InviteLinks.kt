package com.stepup.android.core

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** 크루 초대 링크 · 알림 링크(안드로이드 core/InviteLinks.kt 와 같은 규칙) */
object InviteLinks {

    const val HOST = "stepupcrew.com"

    private val UUID = Regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")

    private val _pendingCrew = MutableStateFlow<String?>(null)

    /** 열어야 할 크루. 화면이 열고 나면 [consume] 한다. */
    val pendingCrew: StateFlow<String?> = _pendingCrew

    /**
     * [pendingCrew] 를 연 뒤 그 크루의 가입 신청 목록까지 열까 — 크루장이 받은 가입 신청 알림(`crew/<id>/requests`, 서버 0086).
     * [pendingCrew] 보다 먼저 정해 두고 [consume] 이 끈다.
     */
    @kotlin.concurrent.Volatile
    var pendingCrewRequests: Boolean = false
        private set

    private val _pendingChat = MutableStateFlow<String?>(null)

    /** 열어야 할 크루 채팅 방(크루 id). 화면이 열고 나면 [consumeChat] 한다. */
    val pendingChat: StateFlow<String?> = _pendingChat

    /**
     * 푸시 알림이 가리키는 글 · 번개 · 대기실(서버 0087 · 0088) — 크루 화면이 아니라 그 자리로 간다. 로그인 전에 눌렀으면
     * [pendingCrew] 처럼 들고 있다가 로그인한 뒤 앱 화면이 연다. 화면이 열고 나면 [consumePush] 한다.
     */
    sealed interface PushTarget {
        /** 댓글 · 답글 알림 — 그 글(`post/<id>`) */
        data class Post(val postId: Long) : PushTarget

        /** 번개러닝 알림 — 그 번개 글(`flash/<id>`) */
        data class Flash(val postId: Long) : PushTarget

        /** 크루 대기실이 열렸다는 알림 — 그 방(`room/<크루 id>/<방 번호>`) */
        data class Room(val crewId: String, val partyId: Long) : PushTarget

        /** 운영자가 아이템을 보냈다는 알림 — 아이템 탭(`bag`, 서버 0106) */
        data object Bag : PushTarget

        /** 보상 이벤트가 시작됐다는 알림 — 러닝 탭(`run`, 서버 0106) */
        data object RunTab : PushTarget

        /** 거래소 매물 · 입찰을 돌려받았다는 알림 — 신발 탭(`shoes`, 서버 0112 MARKET_RECLAIMED) */
        data object Shoes : PushTarget

        /** 앱 업데이트 보상(뽑기 · 상급 뽑기)이 왔다는 알림 — 신발 뽑기(`draw`, 서버 0112 UPDATE_REWARD) */
        data object Draw : PushTarget
    }

    private val _pendingPush = MutableStateFlow<PushTarget?>(null)

    /** 열어야 할 글 · 번개 · 대기실. 화면이 열고 나면 [consumePush] 한다. */
    val pendingPush: StateFlow<PushTarget?> = _pendingPush

    /** 이 크루로 초대하는 링크 */
    fun crewLink(crewId: String): String = "https://$HOST/c/$crewId"

    /** 이 번개러닝으로 부르는 링크 — 앱이 있으면 그 번개 글이 열린다(App Links `/f/`), 없으면 같은 초대 페이지가 설치를 안내한다 */
    fun flashLink(postId: Long): String = "https://$HOST/f/$postId"

    /** 링크에서 번개 글 번호를 꺼낸다. 우리 주소의 `/f/<번호>` 가 아니면 null — [crewIdOf] 와 같은 까닭 */
    fun flashIdOf(url: String?): Long? {
        // java.net.URI 와 같은 판정 — https · 우리 주소 · 경로만(물음표 · # 뒤는 뺀다) — crewIdOf 와 같다
        val text = url ?: return null
        if (!text.startsWith("https://")) return null
        val rest = text.removePrefix("https://")
        val host = rest.substringBefore('/').substringBefore('?').substringBefore('#').substringBefore(':').lowercase()
        if (host != HOST && host != "www.$HOST") return null
        val path = rest.drop(rest.substringBefore('/').length).substringBefore('?').substringBefore('#')
        val parts = path.trim('/').split('/')
        if (parts.size != 2 || parts[0] != "f") return null
        return idOf(parts[1])
    }

    /**
     * 링크에서 크루 id 를 꺼낸다. 우리 주소의 `/c/<uuid>` 가 아니면 null.
     *
     * 아무 주소나 받아 주면 남의 사이트 링크로 앱 화면을 조작할 수 있다.
     */
    fun crewIdOf(url: String?): String? {
        // java.net.URI 와 같은 판정 — https · 우리 주소 · 경로만(물음표 · # 뒤는 뺀다)
        val text = url ?: return null
        if (!text.startsWith("https://")) return null
        val rest = text.removePrefix("https://")
        val host = rest.substringBefore('/').substringBefore('?').substringBefore('#').substringBefore(':').lowercase()
        if (host != HOST && host != "www.$HOST") return null
        val path = rest.drop(rest.substringBefore('/').length).substringBefore('?').substringBefore('#')
        val parts = path.trim('/').split('/')
        if (parts.size != 2 || parts[0] != "c") return null
        return parts[1].takeIf { UUID.matches(it) }?.lowercase()
    }

    /** 푸시 알림이 싣고 온 앱 안 링크(`crew/<id>`)에서 크루 id 를 꺼낸다. */
    fun crewIdOfPush(link: String?): String? {
        val parts = link.orEmpty().trim('/').split('/')
        if (parts.size != 2 || parts[0] != "crew") return null
        return parts[1].takeIf { UUID.matches(it) }?.lowercase()
    }

    /** 가입 신청 알림이 싣고 온 앱 안 링크(`crew/<id>/requests`)에서 크루 id 를 꺼낸다 — 크루장의 신청 목록으로 간다 */
    fun crewRequestsIdOfPush(link: String?): String? {
        val parts = link.orEmpty().trim('/').split('/')
        if (parts.size != 3 || parts[0] != "crew" || parts[2] != "requests") return null
        return parts[1].takeIf { UUID.matches(it) }?.lowercase()
    }

    /** 크루 채팅 알림이 싣고 온 앱 안 링크(`crew-chat/<id>`)에서 크루 id 를 꺼낸다. */
    fun chatIdOfPush(link: String?): String? {
        val parts = link.orEmpty().trim('/').split('/')
        if (parts.size != 2 || parts[0] != "crew-chat") return null
        return parts[1].takeIf { UUID.matches(it) }?.lowercase()
    }

    /** 글 · 번개 번호 — 1 이상 숫자만(앞자리 0 · 부호 · 너무 큰 수는 받지 않는다) */
    private fun idOf(raw: String): Long? =
        raw.takeIf { it.isNotEmpty() && it.length <= 18 && it[0] != '0' && it.all { c -> c in '0'..'9' } }?.toLongOrNull()

    /**
     * 푸시 알림이 싣고 온 앱 안 링크에서 글(`post/<id>`) · 번개(`flash/<id>`) · 대기실(`room/<크루 id>/<방 번호>`)을 꺼낸다.
     * 다른 모양이면 null — 크루(`crew/<id>`) · 신청 목록 · 채팅 링크는 아래 함수들이 그대로 읽는다.
     */
    fun pushTargetOf(link: String?): PushTarget? {
        val parts = link.orEmpty().trim('/').split('/')
        return when {
            parts.size == 2 && parts[0] == "post" -> idOf(parts[1])?.let { PushTarget.Post(it) }
            parts.size == 2 && parts[0] == "flash" -> idOf(parts[1])?.let { PushTarget.Flash(it) }
            parts.size == 3 && parts[0] == "room" && UUID.matches(parts[1]) ->
                idOf(parts[2])?.let { PushTarget.Room(parts[1].lowercase(), it) }
            parts.size == 1 && parts[0] == "bag" -> PushTarget.Bag
            parts.size == 1 && parts[0] == "run" -> PushTarget.RunTab
            parts.size == 1 && parts[0] == "shoes" -> PushTarget.Shoes
            parts.size == 1 && parts[0] == "draw" -> PushTarget.Draw
            else -> null
        }
    }

    /**
     * 최근 앱 목록에서 다시 연 실행인가 — 안드로이드는 그 실행에 처음 앱을 연 인텐트(알림 · 링크)를 그대로 다시 싣는다.
     * 그것을 또 읽으면 예전 알림 화면으로 다시 끌려간다(점검 2026-11-17 #20, 안드로이드 11 이하).
     */
    fun launchedFromHistory(flags: Int): Boolean = (flags and FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0

    /** android.content.Intent 의 값(공용 코드 — 안드로이드가 바꾸지 않는 공개 상수) */
    const val FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY = 0x00100000
    const val ACTION_VIEW = "android.intent.action.VIEW"
    const val CATEGORY_BROWSABLE = "android.intent.category.BROWSABLE"
    /** 알림이 링크를 싣는 칸(안드로이드 PushService.EXTRA_LINK) · 우리 알림의 표 칸(LinkToken.EXTRA) */
    const val EXTRA_PUSH_LINK = "push_link"
    const val EXTRA_TOKEN = "stepup_tap"

    /**
     * 인텐트의 링크 칸(`push_link` · `link`)을 믿을까 — 우리 알림이 만든 인텐트만(2026-11-22 보안 점검).
     *
     * MainActivity 는 런처 · App Links 때문에 다른 앱에 열려 있어, 아무 앱이나 웹 페이지(`intent://…;S.link=room/…;end`)가 같은 칸을
     * 실어 보낼 수 있었다 — 한 번 눌러 남의 대기실 · 글 · 채팅이 열렸다. 보기(VIEW) · 브라우저(BROWSABLE) 인텐트는 표가 있어도
     * 링크 칸을 읽지 않는다(그런 인텐트의 주소 `https://stepupcrew.com/c/…` · `/f/…` 는 [crewIdOf] · [flashIdOf] 가 그대로 읽는다).
     * 그 밖에는 이 설치의 표([LinkToken] — 우리 알림만 싣는다)가 맞아야 한다.
     */
    fun trustsExtras(action: String?, categories: Set<String>?, token: String?, expected: String?): Boolean {
        if (action == ACTION_VIEW) return false
        if (categories?.contains(CATEGORY_BROWSABLE) == true) return false
        if (token.isNullOrEmpty() || expected.isNullOrEmpty()) return false
        return constantTimeEquals(token.encodeToByteArray(), expected.encodeToByteArray())
    }

    /**
     * 대기실 링크(`room/<크루>/<방>`)로 왔을 때 그 대기실을 바로 열까 — 이 폰이 이미 그 방에 들어가 있을 때만.
     * 아니면 그 크루의 열린 대기실 목록을 연다(보기만 — 방을 골라 눌러야 들어간다). 링크 하나로 남의 방에 들어가
     * 내 대기실에서 말없이 나오지 않게(2026-11-22 보안 점검 — 대기실은 열리자마자 그 방에 들어간다).
     */
    fun opensRoomDirectly(target: PushTarget.Room, currentCrewId: String?, currentPartyId: Long?): Boolean =
        currentPartyId != null && currentPartyId == target.partyId && currentCrewId.equals(target.crewId, ignoreCase = true)

    /**
     * 앱을 연 링크를 본다. 초대 링크(크루 · 번개)나 크루 알림이면 그 크루를, 크루 채팅 알림이면 그 방을, 글 · 번개 · 대기실 알림이면 그 자리를 연다.
     * [pushLink] · [dataLink] 는 알림의 링크 칸 — 믿을 수 있을 때만([trustsExtras]) 넘긴다(아니면 null, 우리 주소 [dataString] 만 본다).
     * 안드로이드 인텐트에서 읽는 것은 app AndroidGlue(InviteLinks.handleOnce).
     */
    fun handleLinks(dataString: String?, pushLink: String?, dataLink: String?) {
        val target = pushTargetOf(pushLink) ?: pushTargetOf(dataLink)
            // 번개러닝 공유 링크(https://stepupcrew.com/f/<번호>) — 번개 알림과 같은 자리로
            ?: flashIdOf(dataString)?.let { PushTarget.Flash(it) }
        if (target != null) {
            _pendingPush.value = target
            return
        }
        val chatId = chatIdOfPush(pushLink) ?: chatIdOfPush(dataLink)
        if (chatId != null) {
            _pendingChat.value = chatId
            return
        }
        val requestsId = crewRequestsIdOfPush(pushLink) ?: crewRequestsIdOfPush(dataLink)
        if (requestsId != null) {
            pendingCrewRequests = true
            _pendingCrew.value = requestsId
            return
        }
        val crewId = crewIdOf(dataString)
            // 앱이 켜져 있을 때 받은 알림은 PushService 가 이 이름으로 싣는다
            ?: crewIdOfPush(pushLink)
            // 앱이 꺼져 있을 때는 안드로이드가 알림을 띄우고, 누르면 data 칸이 그대로 온다(표는 PushService.handleIntent 가 더해 둔다)
            ?: crewIdOfPush(dataLink)
            ?: return
        pendingCrewRequests = false
        _pendingCrew.value = crewId
    }

    fun consume() {
        pendingCrewRequests = false
        _pendingCrew.value = null
    }

    fun consumeChat() {
        _pendingChat.value = null
    }

    fun consumePush() {
        _pendingPush.value = null
    }
}

/** 두 바이트 줄이 같은가 — 길이가 같으면 끝까지 본다(java.security.MessageDigest.isEqual 과 같다) */
fun constantTimeEquals(a: ByteArray, b: ByteArray): Boolean {
    if (a.size != b.size) return false
    var diff = 0
    for (i in a.indices) diff = diff or (a[i].toInt() xor b[i].toInt())
    return diff == 0
}
