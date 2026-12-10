import Foundation

/// 러너 레벨 배지(서버 0121 `runner_badges` — Lv10 · 20 · 30) — 크루 명단 · 대기실 이름 옆 "러너 Lv10"(안드로이드 `RunnerBadges` · `rememberRunnerBadges`).
/// 서버가 러너 레벨을 끄면 빈 답이라 표시가 없다. 받은 사람은 10분 동안 다시 묻지 않는다.
@MainActor
enum RunnerBadges {
    /// 한 번에 묻는 사람 수(서버 상한)
    static let maxPerCall = 200
    private static let ttl: TimeInterval = 600
    private static var cache: [String: (badge: Int, at: Date)] = [:]

    /// 서버 사용자 id 모양(uuid)인가 — 하나라도 틀리면 서버가 묶음째 거절한다
    nonisolated static func isUserId(_ id: String) -> Bool { UUID(uuidString: id) != nil }

    /// 응답(줄 배열) → 사용자 id(소문자) → 배지. 배지가 0 인 줄은 뺀다. 배열이 아니면 nil
    nonisolated static func parse(_ data: Data) -> [String: Int]? {
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        var out: [String: Int] = [:]
        for row in rows {
            guard let id = row["user_id"] as? String, !id.isEmpty else { continue }
            let badge = (row["badge"] as? NSNumber)?.intValue
                ?? (row["level"] as? NSNumber).map { RunnerLevel.badgeOf($0.intValue) } ?? 0
            if badge > 0 { out[id.lowercased()] = badge }
        }
        return out
    }

    /// 받아 둔 값 — 바로 그린다
    static func cached(_ ids: [String]) -> [String: Int] {
        var out: [String: Int] = [:]
        for id in ids { if let hit = cache[id.lowercased()], hit.badge > 0 { out[id.lowercased()] = hit.badge } }
        return out
    }

    /// 받은 지 10분 안인 사람은 다시 묻지 않고 나머지를 한 번에 묻는다. 못 받으면 받아 둔 값만
    static func load(_ ids: [String], service: SupabaseService) async -> [String: Int] {
        let now = Date()
        let wanted = Array(Set(ids.map { $0.lowercased() }.filter(isUserId))).sorted()
        let stale = wanted.filter { id in cache[id].map { now.timeIntervalSince($0.at) > ttl } ?? true }
        if !stale.isEmpty {
            let body = (try? JSONSerialization.data(withJSONObject: ["p_users": Array(stale.prefix(maxPerCall))])) ?? Data("{}".utf8)
            if case .ok(let data) = await service.rpcRaw("runner_badges", body: body), let got = parse(data) {
                for id in stale.prefix(maxPerCall) { cache[id] = (got[id] ?? 0, now) }
            }
        }
        return cached(wanted)
    }
}

/// 이름 옆 작은 글자 "러너 Lv10" — 배지가 없으면 nil(색 면 · 알약 없이 글자만, 안드로이드 `runnerNameMark`)
func runnerNameMark(_ badge: Int?) -> String? {
    guard let badge, badge > 0 else { return nil }
    return L("rl_name_mark", badge)
}
