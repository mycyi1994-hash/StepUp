import CoreMotion
import Foundation
import Observation

/// 러닝 홈의 서버 값 — 러너 레벨 · 오늘의 보상 · 신은 신발 · 오늘 남은 에너지(안드로이드 `HomeViewModel` · `ShoeRulesRepository` 의 읽기 몫).
/// 모르는 값은 nil — 화면은 "—" 로 그리고 숫자를 지어내지 않는다. 서버에 함수가 없으면 그 칸을 숨긴다.
@MainActor
@Observable
final class RunHomeModel {
    private(set) var level: RunRunnerLevel?
    /// 같은 응답의 내 정보 묶음 모델(상자 · 다음 보상 · 레벨업 알림)
    private(set) var runnerLevel: RunnerLevel?
    /// 레벨업 · 처음 본 요약 — 닫아야 본 것으로 적는다(안드로이드 `RunnerLevelRepository.notice`)
    private(set) var levelNotice: RunnerLevelNotice?
    private(set) var rewards: RunDailyRewards?
    /// 서버에 0118 이 없거나 되돌렸다 — 막대를 두지 않는다
    private(set) var rewardsMissing = false
    private(set) var shoe: RunShoe?
    private(set) var shoesLoaded = false
    private(set) var energyLeft: Double?
    /// 서버 신발 규칙 — 못 읽었으면 nil(그동안 기본값으로 셈한다)
    private(set) var rules: RunShoeRules?
    private(set) var loading = false
    /// 목표를 보내는 중
    private(set) var savingGoal = false

    @ObservationIgnored let api: RunHomeAPI
    @ObservationIgnored private var levelMissing = false
    @ObservationIgnored private var rawShoe: RunShoe?
    /// 이 신발이 능력치 5판인가(신발 묶음의 `stat_v5` — 효율에 부작용이 없다)
    @ObservationIgnored var isV5: (Int64) -> Bool = { _ in false }
    /// 알림을 계정마다 적는 열쇠(서버 사용자 id)
    @ObservationIgnored var owner: () -> String? = { nil }

    init(api: RunHomeAPI) {
        self.api = api
    }

    /// 한 번에 다시 읽는다(앱 복귀 · 러닝이 올라간 뒤 · 탭을 열 때)
    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        // 차례로 묻는다(화면은 받은 칸부터 채운다)
        var levelAnswer = RunHomeAPI.Answer<(RunRunnerLevel, RunnerLevel?)>.missing
        if !levelMissing { levelAnswer = await api.runnerMe() }
        let boxAnswer = await api.boxStatus()
        let shoes = await api.shoes()
        let energy = await api.energy()
        let fetchedRules = await api.rules()

