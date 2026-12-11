import Foundation

/// 서버 원장 한 줄(`sup_ledger` — 안드로이드 `LedgerEntryRow` · 폰 원장 `RewardEntity` 의 사본)
struct LedgerEntry: Decodable, Equatable, Identifiable, Sendable {
    let id: Int64
    let kind: String
    let amount: Double
    let description: String?
    let occurredAt: String

    enum CodingKeys: String, CodingKey {
        case id, kind, amount, description
        case occurredAt = "occurred_at"
    }

    var timestamp: Int64 { AccountTime.parse(occurredAt).map { Int64($0.timeIntervalSince1970 * 1000) } ?? 0 }
}

/// 원장 받기(안드로이드 `EconomyApi.ledgerPage` — 번호 순 1,000 줄씩) · SUP 내역 · 업적이 읽는다
enum LedgerStore {
    /// 이 계정 원장 전부(최대 10쪽) — 못 받으면 nil
    @MainActor
    static func fetchAll(service: SupabaseService, pages: Int = 10) async -> [LedgerEntry]? {
        var all: [LedgerEntry] = []
        var after: Int64 = 0
        for _ in 0..<pages {
            let page: [LedgerEntry]? = try? await service.send { client in
                try await client.from("sup_ledger").select("id,kind,amount,description,occurred_at")
                    .gt("id", value: Int(after)).order("id", ascending: true).limit(1000).execute().value
            }
            guard let page else { return nil }
            all += page
            guard page.count == 1000, let last = page.last else { break }
            after = last.id
        }
        return all
    }
}
