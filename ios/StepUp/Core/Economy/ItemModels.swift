import Foundation

/// 아이템(서버 0106 `economy.item_kinds`) — 효과 값은 서버(`items_me` 의 value), 이름 · 그림은 앱. 모르는 종류는 보이지 않는다.
/// 안드로이드 `ItemKind` 와 같은 다섯.
enum ItemKind: String, CaseIterable, Codable, Sendable {
    /// 러닝 부스터 — 고른 러닝 1회 적립 × value
    case runBooster = "RUN_BOOSTER"
    /// 보상 2배권 — 고른 러닝 1회 적립 × value
    case rewardDouble = "REWARD_DOUBLE"
    /// 에너지 드링크 — 고른 러닝 1회 에너지를 value 만큼만
    case energyDrink = "ENERGY_DRINK"
    /// 내구도 초기화권 — 바로 쓴다
    case durabilityReset = "DURABILITY_RESET"
    /// 하루 할당량 초기화권 — 바로 쓴다
    case energyReset = "ENERGY_RESET"

    /// 같은 묶음은 한 러닝에 하나(서버 `run_items_use` 도 거절)
    var group: String {
        switch self {
        case .runBooster, .rewardDouble: return "REWARD"
        case .energyDrink: return "ENERGY"
        case .durabilityReset: return "DURABILITY"
        case .energyReset: return "DAILY"
        }
    }

    /// 출발 전에 고르는 아이템인가(아니면 바로 쓴다)
    var runPick: Bool { group == "REWARD" || group == "ENERGY" }

    var nameKey: String {
        switch self {
        case .runBooster: return "item_name_run_booster"
        case .rewardDouble: return "item_name_reward_double"
        case .energyDrink: return "item_name_energy_drink"
        case .durabilityReset: return "item_name_durability_reset"
        case .energyReset: return "item_name_energy_reset"
        }
    }

    /// 그림 파일(안드로이드 drawable-nodpi/item_*.webp)
    var imageName: String { "item_" + rawValue.lowercased() }
}

/// 가방 한 줄
struct BagItem: Equatable, Sendable {
    let kind: ItemKind
    let value: Double?
    let qty: Int
}

/// 지금 켜진 보상 이벤트
struct RewardEvent: Equatable, Sendable {
    let title: String
    let mult: Double
    let endsAtMs: Int64
}

/// 내 가방(`items_me`)
struct Bag: Equatable, Sendable {
    var items: [BagItem]
    var event: RewardEvent?
    var boostUntilMs: Int64?

    init(items: [BagItem], event: RewardEvent? = nil, boostUntilMs: Int64? = nil) {
        self.items = items
        self.event = event
        self.boostUntilMs = boostUntilMs
    }

    init?(_ o: JSONObject) {
        guard o.has("items") else { return nil }
        items = o.objects("items").compactMap { row in
            guard let kind = row.string("kind").flatMap(ItemKind.init(rawValue:)) else { return nil }
            return BagItem(kind: kind, value: row.double("value"), qty: max(0, row.int("qty") ?? 0))
        }
        if let e = o.object("event"), let ends = e.millis("ends_at") {
            event = RewardEvent(title: e.string("title") ?? "", mult: e.double("mult") ?? 1, endsAtMs: ends)
        } else {
            event = nil
        }
        boostUntilMs = o.millis("boost_until")
    }

    var total: Int { items.reduce(0) { $0 + $1.qty } }

    func qty(_ kind: ItemKind) -> Int { items.first { $0.kind == kind }?.qty ?? 0 }

    func value(_ kind: ItemKind) -> Double? { items.first { $0.kind == kind }?.value }

    /// 아이템 없이도 지금 켜진 적립 배수 — 보상 이벤트 · 24시간 부스터 중 큰 것
    func activeRewardMult(now: Int64) -> Double {
        let event = (self.event?.endsAtMs ?? 0) > now ? (self.event?.mult ?? 1) : 1
        let boost = (boostUntilMs ?? 0) > now ? RunItemPicks.boosterMult : 1
        return max(1, event, boost)
    }

    func with(_ kind: ItemKind, qty: Int) -> Bag {
        var copy = self
        copy.items = items.map { $0.kind == kind ? BagItem(kind: $0.kind, value: $0.value, qty: max(0, qty)) : $0 }
        return copy
    }
}

/// 출발 전 고르기 규칙(안드로이드 `RunItemPicks` 와 같다)
enum RunItemPicks {
    /// 24시간 부스터의 적립 배수(서버 `economy.run_reward_mult`)
    static let boosterMult = 2.0

    /// 같은 묶음은 하나 — 고른 것을 다시 누르면 빼고, 같은 묶음의 다른 것을 누르면 바꾼다
    static func toggle(_ picked: Set<ItemKind>, _ kind: ItemKind) -> Set<ItemKind> {
        guard kind.runPick else { return picked }
        if picked.contains(kind) { return picked.subtracting([kind]) }
        return picked.filter { $0.group != kind.group }.union([kind])
    }

    static func keepOwned(_ picked: Set<ItemKind>, bag: Bag?) -> Set<ItemKind> {
        guard let bag else { return picked }
        return picked.filter { bag.qty($0) > 0 }
    }

    /// 이미 켜진 배수가 이 아이템과 같거나 크면 써도 적립이 늘지 않는다 — 고르지 못하게
    static func covered(_ kind: ItemKind, bag: Bag?, now: Int64) -> Bool {
        guard let bag, kind.group == "REWARD" else { return false }
        return (bag.value(kind) ?? 1) <= bag.activeRewardMult(now: now)
    }

    static func keepUseful(_ picked: Set<ItemKind>, bag: Bag?, now: Int64) -> Set<ItemKind> {
        keepOwned(picked, bag: bag).filter { !covered($0, bag: bag, now: now) }
    }

    /// 이번 러닝의 적립 배수(아이템만)
    static func rewardMult(_ picked: Set<ItemKind>, bag: Bag?) -> Double {
        picked.filter { $0.group == "REWARD" }.map { bag?.value($0) ?? 1 }.max() ?? 1
    }

    /// 이번 러닝의 에너지 비율
    static func energyFactor(_ picked: Set<ItemKind>, bag: Bag?) -> Double {
        picked.filter { $0.group == "ENERGY" }.map { bag?.value($0) ?? 1 }.min() ?? 1
    }
}

/// 바로 쓰는 아이템의 거절 까닭 → 글 키(안드로이드 `BagScreen` 의 `bag_err_*`)
enum ItemUseError {
    static func key(_ reason: String) -> String {
        if reason.contains("이미 가득") { return "bag_err_full" }
        if reason.contains("쓴 에너지가 없") { return "bag_err_no_energy" }
        if reason.contains("신은 신발이 없") { return "bag_err_no_shoe" }
        if reason.contains("아이템이 없") { return "bag_err_none" }
        return "bag_err_generic"
    }
}