        switch levelAnswer {
        case .ok(let (home, full)):
            level = home.enabled ? home : nil
            runnerLevel = full.flatMap { $0.enabled ? $0 : nil }
            if let full = runnerLevel { updateNotice(full) }
        case .missing:
            levelMissing = true
            level = nil
            runnerLevel = nil
        case .failed: break
        }
        switch boxAnswer {
        case .ok(let value):
            rewards = value
            rewardsMissing = value == nil
        case .missing:
            rewards = nil
            rewardsMissing = true
        case .failed: break
        }
        if let fetchedRules { rules = fetchedRules }
        if let list = shoes {
            rawShoe = list.first(where: \.equipped)
            shoesLoaded = true
        }
        applyRules()
        if let energy { energyLeft = energy.left }
    }

    /// 신발 묶음이 5판 표시를 새로 읽었을 때 등 — 배수를 다시 채운다
    func applyRules() {
        shoe = rawShoe.map { (rules ?? .fallback).apply($0, v5: isV5($0.id)) }
    }

    /// 로그아웃 · 계정 바뀜 — 앞 계정 값을 남기지 않는다
    func forget() {
        level = nil
        runnerLevel = nil
        levelNotice = nil
        rewards = nil
        rewardsMissing = false
        rawShoe = nil
        shoe = nil
        shoesLoaded = false
        energyLeft = nil
    }

    // MARK: - 러너 레벨 알림

    private func seenKey(_ owner: String) -> String { "run_runner_seen_" + owner }

    private func updateNotice(_ now: RunnerLevel) {
        guard let who = owner() else { return }
        let seen = RunnerSeen.decode(UserDefaults.standard.string(forKey: seenKey(who)))
        if let notice = RunnerLevelNotices.of(seen: seen, now: now) {
            levelNotice = notice
            return
        }
        levelNotice = nil
        let snapshot = RunnerSeen.of(now)
        if seen != snapshot { UserDefaults.standard.set(snapshot.encode(), forKey: seenKey(who)) }
    }

    /// 알림을 닫았다 — 보인 값을 이 계정이 본 것으로 적는다
    func consumeNotice() {
        guard let shown = levelNotice else { return }
        levelNotice = nil
        guard let who = owner() else { return }
        UserDefaults.standard.set(shown.snapshot.encode(), forKey: seenKey(who))
    }

    // MARK: - 목표

    var goalRule: RunShoeRules.Goal { (rules ?? .fallback).goal }

    /// 하루 목표 바꾸기 — 서버가 적은 값(못 보내면 nil). 바뀐 목표는 오늘 보상 걸음이 있으면 다음 날부터(서버가 정한다)
    func setGoal(_ goal: Int) async -> Int? {
        savingGoal = true
        defer { savingGoal = false }
        let saved = await api.setDailyGoal(goalRule.fit(goal))
        if saved != nil, case .ok(let value) = await api.boxStatus() { rewards = value }
        return saved
    }

    // MARK: - 화면 값

    /// 오늘 적립 남은 분 — 에너지를 모르면 nil
    var earnMinutes: Int? { RunEnergy.minutesLeft(energy: energyLeft, shoe: shoe) }

    /// 오늘 남은 에너지로 신은 신발이 적립할 걸음(출발 전 점검) — 모르면 nil
    var energySteps: Int? {
        energyLeft.map {
            RunEnergy.earnableSteps(energy: $0, efficiency: shoe?.energyEfficiency ?? 1, multiplier: shoe?.energyMult ?? 1,
                                    stepsPerEnergy: (rules ?? .fallback).stepsPerEnergy)
        }
    }

    /// 막대 몫(남은 에너지 ÷ 하루 에너지)
    var energyFraction: Double {
        guard let left = energyLeft, let max = level?.energyMax, max > 0 else { return 0 }
        return min(1, Swift.max(0, left / max))
    }

    /// 닳은 뒤 적립 %(서버 worn_rate) — 서버 규칙을 모르거나 0 이면 nil(예전 글)
    var wornPercent: Int? {
        guard let rate = rules?.wornRate, rate > 0 else { return nil }
        return Int((rate * 100).rounded())
    }

    func bar(pendingSteps: Int) -> RunDailyBar? {
        guard !rewardsMissing else { return nil }
        return RunDailyBar.of(rewards, today: RunGameDay.of(RunController.nowMs()), pendingSteps: pendingSteps)
    }
}

/// 하루 걸음 올리기 · 걸음 상자 — 안드로이드 `DailyStepsWorker.sync`(어제 · 오늘, 바뀐 날만, 그다음 상자)
@MainActor
@Observable
final class DailyStepsSync {
    @ObservationIgnored let api: RunHomeAPI
    @ObservationIgnored private let pedometer = CMPedometer()
    private var sent: [Int64: RunDaySteps] = [:]
    private var sentFor: String?
    private var running = false
    /// 이 폰이 센 오늘 걸음(마지막으로 읽은 값) — 오늘의 보상(0118)이 없을 때 러닝 홈의 걸음 칸
    private(set) var todaySteps: Int?

    /// 상자를 처음 받았을 때(서버가 new) — 화면이 한 줄 알린다
    var onNewBox: ((Int) -> Void)?
    /// 이 폰에 쌓는 하루 걸음(걸음 통계) — 계정마다
    @ObservationIgnored let history = DailyStepStore()

