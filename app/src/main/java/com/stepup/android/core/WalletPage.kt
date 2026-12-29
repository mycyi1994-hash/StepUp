package com.stepup.android.core

/** 주소 연결과 별도 웹 지갑 모두 지정된 페이지에만 요청을 보낸다. */
object WalletPage {
    private val approved = setOf("https://stepupcrew.com/wallet.html", "https://stepupcrew.com/wallet")
    private val ticketShape = Regex("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")

    fun approvedBase(base: String): String? = base.takeIf { it in approved }

    /** 계정 대조용 일회성 번호만 전달한다. 브라우저에서 독립적으로 로그인해야 한다. */
    fun url(base: String, ticket: String): String? {
        val page = approvedBase(base) ?: return null
        if (!ticketShape.matches(ticket)) return null
        return "$page#launch=$ticket"
    }
}
