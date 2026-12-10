import XCTest
@testable import StepUp

/// 지갑 · 지갑 주소 연결 · 날씨 효과 — 안드로이드 `RewardDao.observeTotals` · `amountText` · `WalletApps.kt` · `WeatherSource` 와 같은 값
final class WalletTests: XCTestCase {
    private func entry(_ id: Int64, _ t: Int64, _ type: String, _ amount: Double) -> WalletEntry {
        WalletEntry(id: id, timestamp: t, type: type, amount: amount, description: "")
    }

    func testTotalsCountOnlyEarnAndSpendKinds() {
        let rows = [
            entry(1, 1, "EARN_WALK", 10), entry(2, 2, "BONUS_GOAL", 2), entry(3, 3, "TRADE_SELL", 5),
            entry(4, 4, "SPEND_REPAIR", -3), entry(5, 5, "CHAIN_WITHDRAW", -4), entry(6, 6, "ESCROW_LOCK", -1),
        ]
        let totals = WalletLedger.totals(rows)
        XCTAssertEqual(totals.balance, 9, accuracy: 1e-9)
        XCTAssertEqual(totals.earned, 12, accuracy: 1e-9)
        XCTAssertEqual(totals.spent, 3, accuracy: 1e-9)
    }

    func testFilterAndOrder() {
        let rows = [entry(1, 100, "EARN_WALK", 1), entry(2, 100, "SPEND_DRAW", -1), entry(3, 50, "EARN_WALK", 2)]
        XCTAssertEqual(WalletLedger.filtered(rows, .all).map(\.id), [2, 1, 3])
        XCTAssertEqual(WalletLedger.filtered(rows, .earned).map(\.id), [1, 3])
        XCTAssertEqual(WalletLedger.filtered(rows, .spent).map(\.id), [2])
    }

    func testAmountText() {
        XCTAssertEqual(WalletLedger.amountText(14.2, signed: true), "+14.20")
        XCTAssertEqual(WalletLedger.amountText(-3.1, signed: true), "−3.10")
        XCTAssertEqual(WalletLedger.amountText(0, signed: true), "0.00")
        XCTAssertEqual(WalletLedger.amountText(48.2, signed: false), "48.20")
        // 아래로 자른다(올려 보이지 않는다) · 원장 소수 4자리 반올림 뒤
        XCTAssertEqual(WalletLedger.amountText(1.239, signed: false), "1.23")
        XCTAssertEqual(WalletLedger.amountText(1.99995, signed: false), "2.00")
        XCTAssertEqual(WalletLedger.amountText(1234.5, signed: false), "1,234.50")
        XCTAssertEqual(WalletLedger.amountText(-0.001, signed: true), "0.00")
    }

    func testMirrorAddsCarriedOverOnlyWhenIncomplete() {
        let rows = [LedgerEntry(id: 7, kind: "EARN_WALK", amount: 5, description: nil, occurredAt: "2026-12-01T00:00:00+00:00")]
        XCTAssertEqual(WalletLedger.mirror(rows, balance: 20, complete: true).count, 1)
        let partial = WalletLedger.mirror(rows, balance: 20, complete: false)
        XCTAssertEqual(partial.count, 2)
        XCTAssertEqual(partial.first?.type, WalletLedger.carriedOver)
        XCTAssertEqual(partial.first?.amount ?? 0, 15, accuracy: 1e-9)
        XCTAssertEqual(WalletLedger.totals(partial).balance, 20, accuracy: 1e-9)
    }

    func testLedgerLabels() {
        XCTAssertEqual(WalletLedger.labelKey("EARN_WALK"), "ledger_earn_walk")
        XCTAssertEqual(WalletLedger.labelKey("CHAIN_REFUND"), "ledger_chain")
        XCTAssertEqual(WalletLedger.labelKey("CARRIED_OVER"), "ledger_carried_over")
        XCTAssertEqual(WalletLedger.labelKey("SOMETHING_NEW"), "ledger_other")
    }

    func testDateTextUsesYearOnlyForOtherYears() {
        let seoul = TimeZone(identifier: "Asia/Seoul") ?? .current
        let now = Date(timeIntervalSince1970: 1_796_000_000)
        // 2026-11-29 09:53 KST
        XCTAssertEqual(WalletLedger.dateText(1_795_913_600_000, zone: seoul, now: now), "11.29 09:53")
        XCTAssertEqual(WalletLedger.dateText(1_795_913_600_000, full: true, zone: seoul, now: now), "2026.11.29 09:53")
    }

    // MARK: - 지갑 주소 연결

    func testLinkRequestParseAndPage() {
        let message = "STEPUP 지갑 연결\n계정: 0f8fad5b-d9cb-469f-a165-70867728950e\n확인 번호: 0123456789abcdef0123456789abcdef\n"
        let request = WalletLinkRequest.parse(message)
        XCTAssertEqual(request?.user, "0f8fad5b-d9cb-469f-a165-70867728950e")
        XCTAssertEqual(request?.pageURL(),
                       "https://stepupcrew.com/wallet.html?l=0f8fad5b-d9cb-469f-a165-70867728950e.0123456789abcdef0123456789abcdef")
        XCTAssertNil(request?.pageURL("http://example.org/wallet.html"))
        XCTAssertEqual(request?.pageURL("https://a.example/w.html?x=1#y"),
                       "https://a.example/w.html?l=0f8fad5b-d9cb-469f-a165-70867728950e.0123456789abcdef0123456789abcdef")
        XCTAssertNil(WalletLinkRequest.parse("계정: nope"))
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

    // MARK: - 날씨

    func testWeatherFromWmo() {
        XCTAssertEqual(WeatherSource.fromWmo(nil), .clear)
        XCTAssertEqual(WeatherSource.fromWmo(0), .clear)
        XCTAssertEqual(WeatherSource.fromWmo(61), .rain)
        XCTAssertEqual(WeatherSource.fromWmo(95), .rain)
        XCTAssertEqual(WeatherSource.fromWmo(73), .snow)
        XCTAssertEqual(WeatherSource.fromWmo(86), .snow)
        XCTAssertEqual(WeatherSource.coarse(37.56), 37.6, accuracy: 1e-9)
        XCTAssertEqual(WeatherSource.parseCode(Data(#"{"current":{"time":1,"weather_code":71,"is_day":1}}"#.utf8)), 71)
        XCTAssertNil(WeatherSource.parseCode(Data("{}".utf8)))
    }
}
