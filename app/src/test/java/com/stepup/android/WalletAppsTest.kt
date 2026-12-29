package com.stepup.android

import com.stepup.android.domain.WalletApp
import com.stepup.android.domain.WalletLinkRequest
import com.stepup.android.domain.shortWalletAddress
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** WEB3 지갑 연결(2026-10-18) — 지갑 넷의 순서 · 여는 주소 · 서버 문장 읽기 */
class WalletAppsTest {
    private val user = "f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1"
    private val nonce = "ab".repeat(16)
    // 서버 economy.wallet_link_message 와 같은 꼴
    private val message = "StepUp 지갑 연결\n계정: $user\n확인 번호: $nonce\n\n이 서명은 거래가 아니며 수수료가 들지 않습니다."

    @Test fun `GIWA 가 맨 위 · 준비 중, 그다음 MetaMask · OKX(Rabby 는 뺐다)`() {
        assertEquals(listOf(WalletApp.GIWA, WalletApp.METAMASK, WalletApp.OKX), WalletApp.entries)
        assertFalse(WalletApp.GIWA.ready)
        assertTrue(WalletApp.entries.drop(1).all { it.ready })
        assertNull(WalletApp.GIWA.storeUrl())
    }

    @Test fun `스토어 판 지갑 고르기에는 준비 중인 GIWA 줄이 없다`() {
        assertEquals(WalletApp.entries, WalletApp.shown(web3 = true))
        assertEquals(listOf(WalletApp.METAMASK, WalletApp.OKX), WalletApp.shown(web3 = false))
    }

    @Test fun `서버 문장에서 계정 · 확인 번호를 읽고 연결 페이지 주소를 만든다`() {
        val request = requireNotNull(WalletLinkRequest.parse(message))
        assertEquals(WalletLinkRequest(user, nonce), request)
        assertEquals("https://stepupcrew.com/wallet.html?l=$user.$nonce", request.pageUrl("https://stepupcrew.com/wallet.html"))
        assertNull(request.pageUrl("https://stepupcrew.com/wallet.html#old"))
        assertNull(request.pageUrl("https://example.invalid/wallet.html"))
        assertNull(request.pageUrl("http://stepupcrew.com/wallet.html"))
        assertNull(WalletLinkRequest.parse("StepUp 지갑 연결\n계정: x\n확인 번호: $nonce"))
        assertNull(WalletLinkRequest.parse("StepUp 지갑 연결\n계정: $user\n확인 번호: 123"))
    }

    @Test fun `지갑 앱 브라우저로 여는 주소 — MetaMask 는 공식 dapp 링크, OKX 는 인코딩`() {
        val page = "https://stepupcrew.com/wallet.html?l=$user.$nonce"
        assertEquals("https://link.metamask.io/dapp/stepupcrew.com/wallet.html?l=$user.$nonce", WalletApp.METAMASK.openUrl(page))
        assertEquals(
            "okx://wallet/dapp/url?dappUrl=https%3A%2F%2Fstepupcrew.com%2Fwallet.html%3Fl%3D$user.$nonce",
            WalletApp.OKX.openUrl(page),
        )
        assertNull(WalletApp.GIWA.openUrl(page))
        assertEquals("https://play.google.com/store/apps/details?id=io.metamask", WalletApp.METAMASK.storeUrl())
    }

    @Test fun `바로 여는 링크가 있는 지갑은 모두 받을 앱의 패키지가 있다 — 일회용 번호를 그 앱에만 보낸다`() {
        val page = "https://stepupcrew.com/wallet.html?l=$user.$nonce"
        WalletApp.entries.filter { it.openUrl(page) != null }.forEach { app ->
            assertTrue("${app.key} 는 패키지 없이 일회용 번호가 든 링크를 연다", !app.packageName.isNullOrBlank())
        }
        assertEquals("io.metamask", WalletApp.METAMASK.packageName)
        assertEquals("com.okinc.okex.gp", WalletApp.OKX.packageName)
    }

    @Test fun `연결된 지갑 주소는 서버가 준 지갑 주소 꼴만 줄여 보인다`() {
        assertEquals("0xAbCd…7890", shortWalletAddress("0xAbCdEf0123456789aBcDeF0123456789aBcD7890"))
        assertEquals("0x1234…cdef", shortWalletAddress(" 0x1234567890abcdef1234567890abcdef1234cdef "))
        assertNull(shortWalletAddress(null))
        assertNull(shortWalletAddress(""))
        assertNull(shortWalletAddress("0x1234"))
        assertNull(shortWalletAddress("1234567890abcdef1234567890abcdef1234cdef"))
        assertNull(shortWalletAddress("0x1234567890abcdef1234567890abcdef1234cdeg"))
        assertNull(shortWalletAddress("0x1234567890abcdef1234567890abcdef1234cdef0"))
    }
}
