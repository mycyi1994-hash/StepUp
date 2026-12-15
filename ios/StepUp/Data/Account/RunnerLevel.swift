import Foundation

/// 러너 레벨 — 서버 `runner_me()`(0121, docs/runner-level-contract-2026-11-21.md). 안드로이드 `domain/RunnerLevel.kt` 의 `RunnerLevel.parse` 와 같은 규칙.
/// **값은 모두 서버가 셈한다** — 앱은 받은 값을 그릴 뿐 레벨 · 상자 · 에너지를 스스로 정하지 않는다. 빠진 칸만 계약의 규칙대로 채운다.
struct RunnerLevel: Equatable, Sendable {
    var enabled: Bool
    var level: Int
    var maxLevel: Int
    var steps: Int64
    var levelSteps: Int64
    var levelFrom: Int64
    /// 다음 레벨이 시작되는 누적 걸음 — 만렙이면 nil
    var nextAt: Int64?
    var toNext: Int64?
    var energyMinutes: Int?
    /// 다음 레벨이 되면 하루 분(서버 `next_energy_minutes`) — 적립 시간 창의 "다음 레벨이 되면" 줄
    var nextEnergyMinutes: Int? = nil
    var badge: Int
    var freeBoxes: Int
    var giftBoxes: Int
    var rewards: Rewards

    struct Rewards: Equatable, Sendable {
        var energyMinutesPerLevel: Int?
        var freeEveryLevel: Int?
        var giftEvery: Int?
        var badgeLevels: [Int]
    }

    static let defaultMaxLevel = 30
    static let defaultLevelSteps: Int64 = 10_000
    static let defaultBadgeLevels = [10, 20, 30]

    var isMax: Bool { level >= maxLevel || nextAt == nil }

    /// 이 레벨 안에서 간 만큼(0 ~ 1, 만렙이면 1)
    var progress: Double {
        guard !isMax, let next = nextAt else { return 1 }
        let span = next - levelFrom
        guard span > 0 else { return 0 }
        return min(1, max(0, Double(steps - levelFrom) / Double(span)))
    }

    /// 다음 레벨까지 남은 걸음 — 만렙이면 nil
    var stepsToNext: Int64? {
        if isMax { return nil }
        guard let left = toNext ?? nextAt.map({ $0 - steps }) else { return nil }
        return max(0, left)
    }

    /// 이 레벨 안에서 간 걸음 / 이 레벨의 걸음 — 만렙이면 nil
    var intoLevel: (into: Int64, span: Int64)? {
        guard let next = nextAt else { return nil }
        let span = next - levelFrom
        guard span > 0 else { return nil }
        return (min(span, max(0, steps - levelFrom)), span)
    }

    static func badgeOf(_ level: Int, _ badgeLevels: [Int] = defaultBadgeLevels) -> Int {
        badgeLevels.filter { (1...level).contains($0) }.max() ?? 0
    }

    enum RewardKind: Equatable, Sendable { case freeBox, giftBox, badge }

    /// 다음 보상 — 레벨 순으로 셋까지(안드로이드 `runnerNextRewards`). 서버 `rewards` 로만 센다
    var nextRewards: [(level: Int, kind: RewardKind)] {
        if isMax { return [] }
        var out: [(level: Int, kind: RewardKind)] = []
        if (rewards.freeEveryLevel ?? 0) > 0 { out.append((level + 1, .freeBox)) }
        if let every = rewards.giftEvery, every > 0 {
            let at = (level / every + 1) * every
            if at <= maxLevel { out.append((at, .giftBox)) }
        }
        if let badgeAt = rewards.badgeLevels.first(where: { $0 > level && $0 <= maxLevel }) {
            out.append((badgeAt, .badge))
        }
        return Array(out.sorted { $0.level < $1.level }.prefix(3))
    }

    /// 응답 글 → 러너 레벨. 객체가 아니거나 레벨 · 걸음이 둘 다 없으면 nil(보일 것이 없다)
    static func parse(_ data: Data) -> RunnerLevel? {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let maxLevel = int(o["max_level"]).flatMap { $0 >= 1 ? $0 : nil } ?? defaultMaxLevel
        let levelSteps = int64(o["level_steps"]).flatMap { $0 > 0 ? $0 : nil } ?? defaultLevelSteps
        let stepsRaw = int64(o["steps"]).map { max(0, $0) }
        guard let rawLevel = int(o["level"]) ?? stepsRaw.map({ Int(1 + $0 / levelSteps) }) else { return nil }
        let level = min(maxLevel, max(1, rawLevel))
        let levelFrom = int64(o["level_from"]).map { max(0, $0) } ?? Int64(level - 1) * levelSteps
        let steps = stepsRaw ?? levelFrom
        // 만렙이면 서버가 null 을 보낸다 — 칸이 아예 없을 때만 규칙대로 채운다
        let nextAt: Int64? = o.keys.contains("next_at") ? int64(o["next_at"]) : (level < maxLevel ? Int64(level) * levelSteps : nil)
        let toNext: Int64? = o.keys.contains("to_next") ? int64(o["to_next"]).map { max(0, $0) } : nextAt.map { max(0, $0 - steps) }
        let rewards = o["rewards"] as? [String: Any]
        let badgeLevels = ((rewards?["badge_levels"] as? [Any])?.compactMap { int($0) }.filter { $0 > 0 }).flatMap { $0.isEmpty ? nil : $0 }
            ?? defaultBadgeLevels
        let boxes = o["boxes"] as? [String: Any]
        return RunnerLevel(
            enabled: (o["enabled"] as? Bool) ?? true,
            level: level,
            maxLevel: maxLevel,
            steps: steps,
            levelSteps: levelSteps,
            levelFrom: levelFrom,
            nextAt: nextAt,
            toNext: toNext,
            energyMinutes: int(o["energy_minutes"]).flatMap { $0 >= 0 ? $0 : nil },
            nextEnergyMinutes: int(o["next_energy_minutes"]).flatMap { $0 >= 0 ? $0 : nil },
            badge: int(o["badge"]).flatMap { $0 >= 0 ? $0 : nil } ?? badgeOf(level, badgeLevels),
            freeBoxes: max(0, int(boxes?["free"]) ?? 0),
            giftBoxes: max(0, int(boxes?["gift"]) ?? 0),
            rewards: Rewards(
                energyMinutesPerLevel: int(rewards?["energy_minutes_per_level"]).flatMap { $0 > 0 ? $0 : nil },
                freeEveryLevel: int(rewards?["free_every_level"]).flatMap { $0 > 0 ? $0 : nil },
                giftEvery: int(rewards?["gift_every"]).flatMap { $0 > 0 ? $0 : nil },
                badgeLevels: badgeLevels
            )
        )
    }

    private static func int64(_ any: Any?) -> Int64? {
        switch any {
        case let n as NSNumber:
            let d = n.doubleValue
            guard d.isFinite, abs(d) < 9e15 else { return nil }
            return Int64(d)
        case let s as String: return Int64(s)
        default: return nil
        }
    }

    private static func int(_ any: Any?) -> Int? {
        int64(any).flatMap { abs($0) < Int64(Int32.max) ? Int($0) : nil }
    }
}
