import Foundation

/// 신발 등급 여섯(서버 0066 — 레드라인 · 피니시도 등급). 안드로이드 `Rarity` · `ShoeTier`
enum ShoeRarity: String, CaseIterable, Sendable, Comparable {
    case common = "COMMON"
    case rare = "RARE"
    case epic = "EPIC"
    case legendary = "LEGENDARY"
    case redline = "REDLINE"
    case finish = "FINISH"

    static func of(_ id: String?) -> ShoeRarity {
        id.flatMap(ShoeRarity.init(rawValue:)) ?? .common
    }

    var order: Int { ShoeRarity.allCases.firstIndex(of: self) ?? 0 }

    /// 화면 이름 키 — "shoe_tier_redline"
    var nameKey: String { "shoe_tier_\(rawValue.lowercased())" }

    /// 예전 도감(속성 × 변형)에서 이 등급의 변형 수 — 그림 · 이름 번호를 고를 때만
    var legacyVariantCount: Int {
        switch self {
        case .common, .rare: return 4
        case .epic: return 3
        case .legendary, .redline, .finish: return 2
        }
    }

    static func < (lhs: ShoeRarity, rhs: ShoeRarity) -> Bool { lhs.order < rhs.order }
}

/// 서버 신발 한 켤레(`my_sneakers`, 0116) — 앱은 이 값을 비출 뿐 스스로 바꾸지 않는다
struct ServerSneaker: Identifiable, Equatable, Sendable {
    let id: Int64
    let faction: String
    let rarity: ShoeRarity
    let variant: Int
    let level: Int
    let maxLevel: Int
    /// 적립 +bps · 에너지 절약 bps(포인트를 더한 값)
    let efficiencyBps: Int
    let comfortBps: Int
    /// 남은 비율(%)
    let durabilityPct: Double
    let equipped: Bool
    /// STARTER · FREE_DRAW · BONUS_DRAW · IMPORT · MINT …
    let origin: String
    let chainState: String
    /// OWNED · LISTED …
    let status: String
    let mintNumber: Int64
    let modelId: Int?
    let kmRun: Double
    let lockKm: Double
    /// 남은 · 최대 내구도(1분 달리면 5 줄어든다)
    let durabilityNow: Int
    let durabilityMax: Int
    let pointsTotal: Int
    let pointsFree: Int
    let pointsEfficiency: Int
    let pointsComfort: Int
    let pointsDurability: Int
    let pointsRespec: Bool
    /// 내구도 1 고치는 값(무료 수리가 남아 있으면 서버가 0 을 준다)
    let repairCostPerUnit: Double

    init?(_ o: JSONObject) {
        guard let id = o.int64("id") else { return nil }
        self.id = id
        faction = o.string("faction") ?? "NONE"
        rarity = ShoeRarity.of(o.string("rarity"))
        variant = o.int("variant") ?? 0
        level = o.int("level") ?? 1
        maxLevel = o.int("max_level") ?? 20
        efficiencyBps = o.int("efficiency_bps") ?? 0
        comfortBps = o.int("comfort_bps") ?? 0
        durabilityPct = o.double("durability") ?? 0
        equipped = o.bool("equipped") ?? false
        origin = o.string("origin") ?? ""
        chainState = o.string("chain_state") ?? "APP"
        status = o.string("status") ?? "OWNED"
        mintNumber = o.int64("mint_number") ?? 0
        modelId = o.int("model_id")
        kmRun = o.double("km_run") ?? 0
        lockKm = o.double("lock_km") ?? 0
        durabilityNow = o.int("durability_now") ?? 0
        durabilityMax = o.int("durability_max") ?? 0
        pointsTotal = o.int("points_total") ?? 0
        pointsFree = o.int("points_free") ?? 0
        pointsEfficiency = o.int("points_efficiency") ?? 0
        pointsComfort = o.int("points_comfort") ?? 0
        pointsDurability = o.int("points_durability") ?? 0
        pointsRespec = o.bool("points_respec") ?? false
        repairCostPerUnit = o.double("repair_cost_per_unit") ?? 0
    }

