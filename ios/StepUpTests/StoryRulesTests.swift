import XCTest
@testable import StepUp

/// 동네 이야기 규칙 — 안드로이드 `StoryTextTest` · `StoryComposeRulesTest` 와 같은 값
final class StoryRulesTests: XCTestCase {
    private let today = StoryDay(iso: "2026-09-28")!

    private func run(_ id: Int64, _ day: String, route: Bool = true) -> StoryRun {
        StoryRun(id: id, startedAt: 0, endedAt: 0, distanceMeters: 2100, durationSec: 1008, day: StoryDay(iso: day)!,
                 route: route ? [GeoPoint(lat: 37.5, lng: 127), GeoPoint(lat: 37.51, lng: 127)] : [])
    }

    private func ready(_ runs: [StoryRun], total: Int = 3, voided: Int = 0, last: Int64? = nil, local: StoryLocalRuns = .init()) -> StoryRecords {
        .ready(StoryRunOptions(today: today, total: total, voided: voided, lastEndedAt: last, runs: runs), local)
    }

    func testDayParsesAndCounts() {
        XCTAssertEqual(StoryRunRules.daysAgo(StoryDay(iso: "2026-09-25")!, today), 3)
        XCTAssertTrue(StoryRunRules.attachable(StoryDay(iso: "2026-09-25")!, today))
        XCTAssertFalse(StoryRunRules.attachable(StoryDay(iso: "2026-09-24")!, today))
        XCTAssertFalse(StoryRunRules.attachable(StoryDay(iso: "2026-09-29")!, today))
        XCTAssertEqual(StoryRunRules.lastAttachDay(StoryDay(iso: "2026-09-25")!), today)
        // 한국 자정 직전 · 직후
        let midnight = StoryDay(iso: "2026-09-28")!.startMillis
        XCTAssertEqual(StoryDay(millis: midnight), today)
        XCTAssertEqual(StoryDay(millis: midnight - 1), today.plus(-1))
    }

    func testTextSplitJoin() {
        let (title, body) = StoryText.split("첫 줄\n둘째 줄")
        XCTAssertEqual(title, "첫 줄")
        XCTAssertEqual(body, "\n둘째 줄")
        XCTAssertEqual(StoryText.join(title, body), "첫 줄\n둘째 줄")
        XCTAssertEqual(StoryText.join("예전 제목", "예전 본문"), "예전 제목\n예전 본문")
        let long = String(repeating: "가", count: 130)
        let cut = StoryText.split(long)
        XCTAssertEqual(StoryText.length(cut.title), 120)
        XCTAssertEqual(StoryText.join(cut.title, cut.body), long)
        XCTAssertFalse(StoryText.canPost("   \n "))
        XCTAssertEqual(StoryText.length("👍🏻"), 2)
        XCTAssertEqual(StoryText.bodyForDisplay("\n본문  \n"), "본문")
    }

    func testCardStates() {
        let r1 = run(1, "2026-09-28")
        XCTAssertEqual(StoryComposeRules.card(attachment: nil, problem: nil, records: .loading, activeRun: false, deviceToday: today), .loading)
        XCTAssertEqual(StoryComposeRules.card(attachment: nil, problem: nil, records: .failed, activeRun: false, deviceToday: today), .fetchError)
        XCTAssertEqual(StoryComposeRules.card(attachment: nil, problem: nil, records: ready([r1]), activeRun: false, deviceToday: today), .available([r1]))
        XCTAssertEqual(StoryComposeRules.card(attachment: nil, problem: nil, records: ready([], total: 0), activeRun: false, deviceToday: today), .never)
        XCTAssertEqual(StoryComposeRules.card(attachment: nil, problem: nil, records: ready([], total: 0), activeRun: true, deviceToday: today), .activeRun)
        XCTAssertEqual(StoryComposeRules.card(attachment: nil, problem: nil, records: ready([], local: .init(count: 1, pendingRecent: true)),
                                              activeRun: false, deviceToday: today), .pending)
        // 붙였는데 목록에 없다 — 붙일 수 없는 기록
        XCTAssertEqual(StoryComposeRules.card(attachment: StoryAttachment(run: r1), problem: nil, records: ready([]), activeRun: false,
                                              deviceToday: today), .invalid(r1))
        let old = run(2, "2026-09-20")
        if case .expired = StoryComposeRules.card(attachment: StoryAttachment(run: old), problem: nil, records: ready([]), activeRun: false,
                                                  deviceToday: today) {} else { XCTFail("기간 지남") }
        // 고치는 글의 첨부는 기간과 상관없이 그대로
        if case .attached = StoryComposeRules.card(attachment: StoryAttachment(run: old, kept: true), problem: nil, records: ready([]),
                                                   activeRun: false, deviceToday: today) {} else { XCTFail("그대로") }
    }

    func testPostingAndSources() {
        let attached = StoryRecordCard.attached(StoryAttachment(run: run(1, "2026-09-28")), daysAgo: 0)
        XCTAssertFalse(StoryComposeRules.canPost(attached, hasPlace: false, text: "글", fallback: ""))
        XCTAssertTrue(StoryComposeRules.canPost(attached, hasPlace: true, text: "", fallback: "기록 문장"))
        XCTAssertFalse(StoryComposeRules.canPost(.never, hasPlace: true, text: " ", fallback: ""))
        XCTAssertEqual(StoryComposeRules.placeSources(attached, hasRecent: true), [.course, .nearby, .recent])
        XCTAssertEqual(StoryComposeRules.placeSources(.never, hasRecent: false), [.nearby, .search])
        XCTAssertEqual(StoryComposeRules.phraseSet(.never), .beginner)
        XCTAssertNil(StoryComposeRules.phraseSet(.loading))
    }

    func testStarterInsertion() {
        XCTAssertEqual(StoryComposeRules.insertStarter(body: "", autoText: "", starter: "완주!"), StoryStarterResult(text: "완주!", autoText: "완주!"))
        XCTAssertEqual(StoryComposeRules.insertStarter(body: "내 글  ", autoText: "", starter: "완주!"),
                       StoryStarterResult(text: "내 글\n완주!", autoText: ""))
        XCTAssertNil(StoryComposeRules.insertStarter(body: "완주!", autoText: "", starter: "완주!"))
        XCTAssertEqual(StoryComposeRules.shortPlace("여의도 한강공원"), "여의도")
        XCTAssertEqual(StoryComposeRules.km(2100), "2.10")
        XCTAssertEqual(StoryComposeRules.pace(480), "8′00″/km")
        XCTAssertEqual(formatStoryDistance(304), "300m")
        XCTAssertEqual(formatStoryDistance(1830), "1.8km")
    }

    func testReportReasonsMapToServer() {
        XCTAssertEqual(StoryReportReason.privacy.serverReason, "OTHER")
        XCTAssertEqual(StoryReportReason.privacy.note, "PRIVACY")
        XCTAssertEqual(StoryReportReason.spam.serverReason, "SPAM")
    }

    func testRouteDecodeSkipsBadChunks() {
        XCTAssertEqual(StoryRunRules.decodeRoute("37.5,127;bad;91,0;37.6,127.1").count, 2)
        XCTAssertTrue(StoryRunRules.decodeRoute(nil).isEmpty)
    }
}
