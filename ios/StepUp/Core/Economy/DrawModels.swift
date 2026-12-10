import Foundation

/// 뽑기 종류 — 무료 · 상급(안드로이드 `DrawKind`)
enum DrawKind: String, Codable, Sendable, CaseIterable {
    case free = "FREE"
    case premium = "PREMIUM"

    /// 서버 신발의 출처(0023 draw_create)
    var origin: String { self == .free ? "FREE_DRAW" : "BONUS_DRAW" }
}

/// 뽑기 현황(`draw_status_v2`, 0112 · 0137) — 모두 남은 수. 수를 주고 줄이는 것은 서버다.
///
/// 스토어 판(안드로이드 `WEB3 = false`)과 같게 상급은 선물(GIFT — `reward_left`)만 본다. 0137 부터 지갑 보상도 선물로 들어온다.
struct DrawStatus: Equatable, Sendable {
    var dailyLeft: Int
    var dailyTotal: Int
    var signupLeft: Int
    var giftLeft: Int
    var runLeft: Int
    var rewardLeft: Int
    /// 오늘 러닝으로 받은 상급 기회 수(날마다 0 부터 — 0137 부터 선물로 들어간다)
    var runToday: Int
    var walletLinked: Bool
    /// 처음 준 가입 선물 수(0 이면 가입 선물이 없던 예전 계정 — 무료 기회 시트에 그 줄을 두지 않는다)
    var signupGranted: Int = 0
    /// 지갑 주소를 처음 연결하면 받을 선물 상급 뽑기 수(서버 `gift_on_link` — 연결한 적이 있으면 0). 0137 부터 선물(GIFT)로 들어와 이 앱도 쓴다
    var giftOnLink: Int = 0

    init(dailyLeft: Int = 0, dailyTotal: Int = 0, signupLeft: Int = 0, giftLeft: Int = 0, runLeft: Int = 0, rewardLeft: Int = 0,
         runToday: Int = 0, walletLinked: Bool = false, signupGranted: Int = 0, giftOnLink: Int = 0) {
        self.signupGranted = signupGranted
        self.giftOnLink = giftOnLink
        self.dailyLeft = dailyLeft
        self.dailyTotal = dailyTotal
        self.signupLeft = signupLeft
        self.giftLeft = giftLeft
        self.runLeft = runLeft
        self.rewardLeft = rewardLeft
        self.runToday = runToday
        self.walletLinked = walletLinked
    }

    init(_ o: JSONObject) {
        dailyLeft = o.int("daily_left") ?? 0
        dailyTotal = o.int("daily_total") ?? 0
        signupLeft = o.int("signup_left") ?? 0
        giftLeft = o.int("gift_left") ?? 0
        runLeft = o.int("run_left") ?? 0
        rewardLeft = o.int("reward_left") ?? 0
        runToday = o.int("run_today") ?? 0
        walletLinked = o.bool("wallet_linked") ?? false
        signupGranted = o.int("signup_granted") ?? 0
        giftOnLink = o.int("gift_on_link") ?? 0
    }

    /// 러닝으로 늘어난 상급 기회 — 같은 계정에서 마지막으로 본 오늘 지급 수보다 늘었을 때만(처음 보는 수는 알리지 않는다). 안드로이드 `runChancesAdded`
    static func runChancesAdded(seen: Int?, now: DrawStatus) -> Int {
        guard let seen, now.walletLinked else { return 0 }
        return max(0, now.runToday - seen)
    }

    /// 기억한 수를 오늘 기준으로 — 기억이 없으면 nil, 다른 날 본 수면 0, 날짜 없이 적힌 기억은 그대로. 안드로이드 `seenOn`
    static func seenOn(count: Int?, day: String?, today: String) -> Int? {
        guard let count else { return nil }
        if day == nil || day == today { return count }
        return 0
    }

    var freeLeft: Int { max(0, dailyLeft) + max(0, signupLeft) }

    /// 남은 상급 전부(서버가 어느 것을 쓰든 하나) — 결과 확인이 이 수로 가른다
    var premiumLeft: Int { max(0, giftLeft) + max(0, runLeft) + max(0, rewardLeft) }

    /// 판정용 남은 수
    func left(_ kind: DrawKind) -> Int { kind == .free ? freeLeft : premiumLeft }

    /// 화면에 보이는 남은 수 — 상급은 선물만(스토어 판)
    func shownLeft(_ kind: DrawKind) -> Int { kind == .free ? freeLeft : max(0, rewardLeft) }

