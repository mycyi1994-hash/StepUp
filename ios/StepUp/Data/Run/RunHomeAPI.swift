import Foundation

/// 러닝 홈이 읽는 서버 값 — 안드로이드 `RunnerLevelApi` · `DailyRewardsApi` · `EconomyApi`(my_economy · my_sneakers · shoe_rules_v4) ·
/// `EventApi`(steps_sync · step_box_claim). 모두 읽기(걸음 올리기 · 상자 받기만 쓰기), 앱은 값을 지어내지 않는다.
@MainActor
final class RunHomeAPI {
    let service: SupabaseService

    init(service: SupabaseService) {
        self.service = service
    }

    enum Answer<Value> {
        case ok(Value)
        /// 서버에 함수가 아직 없다 — 칸을 숨긴다(다시 묻지 않는다)
        case missing
        case failed
    }

    private func call(_ name: String, body: Data = Data("{}".utf8)) async -> Answer<Data> {
        switch await service.rpcRaw(name, body: body) {
        case .ok(let data): return .ok(data)
        case .rejected(let reason): return SupabaseRunServer.missingFunction(reason) ? .missing : .failed
        case .retry, .signInRequired: return .failed
        }
    }

    /// 러너 레벨 — 홈 카드(RunRunnerLevel)와 내 정보 묶음의 모델(RunnerLevel — 상자 · 보상 · 알림)을 같은 응답에서
    func runnerMe() async -> Answer<(RunRunnerLevel, RunnerLevel?)> {
        switch await call("runner_me") {
        case .ok(let data): return RunRunnerLevel.parse(data).map { .ok(($0, RunnerLevel.parse(data))) } ?? .failed
        case .missing: return .missing
        case .failed: return .failed
        }
    }

    func boxStatus() async -> Answer<RunDailyRewards?> {
        switch await call("box_status") {
        case .ok(let data): return .ok(RunDailyRewards.parse(data, fetchedAt: RunController.nowMs()))
        case .missing: return .missing
        case .failed: return .failed
        }
    }

    /// 오늘 남은 에너지 · 하루 에너지(my_economy)
    func energy() async -> (left: Double, max: Double)? {
        guard case .ok(let data) = await call("my_economy") else { return nil }
        guard let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]], let row = rows.first,
              let left = RunJSON.double(row["energy_left"]) else { return nil }
        return (left, RunJSON.double(row["energy_max"]) ?? 0)
    }

    /// 내 신발 — 신은 신발이 맨 앞(서버 차례)
    func shoes() async -> [RunShoe]? {
        guard case .ok(let data) = await call("ios_my_sneakers") else { return nil }
        return try? JSONDecoder().decode([RunShoe].self, from: data)
    }

    /// 신발 규칙(shoe_rules_v4 — 등급 포인트 값 · stats · 목표) — 못 읽으면 nil
    func rules() async -> RunShoeRules? {
        guard case .ok(let data) = await call("shoe_rules_v4") else { return nil }
        return RunShoeRules.parse(data)
    }

    /// 하루 러닝 목표(0118 `profile_set_daily_goal` — 오늘 보상 걸음이 있으면 다음 날부터). 서버가 적은 값, 못 보내면 nil
    func setDailyGoal(_ goal: Int) async -> Int? {
        let body = (try? JSONSerialization.data(withJSONObject: ["p_goal": goal])) ?? Data("{}".utf8)
        guard case .ok(let data) = await call("profile_set_daily_goal", body: body) else { return nil }
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return Int(text) ?? RunJSON.int((try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])))
    }

    func stepsSync(_ days: [RunDaySteps]) async -> Bool {
        if case .ok = await call("steps_sync", body: RunDailyStepsPlan.body(days)) { return true }
        return false
    }

    func stepBoxClaim() async -> RunStepBox? {
        guard case .ok(let data) = await call("step_box_claim") else { return nil }
        return RunStepBox.parse(data)
    }
}
