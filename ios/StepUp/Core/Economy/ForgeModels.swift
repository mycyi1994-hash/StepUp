import Foundation

/// 경험치 강화(서버 0118, 규칙 forge-xp-1) — 재료 1 ~ 10켤레를 태워 통을 채운다. 실패가 없다. 숫자는 모두 서버 값.
/// 문서: docs/forge-xp-daily-contract-2026-11-19.md "강화"
enum ForgeXp {
    /// 강화 화면을 열 때(`forge_xp_materials`)
    struct Materials: Equatable, Sendable {
        let targetLevel: Int
        let targetMaxLevel: Int
        let targetPct: Double?
        /// 지금 레벨의 통 크기(만렙이면 nil)
        let targetNeed: Int?
        /// 통에 든 점수
        var targetXp: Int = 0
        let items: [Item]
        let critChance: Double
        let critMult: Double
        let maxMaterials: Int
    }

    struct Item: Equatable, Sendable, Identifiable {
        let id: Int64
        let rarity: ShoeRarity
        let level: Int
        let modelId: Int?
        let variant: Int
        let stars: Int
        let durabilityPct: Double
        let value: Int
        let pct: Double?
        /// 넣을 수 없는 까닭(서버 글자) — nil 이면 넣을 수 있다
        let block: String?
        /// 아까운 까닭(HIGHER_GRADE · LEVELED · STARS3 · LAST_MODEL · SELL_UNLOCKED · TOP_LEVEL · TOP_EFFICIENCY)
        let precious: [String]
    }

    /// 넣기 전 견적(`forge_xp_quote`)
    struct Quote: Equatable, Sendable {
        let quoteVersion: String
        let levelBefore: Int
        let needBefore: Int?
        let levelAfter: Int
        let pctAfter: Double?
        let levels: Int
        let gain: Int
        let overflowPossible: Bool
    }

    /// 넣은 결과(`forge_xp_add` · `forge_xp_result`)
    struct Result: Equatable, Sendable {
        let levelBefore: Int
        let levelAfter: Int
        let levels: Int
        let gain: Int
        let pctAfter: Double?
        let crits: Int
        let overflow: Int
        let levelBoxes: [Int]
        /// 넣은 뒤 통 크기(만렙이면 nil)
        var needAfter: Int?
        /// 넣은 재료마다 — 제 값 · 물려준 값 · 대성공 · 들어간 값
        var materials: [ResultMaterial] = []

        var leveledUp: Bool { levels > 0 || levelAfter > levelBefore }
    }

    struct ResultMaterial: Equatable, Sendable {
        let id: Int64
        let own: Int
        let inherit: Int
        let crit: Bool
        let value: Int
    }

    enum Answer<Value: Equatable & Sendable>: Equatable, Sendable {
        case ok(Value)
        /// 서버가 거절한 까닭(TARGET 까닭 · MATERIALS_INVALID · MATERIAL_UNAVAILABLE · NO_VALUE · QUOTE_CHANGED · KEY_REUSED …)
        case error(String)
    }

    static func materials(_ o: JSONObject) -> Answer<Materials>? {
        if let error = o.string("error") { return .error(error) }
        guard o.bool("ok") == true else { return nil }
        let target = o.object("target")
        let crit = o.object("crit")
        let items: [Item] = o.objects("items").compactMap { row in
            guard let id = row.int64("id") else { return nil }
            return Item(
                id: id, rarity: ShoeRarity.of(row.string("rarity")), level: row.int("level") ?? 1,
                modelId: row.int("model_id"), variant: row.int("variant") ?? 0, stars: row.int("stars") ?? 0,
                durabilityPct: row.double("durability_pct") ?? 0, value: row.int("value") ?? 0, pct: row.double("pct"),
                block: row.string("block"), precious: row.strings("precious")
            )
        }
        var out = Materials(
            targetLevel: target?.int("level") ?? 1, targetMaxLevel: target?.int("max_level") ?? 20,
            targetPct: target?.double("pct"), targetNeed: target?.int("need"), items: items,
            critChance: crit?.double("chance") ?? 0, critMult: crit?.double("mult") ?? 1,
            maxMaterials: max(1, o.int("max_materials") ?? 10)
        )
        out.targetXp = target?.int("xp") ?? 0
        return .ok(out)
    }

    static func quote(_ o: JSONObject) -> Answer<Quote>? {
        if let error = o.string("error") { return .error(error) }
        guard o.bool("ok") == true, let version = o.string("quote_version") else { return nil }
        let before = o.object("before")
        let after = o.object("after")
        return .ok(Quote(
            quoteVersion: version, levelBefore: before?.int("level") ?? 1, needBefore: before?.int("need"),
            levelAfter: after?.int("level") ?? 1,
            pctAfter: after?.double("pct"), levels: after?.int("levels") ?? 0, gain: o.int("gain") ?? 0,
            overflowPossible: o.bool("overflow_possible") ?? false
        ))
    }