    /// 고칠 내구도
    var missingDurability: Int { max(0, durabilityMax - durabilityNow) }

    /// 한 켤레 가득 고치는 값 — 서버 `repair_core` 와 같은 반올림(소수 넷째 자리). 서버에 보내 맞대어 보는 견적이다
    var fullRepairCost: Double {
        (Double(missingDurability) * repairCostPerUnit * 10_000).rounded() / 10_000
    }

    /// 가득에서 남은 분(1분마다 5)
    var minutesLeft: Int { max(0, durabilityNow) / 5 }
    var minutesFull: Int { max(0, durabilityMax) / 5 }

    /// 화면에 보이는 남은 비율(0 ~ 100)
    var durabilityPercent: Int {
        if durabilityMax > 0 { return Int((Double(durabilityNow) * 100 / Double(durabilityMax)).rounded(.down)) }
        return Int(durabilityPct.rounded(.down))
    }

    /// 효율 지수(100 = 기준) — 안드로이드 `ShoeStatsV4` 와 같은 식
    var efficiencyIndex: Int { 100 + efficiencyBps / 100 }

    /// 착화감 지수 — 100 ÷ (1 − 절약 비율)
    var comfortIndex: Int {
        let saving = min(0.95, max(0, Double(comfortBps) / 10_000))
        return Int((100 / (1 - saving)).rounded())
    }

    /// 포인트가 있는 신발(예전 · 체인에서 들여온 신발은 없다)
    var hasPoints: Bool { origin != "IMPORT" && origin != "MINT" }

    var atMaxLevel: Bool { level >= maxLevel }

    /// 앱 안에 있고 내 것 — 신기 · 수리 · 강화를 할 수 있는 신발
    var inApp: Bool { status == "OWNED" && chainState == "APP" }
}

/// 신발 그림 · 이름 — 새 도감(model_id)이면 그 모델, 아니면 예전 도감(속성 × 변형, 0066 뒤의 'NONE' 은 불 그림 · 이름).
/// 안드로이드 `ShoeCatalogRes.shoeModelImageRes` · `SneakerDesigns.indexOf` · `variantNameRes` 와 같은 번호.
enum ShoeArt {
    /// 앱에 그림이 있는 새 도감 번호(1101 ~ 1120 · 1201 ~ 1220 · 1301 ~ 1330)
    static func knownModel(_ id: Int) -> Bool {
        (1101...1120).contains(id) || (1201...1220).contains(id) || (1301...1330).contains(id)
    }

    /// 예전 도감의 속성 안 번호(1 ~ 13) — 레드라인 · 피니시는 레전더리 칸
    static func legacyIndex(rarity: ShoeRarity, variant: Int) -> Int {
        let v = min(max(variant, 0), rarity.legacyVariantCount - 1)
        switch rarity {
        case .legendary, .redline, .finish: return 1 + min(v, 1)
        case .epic: return 3 + v
        case .rare: return 6 + v
        case .common: return 10 + v
        }
    }

    static func legacyFaction(_ faction: String) -> String {
        switch faction.uppercased() {
        case "WATER": return "water"
        case "LIGHTNING": return "lightning"
        case "WIND": return "wind"
        default: return "fire"
        }
    }

    /// 그림 파일 이름(확장자 없이). 앱에는 불 속성 그림만 담았다 — 0066 뒤 새 신발은 모두 'NONE'(불 그림)이다
    static func imageName(modelId: Int?, rarity: ShoeRarity, variant: Int) -> String {
        if let modelId, knownModel(modelId) { return "shoe_\(modelId)" }
        return String(format: "sneaker_fire_%02d", legacyIndex(rarity: rarity, variant: variant))
    }

    /// 이름 문자열 키 — 모르는 새 모델이면 nil(화면은 "신발 모델 N")
    static func nameKey(modelId: Int?, faction: String, rarity: ShoeRarity, variant: Int) -> String? {
        if let modelId {
            return knownModel(modelId) ? "shoe_\(modelId)" : nil
        }
        return String(format: "nft_%@_%02d", legacyFaction(faction), legacyIndex(rarity: rarity, variant: variant))
    }
}

