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

    func runnerMe() async -> Answer<RunRunnerLevel> {
        switch await call("runner_me") {
        case .ok(let data): return RunRunnerLevel.parse(data).map { .ok($0) } ?? .failed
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
        guard case .ok(let data) = await call("my_sneakers") else { return nil }
        return try? JSONDecoder().decode([RunShoe].self, from: data)
    }

    /// 다 닳은 뒤 적립 비율(shoe_rules_v4 의 stats.worn_rate) — 모르면 nil
    func wornRate() async -> Double? {
        guard case .ok(let data) = await call("shoe_rules_v4"),
              let o = RunJSON.object(data), let stats = o["stats"] as? [String: Any] else { return nil }
        return RunJSON.double(stats["worn_rate"])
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