    init(api: RunHomeAPI) {
        self.api = api
    }

    /// [goal] 은 서버 목표(box_status) — 모르면 새 계정 기본 6,000
    func sync(owner: String?, goal: Int?) async {
        guard let owner, !running else { return }
        guard CMPedometer.isStepCountingAvailable() else { return }
        // 첫 실행 권한 차례(위치 → 움직임 → 알림) 전에는 읽지 않는다 — 읽으면 움직임 창이 먼저 뜬다(Core/Push/FirstRunPermissions)
        guard FirstRunPermissions.motionAsked else { return }
        switch CMPedometer.authorizationStatus() {
        case .denied, .restricted: return
        default: break
        }
        running = true
        defer { running = false }
        if owner != sentFor {
            sent = [:]
            sentFor = owner
        }
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else { return }
        let target = goal.flatMap { $0 > 0 ? $0 : nil } ?? 6_000
        var readings: [RunDaySteps] = []
        for (start, end) in [(yesterday, today), (today, now)] {
            if let steps = await steps(from: start, to: end) {
                if start == today { todaySteps = steps }
                readings.append(RunDaySteps(epochDay: RunDailyStepsPlan.epochDay(start, calendar: calendar), steps: steps, goal: target))
            }
        }
        // 걸음 통계 — 처음이면 지난 7일(CMPedometer 가 아는 만큼), 그 뒤엔 어제 · 오늘을 큰 값으로
        let todayEpoch0 = RunDailyStepsPlan.epochDay(today, calendar: calendar)
        if !history.backfilled(owner: owner) {
            var back: [DailyStepRow] = []
            for offset in 2..<7 {
                guard let start = calendar.date(byAdding: .day, value: -offset, to: today),
                      let end = calendar.date(byAdding: .day, value: 1, to: start),
                      let steps = await steps(from: start, to: end) else { continue }
                back.append(DailyStepRow(epochDay: RunDailyStepsPlan.epochDay(start, calendar: calendar), steps: steps, goal: 0))
            }
            history.merge(owner: owner, back, backfill: true, today: todayEpoch0)
        }
        history.merge(owner: owner, readings.map { DailyStepRow(epochDay: $0.epochDay, steps: $0.steps, goal: $0.goal) }, today: todayEpoch0)
        let days = RunDailyStepsPlan.toSend(readings, sent: sent)
        if !days.isEmpty, await api.stepsSync(days) {
            for day in days { sent[day.epochDay] = day }
            let todayEpoch = RunDailyStepsPlan.epochDay(today, calendar: calendar)
            sent = sent.filter { $0.key >= todayEpoch - 1 }
        }
        if let box = await api.stepBoxClaim(), box.on, box.isNew {
            onNewBox?(box.need)
        }
    }

    /// 최근 7일 걸음(오래된 날 먼저 · 오늘 마지막) — 걸음 권한이 없으면 nil(안드로이드 `RecordWeek`)
    func lastSevenDays() async -> [Int]? {
        guard CMPedometer.isStepCountingAvailable(), FirstRunPermissions.motionAsked else { return nil }
        switch CMPedometer.authorizationStatus() {
        case .denied, .restricted: return nil
        default: break
        }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var out: [Int] = []
        for back in (0..<7).reversed() {
            guard let start = calendar.date(byAdding: .day, value: -back, to: today) else { return nil }
            let end = back == 0 ? Date() : (calendar.date(byAdding: .day, value: 1, to: start) ?? Date())
            out.append(await steps(from: start, to: end) ?? 0)
        }
        return out
    }

    private func steps(from start: Date, to end: Date) async -> Int? {
        await withCheckedContinuation { continuation in
            pedometer.queryPedometerData(from: start, to: end) { data, _ in
                continuation.resume(returning: data?.numberOfSteps.intValue)
            }
        }
    }
}
