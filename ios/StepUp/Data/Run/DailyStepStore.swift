import Foundation

/// 하루 걸음 한 줄(안드로이드 `DailyStepsEntity` — 날 · 걸음 · 그날 목표)
struct DailyStepRow: Codable, Equatable, Sendable {
    var epochDay: Int64
    var steps: Int
    /// 그날의 목표(0 이면 모른다 — 지금 목표로 본다)
    var goal: Int
}

/// 하루 걸음을 이 폰에 쌓는다(안드로이드 Room `daily_steps` + `StepRepository.mergeHistory`) — 계정마다 파일 하나.
/// HealthKit 을 쓰지 않는다(사용자 결정 (a)): 처음 켤 때 CMPedometer 로 지난 7일을, 그 뒤 하루 걸음 올리기가 돌 때마다 어제 · 오늘을 큰 값으로.
final class DailyStepStore: @unchecked Sendable {
    let directory: URL
    /// 쌓아 두는 날 수(3개월 화면 + 여유)
    static let keepDays: Int64 = 400

    init(directory: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        self.directory = directory ?? base.appendingPathComponent("steps", isDirectory: true)
    }

    private struct File: Codable {
        var backfilled = false
        var days: [DailyStepRow] = []
    }

    /// 이 계정의 모든 날(오래된 날 먼저)
    func days(owner: String) -> [DailyStepRow] {
        read(owner).days.sorted { $0.epochDay < $1.epochDay }
    }

    /// 마지막 [count] 날(오늘 포함) 안의 줄만
    func days(owner: String, last count: Int64, today: Int64) -> [DailyStepRow] {
        days(owner: owner).filter { $0.epochDay > today - count && $0.epochDay <= today }
    }

    func backfilled(owner: String) -> Bool { read(owner).backfilled }

    /// 읽은 날을 큰 값으로 합친다(줄지 않는다 — 안드로이드 `mergeHistory`). 목표는 그날 처음 적은 값을 지킨다(0 이면 새 값)
    func merge(owner: String, _ readings: [DailyStepRow], backfill: Bool = false, today: Int64) {
        var file = read(owner)
        var byDay: [Int64: DailyStepRow] = [:]
        for row in file.days { byDay[row.epochDay] = row }
        for row in readings where row.steps >= 0 {
            if var old = byDay[row.epochDay] {
                old.steps = max(old.steps, row.steps)
                if old.goal <= 0 { old.goal = row.goal }
                byDay[row.epochDay] = old
            } else {
                byDay[row.epochDay] = row
            }
        }
        file.days = byDay.values.filter { $0.epochDay > today - Self.keepDays }.sorted { $0.epochDay < $1.epochDay }
        if backfill { file.backfilled = true }
        write(owner, file)
    }

    private func url(_ owner: String) -> URL {
        let safe = owner.filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return directory.appendingPathComponent("daily-\(safe.isEmpty ? "none" : safe).json")
    }

    private func read(_ owner: String) -> File {
        guard let data = try? Data(contentsOf: url(owner)), let file = try? JSONDecoder().decode(File.self, from: data) else { return File() }
        return file
    }

    private func write(_ owner: String, _ file: File) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(file).write(to: url(owner), options: .atomic)
        } catch {
            // 다음 차례에 다시 쓴다
        }
    }
}

/// 걸음 통계의 셈(안드로이드 `AnalyticsScreen` 의 카드들) — 화면과 떼어 검사한다
enum StepStats {
    /// 안드로이드 `RewardEconomy.STRIDE_METERS` · `KCAL_PER_STEP`
    static let strideMeters = 0.762
    static let kcalPerStep = 0.04

    struct Week: Equatable {
        /// 오늘 − 6 ... 오늘
        var days: [Int64]
        var steps: [Int]
        var total: Int64
        var max: Int
        var dailyAvg: Int64
        var best: Int
        var metDays: Int
        var activeDays: Int
        var goalRate: Int
    }

    /// 지난 7일(없는 날은 0)
    static func week(_ rows: [DailyStepRow], goal: Int, today: Int64) -> Week {
        let days = (0..<7).map { today - 6 + Int64($0) }
        var byDay: [Int64: DailyStepRow] = [:]
        for row in rows { byDay[row.epochDay] = row }
        let steps = days.map { byDay[$0]?.steps ?? 0 }
        let total = steps.reduce(Int64(0)) { $0 + Int64($1) }
        var met = 0
        for day in days {
            guard let row = byDay[day] else { continue }
            let target = row.goal > 0 ? row.goal : goal
            if row.steps >= target { met += 1 }
        }
        let inWeek = rows.filter { $0.epochDay >= today - 6 && $0.epochDay <= today }
        let best = inWeek.map(\.steps).max() ?? 0
        return Week(days: days, steps: steps, total: total, max: Swift.max(best, goal, 1), dailyAvg: total / 7, best: best,
                    metDays: met, activeDays: steps.filter { $0 > 0 }.count, goalRate: met * 100 / 7)
    }

    struct WeekBucket: Equatable {
        var start: Int64
        var end: Int64
        var steps: Int64
        var activeDays: Int
    }

    /// 90일을 주(월요일 시작) 13개로 — 이번 주가 마지막
    static func weekBuckets(_ rows: [DailyStepRow], today: Int64, weekdayFromMonday: Int, weeks: Int = 13) -> [WeekBucket] {
        var byDay: [Int64: Int] = [:]
        for row in rows { byDay[row.epochDay] = row.steps }
        let thisMonday = today - Int64(weekdayFromMonday)
        return (0..<weeks).reversed().map { back in
            let start = thisMonday - Int64(back) * 7
            let range = (0..<7).map { start + Int64($0) }
            let steps = range.reduce(Int64(0)) { $0 + Int64(byDay[$1] ?? 0) }
            return WeekBucket(start: start, end: start + 6, steps: steps, activeDays: range.filter { (byDay[$0] ?? 0) > 0 }.count)
        }
    }

    /// 막대 높이 비율(가장 낮아도 보이게)
    static func barFraction(_ value: Int64, max: Int64, floor: Double) -> Double {
        guard max > 0 else { return floor }
        return Swift.min(1, Swift.max(floor, Double(value) / Double(max)))
    }

    static func km(_ steps: Int64) -> Double { Double(steps) * strideMeters / 1000 }
    static func kcal(_ steps: Int64) -> Double { Double(steps) * kcalPerStep }

    /// 그날 목표 대비 %(999 까지)
    static func rate(_ steps: Int64, goal: Int64) -> Int {
        guard goal > 0 else { return 0 }
        return Int(Swift.min(999, steps * 100 / goal))
    }
}
