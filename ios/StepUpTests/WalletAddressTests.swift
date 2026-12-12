import XCTest
@testable import StepUp

/// 지갑 주소 연결 — 안드로이드 `WalletApps.kt` 와 같은 값(연결 페이지 주소 · 지갑 앱 링크 · 주소 줄임)
final class WalletAddressTests: XCTestCase {
    // MARK: - 지갑 주소 연결

    func testLinkRequestParseAndPage() {
        let message = "STEPUP 지갑 연결\n계정: 0f8fad5b-d9cb-469f-a165-70867728950e\n확인 번호: 0123456789abcdef0123456789abcdef\n"
        let request = WalletAddressRequest.parse(message)
        XCTAssertEqual(request?.user, "0f8fad5b-d9cb-469f-a165-70867728950e")
        XCTAssertEqual(request?.pageURL(),
                       "https://stepupcrew.com/wallet.html?l=0f8fad5b-d9cb-469f-a165-70867728950e.0123456789abcdef0123456789abcdef")
        XCTAssertNil(request?.pageURL("http://example.org/wallet.html"))
        XCTAssertEqual(request?.pageURL("https://a.example/w.html?x=1#y"),
                       "https://a.example/w.html?l=0f8fad5b-d9cb-469f-a165-70867728950e.0123456789abcdef0123456789abcdef")
        XCTAssertNil(WalletAddressRequest.parse("계정: nope"))
    }

    func testWalletAppLinks() {
        let page = "https://stepupcrew.com/wallet.html?l=a.b"
        XCTAssertEqual(WalletApp.metamask.openURL(page)?.absoluteString, "https://link.metamask.io/dapp/stepupcrew.com/wallet.html?l=a.b")
        XCTAssertEqual(WalletApp.okx.openURL(page)?.absoluteString,
                       "okx://wallet/dapp/url?dappUrl=https%3A%2F%2Fstepupcrew.com%2Fwallet.html%3Fl%3Da.b")
        XCTAssertEqual(WalletApp.allCases, [.metamask, .okx])
    }

    func testShortAddress() {
        XCTAssertEqual(shortWalletAddress("0x1234567890abcdef1234567890abcdef12345678"), "0x1234…5678")
        XCTAssertNil(shortWalletAddress("0x1234"))
        XCTAssertNil(shortWalletAddress("1x1234567890abcdef1234567890abcdef12345678"))
        XCTAssertNil(shortWalletAddress(nil))
    }
}