    /// 지금 한 번 뽑을 수 있는가 — 상급은 선물이 있을 때만(지갑 혜택은 스토어 판에 없다)
    func canDraw(_ kind: DrawKind) -> Bool { kind == .free ? freeLeft > 0 : rewardLeft > 0 }
}

/// 상급 뽑기 칸은 늘 보인다(안드로이드 블록체인 판 `premiumPanelShown` 처럼 — 기회가 0 이어도 무대 탭 · 기회 받는 방법 · 기회 내역에).
/// 기회가 있을 때만 보이면 새 계정은 지갑 주소를 처음 연결한 순간 칸이 생겨 "지갑이 상급 뽑기를 연다"로 읽힌다(2026-12-10 사용자 "상급뽑기가 있어야함").
enum DrawPanels {
    static let premiumShown = true
}

/// 등급별 확률(`draw_odds`, 0077 — 뽑기가 실제로 쓰는 표, 천분율)
struct DrawOdds: Equatable, Sendable {
    let free: [(ShoeRarity, Int)]
    let premium: [(ShoeRarity, Int)]

    static func == (lhs: DrawOdds, rhs: DrawOdds) -> Bool {
        lhs.free.map { "\($0.0.rawValue):\($0.1)" } == rhs.free.map { "\($0.0.rawValue):\($0.1)" } &&
            lhs.premium.map { "\($0.0.rawValue):\($0.1)" } == rhs.premium.map { "\($0.0.rawValue):\($0.1)" }
    }

    init?(_ o: JSONObject) {
        let pools = o.has("pools") ? o.objects("pools") : (o.object("draw_odds")?.objects("pools") ?? [])
        func pool(_ name: String) -> [(ShoeRarity, Int)] {
            guard let row = pools.first(where: { $0.string("pool") == name }) else { return [] }
            return row.objects("odds").compactMap { odd in
                guard let id = odd.string("rarity"), let rarity = ShoeRarity(rawValue: id),
                      let permille = odd.int("permille"), permille > 0 else { return nil }
                return (rarity, permille)
            }
        }
        self.free = pool("FREE")
        self.premium = pool("PREMIUM")
        if self.free.isEmpty { return nil }
    }

    /// 천분율 → "79" · "2.5" · "0.5"
    static func percent(_ permille: Int) -> String {
        permille % 10 == 0 ? String(permille / 10) : "\(permille / 10).\(permille % 10)"
    }
}

/// 결과를 아직 모르는 뽑기 요청 — 보내기 **전에** 적고, 결과를 확인하면 지운다(안드로이드 `PendingDraw` · `DrawMemory`)
struct PendingDraw: Codable, Equatable, Sendable {
    var kind: DrawKind
    /// 보내기 직전 서버의 내 신발 중 가장 큰 번호
    var newestBefore: Int64
    /// 보내기 직전 그 종류의 남은 수
    var leftBefore: Int
    var startedAt: Int64
    var account: String?
    /// 서버가 새 신발 번호를 돌려줬다(뽑기는 확정) — 목록만 못 받았다
    var shoeId: Int64?
}

/// 결과를 모르는 요청을 확인한 결말
enum DrawCheck: Equatable {
    case found(Int64)
    /// 시작되지 않았다 — 새 신발이 없고 수도 줄지 않았다(기회를 쓰지 않았다)
    case notStarted
    /// 아직 모른다
    case unknown
    /// 번호를 받았는데 목록에 없다(이미 재료로 태움) — 표시만 지운다
    case gone
}

enum DrawRules {
    /// 하루 넘은 요청은 이어 확인하지 않는다(안드로이드 MAX_PENDING_AGE)
    static let maxPendingAgeMs: Int64 = 24 * 60 * 60 * 1000

    /// 다시 읽은 서버 목록(`shoes`)과 현황으로 가른다 — 안드로이드 `judgePending`
    static func judge(_ pending: PendingDraw, shoes: [ServerSneaker], status: DrawStatus?) -> DrawCheck {
        let hit: ServerSneaker?
        if let id = pending.shoeId {
            hit = shoes.first { $0.id == id }
        } else {
            hit = shoes.filter { $0.id > pending.newestBefore && $0.origin == pending.kind.origin }.max { $0.id < $1.id }
        }
        if let hit { return .found(hit.id) }
        if pending.shoeId != nil { return .gone }
        guard let status else { return .unknown }
        if status.left(pending.kind) < pending.leftBefore { return .unknown }
        return .notStarted
    }
}

/// 뽑기를 시작하지 못한 까닭(스토어 판 — 지갑 · 발행 까닭은 "남은 상급 뽑기가 없어요")
enum DrawStop: Equatable, Sendable {
    case network, noFree, noPremium, signIn, other

