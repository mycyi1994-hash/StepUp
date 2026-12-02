import CoreMotion
import Foundation
import Observation

/// 러닝 홈의 서버 값 — 러너 레벨 · 오늘의 보상 · 신은 신발 · 오늘 남은 에너지(안드로이드 `HomeViewModel` · `ShoeRulesRepository` 의 읽기 몫).
/// 모르는 값은 nil — 화면은 "—" 로 그리고 숫자를 지어내지 않는다. 서버에 함수가 없으면 그 칸을 숨긴다.
@MainActor
@Observable
final class RunHomeModel {
    private(set) var level: RunRunnerLevel?
    private(set) var rewards: RunDailyRewards?
    /// 서버에 0118 이 없거나 되돌렸다 — 막대를 두지 않는다
    private(set) var rewardsMissing = false
    private(set) var shoe: RunShoe?
    private(set) var shoesLoaded = false
    private(set) var energyLeft: Double?
    private(set) var wornRate: Double?
    private(set) var loading = false

    @ObservationIgnored let api: RunHomeAPI
    @ObservationIgnored private var levelMissing = false

    init(api: RunHomeAPI) {
        self.api = api
    }

    /// 한 번에 다시 읽는다(앱 복귀 · 러닝이 올라간 뒤 · 탭을 열 때)
    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        // 차례로 묻는다(다섯 번 — 화면은 받은 칸부터 채운다)
        var levelAnswer = RunHomeAPI.Answer<RunRunnerLevel>.missing
        if !levelMissing { levelAnswer = await api.runnerMe() }
        let boxAnswer = await api.boxStatus()
        let shoes = await api.shoes()
        let energy = await api.energy()
        let worn = await api.wornRate()

        switch levelAnswer {
        case .ok(let value): level = value.enabled ? value : nil
        case .missing:
            levelMissing = true
            level = nil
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
        if let list = shoes {
            shoe = list.first(where: \.equipped)
            shoesLoaded = true
        }
        if let energy { energyLeft = energy.left }
        if let worn { wornRate = worn }
    }

    /// 로그아웃 · 계정 바뀜 — 앞 계정 값을 남기지 않는다
    func forget() {
        level = nil
        rewards = nil
        rewardsMissing = false
        shoe = nil
        shoesLoaded = false
        energyLeft = nil
    }

    /// 오늘 적립 남은 분 — 에너지를 모르면 nil
    var earnMinutes: Int? { RunEnergy.minutesLeft(energy: energyLeft, shoe: shoe) }

    /// 오늘 남은 에너지로 신은 신발이 적립할 걸음(출발 전 점검) — 모르면 nil
    var energySteps: Int? {
        energyLeft.map { RunEnergy.earnableSteps(energy: $0, efficiency: shoe?.energyEfficiency ?? 1) }
    }

    /// 막대 몫(남은 에너지 ÷ 하루 에너지)
    var energyFraction: Double {
        guard let left = energyLeft, let max = level?.energyMax, max > 0 else { return 0 }
        return min(1, Swift.max(0, left / max))
    }

    /// 닳은 뒤 적립 %(서버 worn_rate) — 모르면 nil
    var wornPercent: Int? { wornRate.map { Int(($0 * 100).rounded()) } }

    func bar(pendingSteps: Int) -> RunDailyBar? {
        guard !rewardsMissing else { return nil }
        return RunDailyBar.of(rewards, today: RunGameDay.of(RunController.nowMs()), pendingSteps: pendingSteps)
    }
}

/// 하루 걸음 올리기 · 걸음 상자 — 안드로이드 `DailyStepsWorker.sync`(어제 · 오늘, 바뀐 날만, 그다음 상자)
@MainActor
final class DailyStepsSync {
    let api: RunHomeAPI
    private let pedometer = CMPedometer()
    private var sent: [Int64: RunDaySteps] = [:]
    private var sentFor: String?
    private var running = false

    /// 상자를 처음 받았을 때(서버가 new) — 화면이 한 줄 알린다
    var onNewBox: ((Int) -> Void)?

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
                readings.append(RunDaySteps(epochDay: RunDailyStepsPlan.epochDay(start, calendar: calendar), steps: steps, goal: target))
            }
        }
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

    private func steps(from start: Date, to end: Date) async -> Int? {
        await withCheckedContinuation { continuation in
            pedometer.queryPedometerData(from: start, to: end) { data, _ in
                continuation.resume(returning: data?.numberOfSteps.intValue)
            }
        }
    }
}
