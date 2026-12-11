import XCTest
@testable import StepUp

/// SUP 내역 · 날씨 효과 — 안드로이드 `RewardDao.observeTotals` · `amountText` · `WeatherSource` 와 같은 값
final class SupLedgerTests: XCTestCase {
    private func entry(_ id: Int64, _ t: Int64, _ type: String, _ amount: Double) -> SupEntry {
        SupEntry(id: id, timestamp: t, type: type, amount: amount, description: "")
    }

    func testTotalsCountOnlyEarnAndSpendKinds() {
        let rows = [
            entry(1, 1, "EARN_WALK", 10), entry(2, 2, "BONUS_GOAL", 2), entry(3, 3, "TRADE_SELL", 5),
            entry(4, 4, "SPEND_REPAIR", -3), entry(5, 5, "SOMETHING_ELSE", -4), entry(6, 6, "ESCROW_LOCK", -1),
        ]
        let totals = SupLedger.totals(rows)
        XCTAssertEqual(totals.balance, 9, accuracy: 1e-9)
        XCTAssertEqual(totals.earned, 12, accuracy: 1e-9)
        XCTAssertEqual(totals.spent, 3, accuracy: 1e-9)
    }

    func testFilterAndOrder() {
        let rows = [entry(1, 100, "EARN_WALK", 1), entry(2, 100, "SPEND_DRAW", -1), entry(3, 50, "EARN_WALK", 2)]
        XCTAssertEqual(SupLedger.filtered(rows, .all).map(\.id), [2, 1, 3])
        XCTAssertEqual(SupLedger.filtered(rows, .earned).map(\.id), [1, 3])
        XCTAssertEqual(SupLedger.filtered(rows, .spent).map(\.id), [2])
    }

    func testAmountText() {
        XCTAssertEqual(SupLedger.amountText(14.2, signed: true), "+14.20")
        XCTAssertEqual(SupLedger.amountText(-3.1, signed: true), "−3.10")
        XCTAssertEqual(SupLedger.amountText(0, signed: true), "0.00")
        XCTAssertEqual(SupLedger.amountText(48.2, signed: false), "48.20")
        // 아래로 자른다(올려 보이지 않는다) · 원장 소수 4자리 반올림 뒤
        XCTAssertEqual(SupLedger.amountText(1.239, signed: false), "1.23")
        XCTAssertEqual(SupLedger.amountText(1.99995, signed: false), "2.00")
        XCTAssertEqual(SupLedger.amountText(1234.5, signed: false), "1,234.50")
        XCTAssertEqual(SupLedger.amountText(-0.001, signed: true), "0.00")
    }

    func testMirrorAddsCarriedOverOnlyWhenIncomplete() {
        let rows = [LedgerEntry(id: 7, kind: "EARN_WALK", amount: 5, description: nil, occurredAt: "2026-12-01T00:00:00+00:00")]
        XCTAssertEqual(SupLedger.mirror(rows, balance: 20, complete: true).count, 1)
        let partial = SupLedger.mirror(rows, balance: 20, complete: false)
        XCTAssertEqual(partial.count, 2)
        XCTAssertEqual(partial.first?.type, SupLedger.carriedOver)
        XCTAssertEqual(partial.first?.amount ?? 0, 15, accuracy: 1e-9)
        XCTAssertEqual(SupLedger.totals(partial).balance, 20, accuracy: 1e-9)
    }

    func testLedgerLabels() {
        XCTAssertEqual(SupLedger.labelKey("EARN_WALK"), "ledger_earn_walk")
        // 이 앱에 없는 기능의 줄(예전 원장)은 "기타 내역"
        XCTAssertEqual(SupLedger.labelKey("TRADE_SELL"), "ledger_other")
        XCTAssertEqual(SupLedger.labelKey("ESCROW_LOCK"), "ledger_other")
        XCTAssertEqual(SupLedger.labelKey("CARRIED_OVER"), "ledger_carried_over")
        XCTAssertEqual(SupLedger.labelKey("SOMETHING_NEW"), "ledger_other")
    }

    func testDateTextUsesYearOnlyForOtherYears() {
        let seoul = TimeZone(identifier: "Asia/Seoul") ?? .current
        let now = Date(timeIntervalSince1970: 1_796_000_000)
        // 2026-11-29 09:53 KST
        XCTAssertEqual(SupLedger.dateText(1_795_913_600_000, zone: seoul, now: now), "11.29 09:53")
        XCTAssertEqual(SupLedger.dateText(1_795_913_600_000, full: true, zone: seoul, now: now), "2026.11.29 09:53")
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