    static func result(_ o: JSONObject) -> Answer<Result>? {
        if let error = o.string("error") { return .error(error) }
        guard o.bool("ok") == true else { return nil }
        var out = Result(
            levelBefore: o.int("level_before") ?? 1, levelAfter: o.int("level_after") ?? 1, levels: o.int("levels") ?? 0,
            gain: o.int("gain") ?? 0, pctAfter: o.double("pct_after"), crits: o.int("crits") ?? 0,
            overflow: o.int("overflow") ?? 0, levelBoxes: o.ints("level_boxes")
        )
        out.needAfter = o.int("need_after").flatMap { $0 > 0 ? $0 : nil }
        out.materials = o.objects("materials").compactMap { m in
            guard let id = m.int64("id") else { return nil }
            return ResultMaterial(id: id, own: m.int("own") ?? 0, inherit: m.int("inherit") ?? 0, crit: m.bool("crit") ?? false, value: m.int("value") ?? 0)
        }
        return .ok(out)
    }

    /// 점수 → 통의 0.1% 단위(안드로이드 `ForgeXp.tenths`)
    static func tenths(_ points: Int, need: Int?) -> Int? {
        guard let need, need > 0 else { return nil }
        return Int(Int64(max(0, points)) * 1000 / Int64(need))
    }

    /// 서버 % → 0.1% 단위
    static func tenths(pct: Double?) -> Int? {
        guard let pct, pct.isFinite, pct >= 0 else { return nil }
        return Int((pct * 10).rounded())
    }

    /// "39.7%"
    static func formatPct(_ tenths: Int) -> String { "\(tenths / 10).\(tenths % 10)%" }

    /// "+39.7%"
    static func formatGain(_ tenths: Int) -> String { "+" + formatPct(tenths) }

    /// 0.10 → "10%" · 0.125 → "12.5%"
    static func formatChance(_ chance: Double) -> String {
        let tenths = Int((min(1, max(0, chance)) * 1000).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10)%" : "\(tenths / 10).\(tenths % 10)%"
    }

    /// 2.0 → "2" · 1.5 → "1.5"
    static func formatMult(_ mult: Double) -> String {
        mult == mult.rounded(.down) ? String(Int64(mult)) : String(format: "%.1f", mult)
    }

    /// 넣을 수 없는 까닭 → 글 키(안드로이드 `ShoeUpgradeScreen` 의 까닭 줄)
    static func blockKey(_ block: String) -> String {
        switch block {
        case "GONE": return "fxp_block_gone"
        case "IN_ROOM": return "fxp_block_in_room"
        case "LOCKED": return "fxp_block_locked"
        case "NO_VALUE": return "fxp_block_no_value"
        case "LISTED": return "upg_block_listed"
        case "ON_CHAIN": return "upg_block_chain"
        case "EQUIPPED": return "upg_block_equipped"
        case "LEVEL": return "upg_block_level"
        default: return "upg_block_locked"
        }
    }

    /// 아까운 까닭 → 글 키
    static func preciousKey(_ reason: String) -> String {
        switch reason {
        case "HIGHER_GRADE": return "fxp_why_higher_grade"
        case "LEVELED": return "fxp_why_leveled"
        case "STARS3": return "fxp_why_stars3"
        case "LAST_MODEL": return "fxp_why_last_model"
        case "SELL_UNLOCKED": return "fxp_why_sell_unlocked"
        case "TOP_LEVEL": return "fxp_why_top_level_plain"
        case "TOP_EFFICIENCY": return "fxp_why_top_efficiency_plain"
        case "NICKNAMED": return "fxp_why_nicknamed"
        default: return "fxp_why_other"
        }
    }

    /// 대상이 강화될 수 없는 까닭 → 제목 키
    static func targetBlockKey(_ error: String) -> String {
        switch error {
        case "RUNNING": return "fxp_crew_running_title"
        case "MATERIALS_INVALID": return "fxp_rej_other"
        case "QUOTE_CHANGED": return "fxp_quote_changed"
        case "KEY_REUSED": return "fxp_rej_key"
        default: return "fxp_rejected_title"
        }
    }

    /// 값이 낮은 것부터 [max] 켤레 — "남는 신발 넣기"(아까운 신발 · 막힌 신발은 빼고)
    static func bulkPick(_ items: [Item], max: Int) -> [Int64] {
        items.filter { $0.block == nil && $0.value > 0 && $0.precious.isEmpty }
            .sorted { ($0.value, $0.id) < ($1.value, $1.id) }
            .prefix(max)
            .map(\.id)
    }
}
