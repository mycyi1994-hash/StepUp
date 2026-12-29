package com.stepup.android

import com.stepup.android.core.WalletPage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WalletPageTest {
    private val ticket = "11111111-1111-4111-8111-111111111111"
    private val base = "https://stepupcrew.com/wallet.html"

    @Test fun sendsOnlyLaunchReference() {
        assertEquals("$base#launch=$ticket", WalletPage.url(base, ticket))
        assertNull(WalletPage.url(base, "header.claims.signature"))
        assertNull(WalletPage.url(base, ""))
        assertNull(WalletPage.url(base, "$ticket&other"))
    }

    @Test fun onlyTheConfiguredPage() {
        for (page in listOf("", "http://stepupcrew.com/wallet.html", "https://example.invalid/wallet.html",
            "https://stepupcrew.com/other", "$base?x", "$base#old", "https://stepupcrew.com:8888/wallet")) {
            assertNull(WalletPage.url(page, ticket))
        }
    }
}
