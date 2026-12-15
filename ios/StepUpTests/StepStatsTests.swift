import XCTest
@testable import StepUp

/// 걸음 통계 · 하루 걸음 쌓기(안드로이드 `AnalyticsScreen` · `StepRepository.mergeHistory`)
final class StepStatsTests: XCTestCase {
    func testWeekFillsMissingDaysWithZero() {
        let today: Int64 = 20_000
        let rows = [DailyStepRow(epochDay: today, steps: 8_000, goal: 6_000),
                    DailyStepRow(epochDay: today - 2, steps: 3_000, goal: 0),
                    DailyStepRow(epochDay: today - 9, steps: 99_999, goal: 0)]
        let week = StepStats.week(rows, goal: 6_000, today: today)
        XCTAssertEqual(week.days.first, today - 6)
        XCTAssertEqual(week.days.last, today)
        XCTAssertEqual(week.steps, [0, 0, 0, 0, 3_000, 0, 8_000])
        XCTAssertEqual(week.total, 11_000)
        XCTAssertEqual(week.dailyAvg, 11_000 / 7)
        XCTAssertEqual(week.best, 8_000)
        XCTAssertEqual(week.max, 8_000)
        XCTAssertEqual(week.metDays, 1)
        XCTAssertEqual(week.activeDays, 2)
        XCTAssertEqual(week.goalRate, 14)
        // 기록이 없어도 막대 최대는 목표(0 으로 나누지 않는다)
        XCTAssertEqual(StepStats.week([], goal: 6_000, today: today).max, 6_000)
        XCTAssertEqual(StepStats.barFraction(0, max: 6_000, floor: 0.04), 0.04)
        XCTAssertEqual(StepStats.barFraction(9_000, max: 6_000, floor: 0.04), 1)
    }

    func testWeekBucketsStartOnMonday() {
        // 오늘이 수요일(월요일부터 2)
        let today: Int64 = 20_002
        let rows = [DailyStepRow(epochDay: 20_000, steps: 1_000, goal: 0), DailyStepRow(epochDay: 20_002, steps: 500, goal: 0),
                    DailyStepRow(epochDay: 19_999, steps: 700, goal: 0)]
        let buckets = StepStats.weekBuckets(rows, today: today, weekdayFromMonday: 2)
        XCTAssertEqual(buckets.count, 13)
        XCTAssertEqual(buckets.last?.start, 20_000)
        XCTAssertEqual(buckets.last?.end, 20_006)
        XCTAssertEqual(buckets.last?.steps, 1_500)
        XCTAssertEqual(buckets.last?.activeDays, 2)
        XCTAssertEqual(buckets[11].steps, 700)
        XCTAssertEqual(StepStats.rate(1_500, goal: 6_000 * 7), 3)
        XCTAssertEqual(StepStats.km(1_000), 0.762, accuracy: 1e-9)
        XCTAssertEqual(StepStats.kcal(1_000), 40, accuracy: 1e-9)
    }

    func testStoreMergesLargerValuesPerOwner() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("steps-\(UUID().uuidString)")
        let store = DailyStepStore(directory: dir)
        XCTAssertFalse(store.backfilled(owner: "a"))
        store.merge(owner: "a", [DailyStepRow(epochDay: 10, steps: 500, goal: 6_000)], backfill: true, today: 10)
        store.merge(owner: "a", [DailyStepRow(epochDay: 10, steps: 300, goal: 7_000), DailyStepRow(epochDay: 9, steps: 100, goal: 0)], today: 10)
        XCTAssertTrue(store.backfilled(owner: "a"))
        XCTAssertEqual(store.days(owner: "a"), [DailyStepRow(epochDay: 9, steps: 100, goal: 0), DailyStepRow(epochDay: 10, steps: 500, goal: 6_000)])
        // 다른 계정은 따로
        XCTAssertEqual(store.days(owner: "b"), [])
        XCTAssertEqual(store.days(owner: "a", last: 1, today: 10).count, 1)
    }

    func testHistoryMapRoutes() {
        func run(_ at: Int64, _ track: String) -> SavedRun {
            SavedRun(owner: "u", startedAt: at, endedAt: at + 1, steps: 1, durationSec: 1, elapsedSec: 1, countedSteps: 1,
                     distanceMeters: 0, track: track, mockLocation: false, sneakerId: 0, localVerdict: .clean, overspeedStopped: false)
        }
        let near = "37.5,127.0,1;37.501,127.0,2"
        let far = "35.1,129.0,1;35.101,129.0,2"
        let runs = [run(100, near), run(200, far), run(50, near), run(300, "")]
        let routes = HistoryMapRules.routes(runs, since: 60)
        XCTAssertEqual(routes.count, 2)
        // 가장 최근(먼 도시) 둘레만 맞춘다
        XCTAssertEqual(HistoryMapRules.focus(routes).count, 2)
        XCTAssertEqual(HistoryMapRules.routes(runs, since: 0).count, 3)
    }
}
