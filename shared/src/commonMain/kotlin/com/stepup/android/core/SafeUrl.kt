package com.stepup.android.core

/**
 * 바깥으로 나가는 주소를 한 번 거른다.
 *
 * 서버가 걸러서 보내지만(0009_running_feed.sql 의 is_web_url), 앱에서도 다시
 * 본다. 주소는 서버 표에서만 오는 것이 아니다 — 운영자가 손으로 넣기도 하고,
 * 나중에 다른 경로가 생기기도 한다. 한 군데만 막아 두면 그 한 군데를 우회하는
 * 길이 생겼을 때 조용히 뚫린다.
 *
 * 막는 것:
 *   - javascript: · data: · file: — 열리는 순간 위험한 스킴
 *   - intent: · market: 같은 앱 실행 스킴 — 우리가 의도한 이동이 아니다
 *   - host 가 없는 주소
 *
 * 순수 함수라 기기 없이도 검사할 수 있다. Uri 파싱만 안드로이드 것을 쓰므로
 * [looksSafe] 는 문자열만 보고 판단한다.
 */
object SafeUrl {

    private val ALLOWED_SCHEMES = setOf("http", "https")

    /**
     * 열어도 되는 주소인가.
     *
     * Uri 클래스를 쓰지 않고 문자열로 본다 — 기기 없이 검사할 수 있어야
     * 이 규칙이 실제로 지켜지는지 확인할 수 있다.
     */
    fun looksSafe(url: String?): Boolean {
        val raw = url?.trim().orEmpty()
        if (raw.isEmpty()) return false
        // 스킴 앞뒤에 공백·제어문자를 끼워 검사를 피하는 수법을 막는다.
        if (raw.any { it.isWhitespace() || it.isISOControlKx() }) return false

        val scheme = raw.substringBefore("://", missingDelimiterValue = "").lowercase()
        if (scheme !in ALLOWED_SCHEMES) return false

        // 역슬래시는 브라우저마다 '/' 로 읽기도 해 화면에 보인 도메인과 실제로 열리는 곳이 달라진다(2026-11-24 보안 점검)
        if ('\\' in raw) return false
        val rest = raw.substringAfter("://")
        val authority = rest.substringBefore('/').substringBefore('?').substringBefore('#')
        // user:pass@ 가 붙은 주소는 받지 않는다 — "stepupcrew.com@evil.com" 처럼 보이는 곳과 가는 곳을 속일 수 있다
        if ('@' in authority) return false
        val host = authority.substringBefore(':')
        if (host.isEmpty() || '.' !in host) return false
        return true
    }

    /** https 를 앞세운다. 같은 주소가 둘 다 있으면 https 를 쓴다. */
    fun preferHttps(url: String): String =
        if (url.startsWith("http://")) "https://" + url.removePrefix("http://") else url

    /** 화면에 보여 줄 도메인 — "news.sbs.co.kr" */
    fun hostOf(url: String?): String {
        if (!looksSafe(url)) return ""
        // 안드로이드 Uri.host 와 같은 자리 — 스킴 뒤 · 경로 · 묻기 · 조각 앞, 사용자 정보 · 포트 뺌
        val host = url!!.trim().substringAfter("://").substringBefore('/').substringBefore('?').substringBefore('#')
            .substringAfterLast('@').substringBefore(':').lowercase()
        return host.removePrefix("www.")
    }
}

private fun Char.isISOControlKx(): Boolean = code in 0x00..0x1F || code in 0x7F..0x9F