    static func of(rejection reason: String) -> DrawStop {
        if reason.contains("무료 뽑기가 남아 있지") { return .noFree }
        if reason.contains("상급 뽑기가 남아 있지") || reason.contains("먼저 지갑을 연결") ||
            reason.contains("발행 한도") || reason.contains("체인 작업을 잠시 멈췄") { return .noPremium }
        return .other
    }

    var textKey: String {
        switch self {
        case .network: return "dv2_stop_network"
        case .noFree: return "dv2_stop_no_free"
        case .noPremium: return "dv2_stop_no_premium"
        case .signIn: return "dv2_stop_sign_in"
        case .other: return "dv2_stop_other"
        }
    }

    var retryable: Bool { self == .network || self == .other }
}

/// 상자 현황(`box_status`, 0116 · 0123) — 받는 곳 · 사기
struct BoxStatus: Equatable, Sendable {
    struct RunBox: Equatable, Sendable {
        let steps: Int
        let got: Bool
    }

    let dailyFree: Int
    let stepsToday: Int
    let runBoxes: [RunBox]
    let stepsWeek: Int
    let weekTarget: Int
    let weekGot: Bool
    let streakDays: Int
    let levelsGot: [Int]
    let normalPrice: Double
    let normalLimit: Int
    let normalBought: Int
    let premiumPrice: Double
    let premiumLimit: Int
    let premiumBought: Int
    let freeLeft: Int
    let giftLeft: Int
    let balance: Double
    /// 최근 받은 것(서버 box_status 의 recent — 3일)
    var recent: [RecentReward] = []

    init?(_ o: JSONObject) {
        guard o.has("balance") || o.has("normal_price") else { return nil }
        dailyFree = o.int("daily_free") ?? 0
        stepsToday = o.int("reward_steps_today") ?? (o.int("steps_today") ?? 0)
        runBoxes = o.objects("run_boxes").compactMap { row in
            row.int("steps").map { RunBox(steps: $0, got: row.bool("got") ?? false) }
        }
        stepsWeek = o.int("steps_week") ?? 0
        weekTarget = o.int("week_target") ?? 0
        weekGot = o.bool("week_got") ?? false
        streakDays = o.int("streak_days") ?? 0
        levelsGot = o.ints("levels_got")
        normalPrice = o.double("normal_price") ?? 0
        normalLimit = o.int("normal_limit") ?? 0
        normalBought = o.int("normal_bought") ?? 0
        premiumPrice = o.double("premium_price") ?? 0
        premiumLimit = o.int("premium_limit") ?? 0
        premiumBought = o.int("premium_bought") ?? 0
        freeLeft = o.int("free_left") ?? 0
        giftLeft = o.int("gift_left") ?? 0
        balance = o.double("balance") ?? 0
        recent = o.objects("recent").compactMap { row in
            guard let kind = RecentReward.Kind(rawValue: row.string("kind") ?? "") else { return nil }
            return RecentReward(day: row.string("day").map { String($0.prefix(10)) }, kind: kind, atMs: row.millis("at"))
        }
    }

    enum Kind: String, Sendable {
        case normal = "NORMAL"
        case premium = "PREMIUM"
    }

    enum Block: Equatable, Sendable {
        case notSelling, limit, balance
    }

    func price(_ kind: Kind) -> Double { kind == .normal ? normalPrice : premiumPrice }

    /// 지금 살 수 없는 까닭(없으면 nil) — 서버가 다시 확인한다
    func block(_ kind: Kind) -> Block? {
        let price = price(kind)
        let limit = kind == .normal ? normalLimit : premiumLimit
        let bought = kind == .normal ? normalBought : premiumBought
        if price <= 0 || limit <= 0 { return .notSelling }
        if bought >= limit { return .limit }
        if balance < price { return .balance }
        return nil
    }
}

/// 최근에 받은 것 하나(안드로이드 `RecentReward`) — 그날(한국 날짜) · 종류 · 받은 시각
struct RecentReward: Equatable, Sendable {
    enum Kind: String, Sendable {
        case runBox = "RUN_BOX", weekBox = "WEEK_BOX", streakBox = "STREAK_BOX", levelBox = "LEVEL_BOX", goal = "GOAL"

        /// 어느 종류의 기회인가 — 러닝 상자는 무료 뽑기, 한 주 · 연속 · 신발 레벨은 상급
        var drawKind: DrawKind? {
            switch self {
            case .runBox: .free
            case .weekBox, .streakBox, .levelBox: .premium
            case .goal: nil
            }
        }
    }

    let day: String?
    let kind: Kind
    let atMs: Int64?
}
