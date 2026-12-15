import XCTest
@testable import StepUp

/// 지갑 주소 연결 — iOS 전용 경로(연결 페이지 주소 · 지갑 앱 링크 · 주소 줄임)
final class WalletAddressTests: XCTestCase {
    // MARK: - 지갑 주소 연결

    func testLinkRequestParseAndPage() {
        let message = "STEPUP iOS · 계정 주소 확인\n계정: 0f8fad5b-d9cb-469f-a165-70867728950e\n확인 번호: 0123456789abcdef0123456789abcdef\n"
        XCTAssertNil(WalletAddressRequest.parse(message.replacingOccurrences(of: "iOS · 계정 주소 확인", with: "지갑 연결")))
        XCTAssertNil(WalletAddressRequest.parse(message + "extra"))
        let request = WalletAddressRequest.parse(message)
        XCTAssertEqual(request?.user, "0f8fad5b-d9cb-469f-a165-70867728950e")
        XCTAssertEqual(request?.pageURL(),
                       "https://stepupcrew.com/link-address?l=0f8fad5b-d9cb-469f-a165-70867728950e.0123456789abcdef0123456789abcdef")
        XCTAssertNil(request?.pageURL("http://example.org/link-address"))
        XCTAssertEqual(request?.pageURL("https://a.example/w.html?x=1#y"),
                       "https://a.example/w.html?l=0f8fad5b-d9cb-469f-a165-70867728950e.0123456789abcdef0123456789abcdef")
        XCTAssertNil(WalletAddressRequest.parse("계정: nope"))
    }

    /// 연결은 보상이 없다 — 서버가 옛 칸(gift_on_link · link_gift_left)을 보내도 앱은 읽지 않고, 상급 수는 서버 합계(reward_left) 그대로
    func testLinkCarriesNoGift() {
        let status = DrawStatus(JSONObject(["wallet_linked": true, "gift_on_link": 10, "link_gift_left": 10, "reward_left": 3]))
        XCTAssertTrue(status.walletLinked)
        XCTAssertEqual(status.shownLeft(.premium), 3)
        XCTAssertEqual(status.premiumLeft, 3)
    }

    func testWalletAppLinks() {
        let page = "https://stepupcrew.com/link-address?l=a.b"
        XCTAssertEqual(WalletApp.metamask.openURL(page)?.absoluteString, "https://link.metamask.io/dapp/stepupcrew.com/link-address?l=a.b")
        XCTAssertEqual(WalletApp.okx.openURL(page)?.absoluteString,
                       "okx://wallet/dapp/url?dappUrl=https%3A%2F%2Fstepupcrew.com%2Flink-address%3Fl%3Da.b")
        XCTAssertEqual(WalletApp.allCases, [.metamask, .okx])
    }

    func testShortAddress() {
        XCTAssertEqual(shortWalletAddress("0x1234567890abcdef1234567890abcdef12345678"), "0x1234…5678")
        XCTAssertNil(shortWalletAddress("0x1234"))
        XCTAssertNil(shortWalletAddress("1x1234567890abcdef1234567890abcdef12345678"))
        XCTAssertNil(shortWalletAddress(nil))
    }
}