/// 내가 붙인 신발 이름(이 폰에만 — 안드로이드 `ShoeNickname`, 키 `shoe_nicknames` 와 같은 모양)
enum ShoeNickname {
    static let maxLength = 20

    /// 앞뒤 공백 · 줄바꿈을 지우고 상한까지. 비면 nil(원래 이름)
    static func clean(_ name: String?) -> String? {
        var one = (name ?? "").replacingOccurrences(of: "[\\r\\n\\t]+", with: " ", options: .regularExpression)
        one = one.trimmingCharacters(in: .whitespaces)
        one = one.replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
        if one.isEmpty { return nil }
        let cut = String(String.UnicodeScalarView(one.unicodeScalars.prefix(maxLength)))
        let trimmed = cut.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func encode(_ rows: [Int64: String]) -> String {
        rows.keys.sorted().compactMap { key in rows[key].map { "\(key)\t\($0)" } }.joined(separator: "\n")
    }

    static func decode(_ raw: String?) -> [Int64: String] {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [:] }
        var out: [Int64: String] = [:]
        for line in raw.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let tab = line.firstIndex(of: "\t"), tab != line.startIndex,
                  let id = Int64(line[line.startIndex..<tab]),
                  let name = clean(String(line[line.index(after: tab)...])) else { continue }
            out[id] = name
        }
        return out
    }
}

/// 지금 경제(`my_economy`) — 잔고 · 에너지 · 신은 신발
struct EconomyState: Equatable, Sendable {
    let balance: Double
    let energyMax: Double
    let energyLeft: Double
    let equippedId: Int64?

    init?(_ o: JSONObject) {
        guard let balance = o.double("balance") else { return nil }
        self.balance = balance
        energyMax = o.double("energy_max") ?? 0
        energyLeft = o.double("energy_left") ?? 0
        equippedId = o.int64("equipped_id")
    }
}

/// 수리(`sneaker_repair_v2`, 0116)의 답
struct RepairResult: Equatable, Sendable {
    let ok: Bool
    /// QUOTE_CHANGED — 화면이 보인 값과 서버 값이 달라 고치지 않았다
    let code: String?
    let durability: Double?
    let units: Int?
    let cost: Double?
    let free: Bool
    let balance: Double?

    init?(_ o: JSONObject) {
        guard o.has("ok") else { return nil }
        ok = o.bool("ok") ?? false
        code = o.string("code")
        durability = o.double("durability")
        units = o.int("units")
        cost = o.double("cost")
        free = o.bool("free") ?? false
        balance = o.double("balance")
    }
}

/// 수리 규칙 중 화면이 쓰는 것(`shoe_rules_v4` — 무료 수리 간격 · 지금 남았나)
struct RepairRule: Equatable, Sendable {
    let freeHours: Int?
    let freeReady: Bool
    let freeNextMs: Int64?

    init(_ o: JSONObject) {
        freeHours = o.int("free_repair_hours")
        freeReady = o.bool("free_repair_ready") ?? false
        freeNextMs = o.millis("free_repair_next")
    }
}

/// 5판(0130 `my_sneakers_v5`) 중 화면이 쓰는 칸 — 규칙이 "V5" 일 때만 쓴다
struct StatV5Snapshot: Equatable, Sendable {
    struct Shoe: Equatable, Sendable {
        let luck: Double
        let pointsLuck: Int
        let comfortPct: Double
        let damaged: Bool
    }

    let rule: String
    let shoes: [Int64: Shoe]

    var on: Bool { rule == "V5" }

    init(rule: String, shoes: [Int64: Shoe]) {
        self.rule = rule
        self.shoes = shoes
    }

    init?(_ o: JSONObject) {
        guard o.has("rule") || o.has("shoes") else { return nil }
        rule = o.string("rule") ?? "V4"
        var map: [Int64: Shoe] = [:]
        for row in o.objects("shoes") {
            guard let id = row.int64("id") else { continue }
            map[id] = Shoe(luck: row.double("luck") ?? 0, pointsLuck: row.int("points_luck") ?? 0,
                           comfortPct: row.double("comfort_pct") ?? 0, damaged: row.bool("damaged") ?? false)
        }
        shoes = map
    }

