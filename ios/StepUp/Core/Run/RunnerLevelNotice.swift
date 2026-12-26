import Foundation

/// 이 폰에서 이 계정이 지난번 본 러너 레벨(안드로이드 `RunnerSeen` — 글 모양 "레벨,일반,상급,분")
struct RunnerSeen: Equatable, Sendable {
    var level: Int
    var freeBoxes: Int
    var giftBoxes: Int
    var energyMinutes: Int?

    static func of(_ now: RunnerLevel) -> RunnerSeen {
        RunnerSeen(level: now.level, freeBoxes: now.freeBoxes, giftBoxes: now.giftBoxes, energyMinutes: now.energyMinutes)
    }

    func encode() -> String { "\(level),\(freeBoxes),\(giftBoxes),\(energyMinutes.map(String.init) ?? "")" }

    /// 없거나 틀린 글이면 nil(처음 보는 계정으로)
    static func decode(_ raw: String?) -> RunnerSeen? {
        guard let parts = raw?.split(separator: ",", omittingEmptySubsequences: false), parts.count == 4,
              let level = Int(parts[0]), level >= 1,
              let free = Int(parts[1]), free >= 0,
              let gift = Int(parts[2]), gift >= 0 else { return nil }
        return RunnerSeen(level: level, freeBoxes: free, giftBoxes: gift, energyMinutes: Int(parts[3]))
    }
}

/// 러너 레벨이 올랐다는 알림 한 번 — 사람이 닫으면 [snapshot] 을 본 것으로 적는다(안드로이드 `RunnerLevelNotice`)
enum RunnerLevelNotice: Equatable, Sendable {
    /// 처음 봤다 — 지난 러닝으로 채운 레벨 · 상자(서버 `boxes`)
    case welcome(level: Int, freeBoxes: Int, giftBoxes: Int, snapshot: RunnerSeen)
    /// 지난번 본 레벨보다 올랐다 — 상자는 늘어난 만큼, 에너지는 실제로 늘었을 때만, 배지는 새로 닿은 것
    case levelUp(from: Int, to: Int, energyFrom: Int?, energyTo: Int?, freeBoxes: Int, giftBoxes: Int, badge: Int?, snapshot: RunnerSeen)

    var snapshot: RunnerSeen {
        switch self {
        case .welcome(_, _, _, let s), .levelUp(_, _, _, _, _, _, _, let s): return s
        }
    }
}

enum RunnerLevelNotices {
    /// 알릴 것이 없으면 nil. 처음 보는 계정이 Lv1 · 상자 0 이면(갓 시작) 알리지 않는다
    static func of(seen: RunnerSeen?, now: RunnerLevel) -> RunnerLevelNotice? {
        guard now.enabled else { return nil }
        let snapshot = RunnerSeen.of(now)
        guard let seen else {
            if now.level <= 1 && now.freeBoxes == 0 && now.giftBoxes == 0 { return nil }
            return .welcome(level: now.level, freeBoxes: now.freeBoxes, giftBoxes: now.giftBoxes, snapshot: snapshot)
        }
        guard now.level > seen.level else { return nil }
        let energyUp = seen.energyMinutes != nil && now.energyMinutes != nil && now.energyMinutes! > seen.energyMinutes!
        let badgeBefore = RunnerLevel.badgeOf(seen.level, now.rewards.badgeLevels)
        return .levelUp(
            from: seen.level,
            to: now.level,
            energyFrom: energyUp ? seen.energyMinutes : nil,
            energyTo: energyUp ? now.energyMinutes : nil,
            freeBoxes: max(0, now.freeBoxes - seen.freeBoxes),
            giftBoxes: max(0, now.giftBoxes - seen.giftBoxes),
            badge: (now.badge > 0 && now.badge > badgeBefore) ? now.badge : nil,
            snapshot: snapshot
        )
    }
}