    func shoe(_ id: Int64) -> Shoe? { on ? shoes[id] : nil }
}

/// 포인트 미리보기(0119 `sneaker_points_preview`) — 어림값. 화면은 "약"을 붙인다
struct PointsPreview: Equatable, Sendable {
    struct Split: Equatable, Sendable {
        let efficiency: Int
        let comfort: Int
        let durability: Int
        var sum: Int { efficiency + comfort + durability }
    }

    let mine: Bool?
    let runs: Int
    let avgMin: Int?
    let total: Int?
    let perEfficiency: Double?
    let perComfort: Double?
    let perDurability: Double?
    let comfortCapped: Bool
    /// 남은 포인트를 나누는 추천(더할 양)
    let recommend: Split?
    /// 다시 나눌 수 있을 때 — 처음부터 나눈 값(절대값)
    let recommendAll: Split?
    let now: Split?

    init?(_ o: JSONObject) {
        guard o.bool("ok") == true else { return nil }
        let basis = o.object("basis")
        switch basis?.string("source") {
        case "MINE": mine = true
        case "DEFAULT": mine = false
        default: mine = nil
        }
        runs = max(0, basis?.int("runs") ?? 0)
        avgMin = basis?.int("avg_min").flatMap { $0 > 0 ? $0 : nil }
        total = o.int("total")
        let per = o.object("per_point")
        perEfficiency = per?.double("efficiency").map { max(0, $0) }
        perComfort = per?.double("comfort").map { max(0, $0) }
        perDurability = per?.double("durability").map { max(0, $0) }
        comfortCapped = o.bool("comfort_capped") ?? false
        recommend = o.object("recommend").flatMap(PointsPreview.split)
        recommendAll = o.object("recommend_all").flatMap(PointsPreview.split)
        now = o.object("now").flatMap(PointsPreview.split)
    }

    private static func split(_ o: JSONObject) -> Split? {
        guard let e = o.int("efficiency"), let c = o.int("comfort"), let d = o.int("durability") else { return nil }
        return Split(efficiency: max(0, e), comfort: max(0, c), durability: max(0, d))
    }

    /// 폰이 본 신발과 서버가 본 값이 같은가 — 다르면 추천을 쓰지 않는다
    func matches(_ shoe: ServerSneaker) -> Bool {
        (total == nil || total == shoe.pointsTotal) &&
            (now == nil || (now?.efficiency == shoe.pointsEfficiency && now?.comfort == shoe.pointsComfort && now?.durability == shoe.pointsDurability))
    }
}

/// 포인트 나누기 규칙(안드로이드 `ShoePointsSheet` — 늘리기만, 다시 나누기가 남은 신발만 줄일 수 있다)
struct PointsDraft: Equatable, Sendable {
    var efficiency: Int
    var comfort: Int
    var durability: Int
    var luck: Int

    init(efficiency: Int, comfort: Int, durability: Int, luck: Int) {
        self.efficiency = efficiency
        self.comfort = comfort
        self.durability = durability
        self.luck = luck
    }

    init(shoe: ServerSneaker, luck: Int) {
        self.init(efficiency: shoe.pointsEfficiency, comfort: shoe.pointsComfort, durability: shoe.pointsDurability, luck: luck)
    }

    var sum: Int { efficiency + comfort + durability + luck }

    /// 나눌 수 있는 합 — 이미 나눈 것 + 남은 포인트(서버 값)
    static func capacity(_ shoe: ServerSneaker, luck: Int) -> Int {
        shoe.pointsEfficiency + shoe.pointsComfort + shoe.pointsDurability + max(0, luck) + max(0, shoe.pointsFree)
    }

    /// 이 값으로 줄일 수 있는가(다시 나누기가 없으면 처음 값 아래로 못 간다)
    static func floor(_ shoe: ServerSneaker, luck: Int) -> PointsDraft {
        shoe.pointsRespec ? PointsDraft(efficiency: 0, comfort: 0, durability: 0, luck: 0) : PointsDraft(shoe: shoe, luck: luck)
    }
}
