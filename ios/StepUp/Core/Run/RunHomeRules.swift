import Foundation

// 러닝 홈 · 출발 전 점검 · 달리는 중의 순수 규칙 — 안드로이드 도메인을 같은 값으로 옮겼다(단위 검사 RunHomeRulesTests).
// 값은 모두 서버가 준 것을 그린다: 앱은 레벨 · 상자 · 받았는지를 스스로 정하지 않는다.

/// 서버 JSON 의 칸 읽기 — 숫자가 글자로 와도 읽는다(PostgREST numeric)
enum RunJSON {
    static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func double(_ value: Any?) -> Double? {
        switch value {
        case let n as NSNumber:
            // JSON true/false 도 NSNumber 로 온다 — 숫자 칸으로 읽지 않는다
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return nil }
            return n.doubleValue.isFinite ? n.doubleValue : nil
        case let s as String:
            return Double(s.trimmingCharacters(in: .whitespaces)).flatMap { $0.isFinite ? $0 : nil }
        default:
            return nil
        }
    }

    static func int(_ value: Any?) -> Int? {
        double(value).flatMap { abs($0) < 9e15 ? Int($0) : nil }
    }

    static func int64(_ value: Any?) -> Int64? {
        double(value).flatMap { abs($0) < 9e15 ? Int64($0) : nil }
    }

    static func bool(_ value: Any?) -> Bool? {
        switch value {
        case let n as NSNumber where CFGetTypeID(n) == CFBooleanGetTypeID(): return n.boolValue
        case let s as String: return s == "true" ? true : (s == "false" ? false : nil)
        default: return nil
        }
    }

    static func string(_ value: Any?) -> String? {
        value as? String
    }
}

/// 서버의 하루 — 한국 날짜(economy.game_day)
enum RunGameDay {
    static let zone = TimeZone(identifier: "Asia/Seoul") ?? TimeZone(secondsFromGMT: 9 * 3600) ?? .current

    /// epoch ms → "2026-12-02"
    static func of(_ ms: Int64) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
        return String(format: "%04d-%02d-%02d", parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }
}

// MARK: - 러너 레벨(0121 runner_me)

/// 러너 레벨 — 안드로이드 `RunnerLevel.parse` 와 같은 규칙(빠진 칸은 계약대로 채운다)
struct RunRunnerLevel: Equatable, Sendable {
    var enabled: Bool
    var level: Int
    var maxLevel: Int
    var steps: Int64
    var levelFrom: Int64
    var nextAt: Int64?
    var toNext: Int64?
    var energyMax: Double?
    /// 지금 하루 에너지(분)
    var energyMinutes: Int?

    static let defaultMaxLevel = 30
    static let defaultLevelSteps: Int64 = 10_000

    var isMax: Bool { level >= maxLevel || nextAt == nil }

    var progress: Double {
        if isMax { return 1 }
        guard let next = nextAt else { return 1 }
        let span = next - levelFrom
        guard span > 0 else { return 0 }
        return min(1, max(0, Double(steps - levelFrom) / Double(span)))
    }

    var stepsToNext: Int64? {
        if isMax { return nil }
        let left = toNext ?? nextAt.map { $0 - steps }
        return left.map { max(0, $0) }
    }

    static func parse(_ data: Data) -> RunRunnerLevel? {
        guard let o = RunJSON.object(data) else { return nil }
        let maxLevel = RunJSON.int(o["max_level"]).flatMap { $0 >= 1 ? $0 : nil } ?? defaultMaxLevel
        let levelSteps = RunJSON.int64(o["level_steps"]).flatMap { $0 > 0 ? $0 : nil } ?? defaultLevelSteps
        let stepsRaw = RunJSON.int64(o["steps"]).map { max(0, $0) }
        guard let rawLevel = RunJSON.int(o["level"]) ?? stepsRaw.map({ Int(1 + $0 / levelSteps) }) else { return nil }
        let level = min(max(rawLevel, 1), maxLevel)
        let levelFrom = RunJSON.int64(o["level_from"]).map { max(0, $0) } ?? Int64(level - 1) * levelSteps
        let steps = stepsRaw ?? levelFrom
        // 만렙이면 서버가 null 을 보낸다 — 칸이 아예 없을 때만 규칙대로 채운다
        let nextAt: Int64? = o.keys.contains("next_at") ? RunJSON.int64(o["next_at"])
            : (level < maxLevel ? Int64(level) * levelSteps : nil)
        let toNext: Int64? = o.keys.contains("to_next") ? RunJSON.int64(o["to_next"]).map { max(0, $0) }
            : nextAt.map { max(0, $0 - steps) }
        return RunRunnerLevel(
            enabled: RunJSON.bool(o["enabled"]) ?? true,
            level: level,
            maxLevel: maxLevel,
            steps: steps,
            levelFrom: levelFrom,
            nextAt: nextAt,
            toNext: toNext,
            energyMax: RunJSON.double(o["energy_max"]).flatMap { $0 >= 0 ? $0 : nil },
            energyMinutes: RunJSON.int(o["energy_minutes"]).flatMap { $0 >= 0 ? $0 : nil }
        )
    }
}

// MARK: - 오늘의 보상(0118 box_status)

struct RunDailyRewards: Equatable, Sendable {
    enum TickKind: String, Sendable { case box = "BOX", goal = "GOAL" }

    struct Tick: Equatable, Sendable {
        var steps: Int
        var kind: TickKind
        var got: Bool
    }

    static let ruleRewardSteps = "REWARD_STEPS"
    static let ruleOld = "OLD"

    var rule: String?
    /// 이 상태의 한국 날짜("yyyy-MM-dd")
    var day: String
    var rewardStepsToday: Int
    var goal: Int
    var goalNext: Int?
    var goalPaid: Double?
    var goalBonus: Double?
    var streak: Int?
    var ticks: [Tick]
    // 오늘의 활동 시트(안드로이드 `DailyRewards` 의 칸 그대로)
    var streakBest: Int? = nil
    var streakBoxIn: Int? = nil
    var stepsWeek: Int = 0
    var weekTarget: Int = 0
    var weekGot: Bool = false
    var surgeSteps: Int64? = nil
    var surgeTarget: Int64? = nil
    var surgeReward: Double? = nil
    var surgeClaimed: Bool = false

    /// 지금까지 이어진 목표 연속(오늘 받았으면 오늘까지, 아직이면 어제까지) — 오늘 상태가 아니면 nil
    func streakNow(today: String) -> Int? {
        guard isFor(today: today), let streak else { return nil }
        return goalPaid != nil ? streak : max(0, streak - 1)
    }

    func isFor(today: String) -> Bool { day == today }

    /// `box_status` 그대로 → 오늘의 보상. 0118 의 칸(reward_steps_today)이 없거나 되돌리기(OLD)면 nil — 화면은 막대를 두지 않는다
    static func parse(_ data: Data, fetchedAt: Int64) -> RunDailyRewards? {
        guard let o = RunJSON.object(data), let reward = RunJSON.int(o["reward_steps_today"]) else { return nil }
        if RunJSON.string(o["rule"]) == ruleOld { return nil }
        let day = RunJSON.string(o["day"]).map { String($0.prefix(10)) } ?? RunGameDay.of(fetchedAt)
        let goal = RunJSON.int(o["goal"]) ?? 0
        let goalPaid = RunJSON.double(o["goal_paid"])
        var ticks: [Tick]
        if let raw = o["ticks"] as? [Any] {
            ticks = raw.compactMap { item in
                guard let t = item as? [String: Any], let steps = RunJSON.int(t["steps"]),
                      let kind = RunJSON.string(t["kind"]).flatMap(TickKind.init(rawValue:)) else { return nil }
                return Tick(steps: steps, kind: kind, got: RunJSON.bool(t["got"]) ?? false)
            }
        } else {
            // 서버가 눈금을 보내지 않으면 — 러닝 상자 칸(run_boxes)과 목표 하나로
            ticks = ((o["run_boxes"] as? [Any]) ?? []).compactMap { item in
                guard let b = item as? [String: Any], let steps = RunJSON.int(b["steps"]) else { return nil }
                return Tick(steps: steps, kind: .box, got: RunJSON.bool(b["got"]) ?? false)
            }
            if goal > 0 { ticks.append(Tick(steps: goal, kind: .goal, got: goalPaid != nil)) }
        }
        return RunDailyRewards(
            rule: RunJSON.string(o["rule"]),
            day: day,
            rewardStepsToday: max(0, reward),
            goal: goal,
            goalNext: RunJSON.int(o["goal_next"]).flatMap { $0 > 0 ? $0 : nil },
            goalPaid: goalPaid,
            goalBonus: RunJSON.double(o["goal_bonus"]),
            streak: RunJSON.int(o["streak"]),
            ticks: ticks,
            streakBest: RunJSON.int(o["streak_best"]),
            streakBoxIn: RunJSON.int(o["streak_box_in"]),
            stepsWeek: RunJSON.int(o["steps_week"]) ?? 0,
            weekTarget: RunJSON.int(o["week_target"]) ?? 0,
            weekGot: RunJSON.bool(o["week_got"]) ?? false,
            surgeSteps: (o["surge"] as? [String: Any]).flatMap { RunJSON.int64($0["steps"]) },
            surgeTarget: (o["surge"] as? [String: Any]).flatMap { RunJSON.int64($0["target"]) },
            surgeReward: (o["surge"] as? [String: Any]).flatMap { RunJSON.double($0["reward"]) },
            surgeClaimed: (o["surge"] as? [String: Any]).flatMap { RunJSON.bool($0["claimed"]) } ?? false
        )
    }
}

/// 홈 막대 하나 — 안드로이드 `DailyRewardsBar.of`
struct RunDailyBar: Equatable, Sendable {
    struct Slot: Equatable, Sendable {
        var steps: Int
        var box: Bool
        var goal: Bool
        var got: Bool
        /// 막대 위 자리(0 ~ 1) — 구간마다 같은 너비
        var position: Double
    }

    struct Next: Equatable, Sendable {
        var stepsLeft: Int
        var box: Bool
        var goal: Bool
        var bonus: Double?
    }

    var known: Bool
    var rewardSteps: Int
    var goal: Int
    var slots: [Slot]
    var confirmedFraction: Double
    var pendingFraction: Double
    var pendingSteps: Int
    var next: Next?
    var allGot: Bool
    var waiting: Bool
    var goalPaid: Double?
    var streak: Int?
    /// 오늘 채우면 받을 목표 보너스(SUP, 연속 포함) — 눈금 글(안드로이드 `DailyBar.goalBonus`)
    var goalBonus: Double? = nil

    static func slots(_ ticks: [RunDailyRewards.Tick]) -> [Slot] {
        let grouped = Dictionary(grouping: ticks.filter { $0.steps > 0 }, by: \.steps)
        let keys = grouped.keys.sorted()
        return keys.enumerated().map { index, steps in
            let same = grouped[steps] ?? []
            return Slot(
                steps: steps,
                box: same.contains { $0.kind == .box },
                goal: same.contains { $0.kind == .goal },
                got: same.allSatisfy(\.got),
                position: Double(index + 1) / Double(keys.count)
            )
        }
    }

    /// 걸음 → 막대 몫. 눈금 사이는 곧게 잇는다. 눈금이 없으면 [goal] 까지 곧게
    static func fraction(_ steps: Int, slots: [Slot], goal: Int = 0) -> Double {
        if steps <= 0 { return 0 }
        if slots.isEmpty { return goal > 0 ? min(1, max(0, Double(steps) / Double(goal))) : 0 }
        var lowSteps = 0
        var lowPos = 0.0
        for slot in slots {
            if steps < slot.steps {
                let span = max(1, slot.steps - lowSteps)
                return lowPos + (slot.position - lowPos) * Double(steps - lowSteps) / Double(span)
            }
            lowSteps = slot.steps
            lowPos = slot.position
        }
        return 1
    }

    static func of(_ state: RunDailyRewards?, today: String, pendingSteps: Int) -> RunDailyBar {
        let known = state?.isFor(today: today) ?? false
        let ticks = known ? (state?.ticks ?? []) : (state?.ticks ?? []).map { var t = $0; t.got = false; return t }
        let slots = Self.slots(ticks)
        let goal = state?.goal ?? 0
        let reward = known ? (state?.rewardStepsToday ?? 0) : 0
        let pending = max(0, pendingSteps)
        let confirmed = known ? fraction(reward, slots: slots, goal: goal) : 0
        let withPending = known ? max(confirmed, fraction(reward + pending, slots: slots, goal: goal)) : 0
        let open = slots.filter { !$0.got }
        let next: Next? = known ? open.first(where: { $0.steps > reward }).map { slot in
            Next(stepsLeft: slot.steps - reward, box: slot.box, goal: slot.goal, bonus: slot.goal ? state?.goalBonus : nil)
        } : nil
        return RunDailyBar(
            known: known,
            rewardSteps: reward,
            goal: goal,
            slots: slots,
            confirmedFraction: confirmed,
            pendingFraction: withPending,
            pendingSteps: known ? pending : 0,
            next: next,
            allGot: known && !slots.isEmpty && open.isEmpty,
            waiting: known && open.contains { $0.steps <= reward },
            goalPaid: known ? state?.goalPaid : nil,
            streak: known ? state?.streak : nil,
            goalBonus: known ? state?.goalBonus : nil
        )
    }

    /// SUP 글자 — 소수 둘째 자리까지 내리고 끝의 0 은 뺀다(안드로이드 `supText` — 24 · 20.5 · 16.25)
    static func supText(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let ledger = (value * 10_000).rounded() / 10_000
        let down = (ledger * 100).rounded(.down) / 100
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.roundingMode = .down
        return formatter.string(from: NSNumber(value: down)) ?? String(format: "%.2f", down)
    }
}

/// 천 단위 쉼표 — 안드로이드 `"%,d".format`
enum RunGrouped {
    static func text(_ value: Int64) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    static func text(_ value: Int) -> String { text(Int64(value)) }
}

// MARK: - 신은 신발(my_sneakers)

/// 내 신발 한 켤레 — 러닝 홈 · 출발 전 점검 · 올리기에 쓰는 칸만(`my_sneakers`, 0116)
struct RunShoe: Equatable, Sendable, Decodable {
    var id: Int64
    var faction: String
    var rarity: String
    var level: Int
    var efficiencyBps: Int
    var comfortBps: Int
    /// 남은 비율(%)
    var durability: Double
    var equipped: Bool
    var modelId: Int?
    /// 남은 · 최대 내구도(1분마다 5 닳는다) — 예전 서버는 0
    var durabilityNow: Int
    var durabilityMax: Int

    enum CodingKeys: String, CodingKey {
        case id, faction, rarity, level, durability, equipped
        case efficiencyBps = "efficiency_bps"
        case comfortBps = "comfort_bps"
        case modelId = "model_id"
        case durabilityNow = "durability_now"
        case durabilityMax = "durability_max"
        case pointsEfficiency = "points_efficiency"
        case origin
    }

    /// 효율 포인트(0119 — 닳는 속도 · 에너지 배수에 쓴다) · 출처(IMPORT · MINT 는 포인트가 없다)
    var pointsEfficiency: Int = 0
    var origin: String = ""
    /// 이 신발이 닳는 속도 · 에너지를 쓰는 속도의 배수(서버 `economy.wear_mult` · `energy_mult`) — [RunShoeRules.apply] 가 채운다
    var wearMult: Double = 1
    var energyMult: Double = 1
    /// 포인트 없는 신발이 1분에 닳는 양(서버 stats.wear_per_minute)
    var baseWearPerMinute: Int = RunShoe.wearPerMinute

    init(id: Int64, faction: String = "NONE", rarity: String, level: Int, efficiencyBps: Int = 0, comfortBps: Int = 0,
         durability: Double, equipped: Bool = true, modelId: Int? = nil, durabilityNow: Int, durabilityMax: Int) {
        self.id = id
        self.faction = faction
        self.rarity = rarity
        self.level = level
        self.efficiencyBps = efficiencyBps
        self.comfortBps = comfortBps
        self.durability = durability
        self.equipped = equipped
        self.modelId = modelId
        self.durabilityNow = durabilityNow
        self.durabilityMax = durabilityMax
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        faction = (try? c.decode(String.self, forKey: .faction)) ?? "NONE"
        rarity = (try? c.decode(String.self, forKey: .rarity)) ?? "COMMON"
        level = (try? c.decode(Int.self, forKey: .level)) ?? 1
        efficiencyBps = (try? c.decode(Int.self, forKey: .efficiencyBps)) ?? 0
        comfortBps = (try? c.decode(Int.self, forKey: .comfortBps)) ?? 0
        durability = (try? c.decode(Double.self, forKey: .durability)) ?? 0
        equipped = (try? c.decode(Bool.self, forKey: .equipped)) ?? false
        modelId = try? c.decodeIfPresent(Int.self, forKey: .modelId)
        durabilityNow = (try? c.decode(Int.self, forKey: .durabilityNow)) ?? 0
        durabilityMax = (try? c.decode(Int.self, forKey: .durabilityMax)) ?? 0
        pointsEfficiency = (try? c.decode(Int.self, forKey: .pointsEfficiency)) ?? 0
        origin = (try? c.decode(String.self, forKey: .origin)) ?? ""
    }

    /// 포인트를 받을 수 있는 신발(안드로이드 `upgradable`)
    var upgradable: Bool { origin != "IMPORT" && origin != "MINT" }

    /// 내구도 [points] 로 달릴 수 있는 초(내려서) — 서버 정산과 같은 식: 내구도 × 60 ÷ 분당 닳음 ÷ 닳는 배수(안드로이드 `ShoeRules.lifeSecOf`)
    func lifeSec(_ points: Int) -> Int64 {
        let perMinute = Double(max(1, baseWearPerMinute)) * max(1e-9, wearMult)
        return Int64((Double(max(0, points)) * 60 / perMinute + 1e-6).rounded(.down))
    }

    /// 출발 때 내구도 미리보기(분당 닳음은 이 신발의 배수까지)
    var wear: RunShoeWear? {
        guard hasDurabilityMax else { return nil }
        return RunShoeWear(durabilityNow: durabilityNow, durabilityMax: durabilityMax,
                           wearPerMinute: Double(max(1, baseWearPerMinute)) * max(1e-9, wearMult))
    }

    /// 1분마다 닳는 내구도(서버 0064 · stats.wear_per_minute 의 기본값 — 효율 포인트 배수는 [wearMult])
    static let wearPerMinute = 5
    /// 내구도 1 로 달리는 초
    static let secondsPerPoint: Int64 = 12

    var hasDurabilityMax: Bool { durabilityMax > 0 }

    /// 남은 % (서버 값, 내려서)
    var percent: Int { min(100, max(0, Int(durability.rounded(.down)))) }

    /// 다 닳았다(서버 값)
    var wornOut: Bool { durability <= 0 }

    /// 남은 내구도로 가득 적립하며 달릴 분 — 최대 내구도를 모르면 nil
    var earnMinutes: Int? {
        guard hasDurabilityMax else { return nil }
        return Int(lifeSec(durabilityNow) / 60)
    }

    /// "약 N분만 보상" 을 알릴 분 — 알리지 않을 때는 nil(안드로이드 `lowDurabilityMinutes` — 10분 또는 가득의 절반보다 적게 남았을 때)
    var lowMinutes: Int? {
        guard hasDurabilityMax, durabilityNow < durabilityMax, let left = earnMinutes else { return nil }
        let full = Int(lifeSec(durabilityMax) / 60)
        return left < min(10, full / 2) ? left : nil
    }

    /// 수리를 앞에 내세울 때(출발 전 점검 · 신발 카드)
    var repairUrgent: Bool { wornOut || lowMinutes != nil }

    /// 에너지를 덜 쓰는 비율(착화감)
    var energyEfficiency: Double { 1 - Double(comfortBps) / 10_000 }

    /// record_session 의 p_boost_bps — 안드로이드 `equippedBoostBps`((1 + 효율) × 내구도 계수 − 1)
    var boostBps: Int {
        let multiplier = (1 + Double(efficiencyBps) / 10_000) * (durability > 0 ? 1 : 0)
        return max(0, Int(((multiplier - 1) * 10_000).rounded()))
    }

    /// record_session 의 p_faction — 안드로이드 `Faction.of` 와 같다(넷 밖이면 FIRE, 3판 신발의 NONE 도). 서버는 쓰지 않는다
    var serverFaction: String {
        ["FIRE", "WATER", "LIGHTNING", "WIND"].contains(faction) ? faction : "FIRE"
    }

    /// 등급 글 키(shoe_tier_*)
    var tierKey: String {
        switch rarity {
        case "RARE": return "shoe_tier_rare"
        case "EPIC": return "shoe_tier_epic"
        case "LEGENDARY": return "shoe_tier_legendary"
        case "REDLINE": return "shoe_tier_redline"
        case "FINISH": return "shoe_tier_finish"
        default: return "shoe_tier_common"
        }
    }

    /// 도감 이름 키(shoe_<모델>) — 모델이 없으면 nil
    var nameKey: String? { modelId.map { "shoe_\($0)" } }
}

/// 오늘 남은 에너지로 적립할 걸음 · 분(안드로이드 `RewardEconomy.earnableSteps` · `homeEarnTime`)
enum RunEnergy {
    static let stepsPerEnergy = 600.0
    static let runStepsPerMinute = 165
    static let minEnergyFactor = 0.3

    /// [multiplier] 는 효율 포인트를 넣은 신발이 에너지를 더 쓰는 배수(1 이상, 서버 `economy.energy_mult`)
    static func earnableSteps(energy: Double, efficiency: Double = 1, multiplier: Double = 1, stepsPerEnergy: Double = stepsPerEnergy) -> Int {
        let factor = min(1, max(minEnergyFactor, efficiency)) * max(1, multiplier)
        return Int((max(0, energy) * stepsPerEnergy / factor).rounded(.down))
    }

    /// 오늘 적립 남은 분 — 에너지를 모르면 nil. 걸음이 있으면 최소 1분
    static func minutesLeft(energy: Double?, shoe: RunShoe?) -> Int? {
        guard let energy else { return nil }
        let steps = earnableSteps(energy: energy, efficiency: shoe?.energyEfficiency ?? 1, multiplier: shoe?.energyMult ?? 1)
        return steps <= 0 ? 0 : max(1, steps / runStepsPerMinute)
    }
}

/// 출발 전 점검의 신발 줄 — 안드로이드 `runCheckLine`
enum RunShoeCheckLine: Equatable, Sendable {
    case wornOut
    case low(minutes: Int)
    case earns(minutes: Int)
    case energyEnds(minutes: Int)
    case wornNoEnergy
    case ready

    static func of(shoe: RunShoe) -> RunShoeCheckLine {
        if shoe.wornOut { return .wornOut }
        if let low = shoe.lowMinutes { return .low(minutes: max(1, low)) }
        if let minutes = shoe.earnMinutes, minutes > 0 { return .earns(minutes: minutes) }
        return .ready
    }

    /// [energySteps] 는 오늘 남은 에너지로 이 신발이 적립할 걸음 — 모르면 nil(적립 분을 약속하지 않는다)
    static func of(shoe: RunShoe, energySteps: Int?) -> RunShoeCheckLine {
        let byShoe = of(shoe: shoe)
        guard let energySteps else {
            if case .earns = byShoe { return .ready }
            return byShoe
        }
        if energySteps <= 0 { return byShoe == .wornOut ? .wornNoEnergy : .ready }
        let shoeMinutes: Int
        switch byShoe {
        case .low(let m), .earns(let m): shoeMinutes = m
        default: return byShoe
        }
        let energyMinutes = energySteps / RunEnergy.runStepsPerMinute
        return energyMinutes <= shoeMinutes ? .energyEnds(minutes: max(1, energyMinutes)) : byShoe
    }
}

// MARK: - 달리는 중

/// 출발 때 신발의 내구도 — 달리는 중 남은 % 를 미리 줄여 보인다(안드로이드 `RunShoeWear`)
struct RunShoeWear: Codable, Equatable, Sendable {
    var durabilityNow: Int
    var durabilityMax: Int
    var wearPerMinute: Double = Double(RunShoe.wearPerMinute)

    /// 달린 [activeSec] 초 뒤 남은 %(내려서)
    func percentAt(_ activeSec: Int64) -> Int {
        guard durabilityMax > 0 else { return 0 }
        let wear = wearPerMinute * Double(max(0, activeSec) / 60)
        let left = min(Double(durabilityMax), max(0, Double(durabilityNow) - wear))
        return min(100, max(0, Int((100 * left / Double(durabilityMax) + 1e-9).rounded(.down))))
    }

    /// 가득 적립하며 달릴 수 있는 초(내구도 × 60 ÷ 분당 닳음 — 포인트 없는 신발은 내구도 1 = 12초)
    var lifeSec: Int64 { Int64((Double(max(0, durabilityNow)) * 60 / max(1e-9, wearPerMinute) + 1e-6).rounded(.down)) }

    func wornOut(activeSec: Int64) -> Bool { activeSec >= lifeSec }
}

/// 신발 20% · 10% 알림 — 안드로이드 `RunShoeLowAlert`
enum RunShoeLowAlert {
    static let thresholds = [20, 10]
    static let none = 101

    static func startFloor(startPercent: Int) -> Int {
        thresholds.filter { $0 >= startPercent }.min() ?? none
    }

    static func crossed(floor: Int, nowPercent: Int) -> Int? {
        if nowPercent <= 0 { return nil }
        return thresholds.filter { $0 < floor && nowPercent <= $0 }.min()
    }
}

/// 위치 신호 약함 — 30초 넘게 위치가 없는데 40걸음 넘게 걸었다(안드로이드 `RunGpsSignal`)
enum RunGpsSignal {
    static let silentMs: Int64 = 30_000
    static let movingSteps = 40

    static func isLost(sinceFixMs: Int64, stepsSinceFix: Int) -> Bool {
        sinceFixMs > silentMs && stepsSinceFix >= movingSteps
    }
}

/// 1km 구간 — 몇 km 째를 지난 달린 시각(ms)들 → 구간마다 초
enum RunLaps {
    /// 새로 지난 km 들(이미 센 [count] 다음부터 [km] 까지)
    static func crossed(count: Int, km: Double) -> Int {
        max(0, Int(km.rounded(.down)) - count)
    }

    static func splits(_ lapsActiveMs: [Int64]) -> [Int64] {
        var previous: Int64 = 0
        return lapsActiveMs.map { at in
            defer { previous = at }
            return max(0, (at - previous + 500) / 1000)
        }
    }
}

// MARK: - 하루 걸음 올리기(steps_sync)

/// 서버에 올릴 하루치 — 안드로이드 `RunDaySteps`
struct RunDaySteps: Equatable, Sendable {
    var epochDay: Int64
    var steps: Int
    var goal: Int
}

/// 바뀐 날만 보낸다 — 안드로이드 `DailyStepsUploader`(어제 · 오늘, 걸음 0 은 보내지 않는다)
enum RunDailyStepsPlan {
    static func toSend(_ readings: [RunDaySteps], sent: [Int64: RunDaySteps]) -> [RunDaySteps] {
        readings.filter { $0.steps > 0 && sent[$0.epochDay] != $0 }
    }

    /// `{"p_days":[{"epoch_day":…,"steps":…,"goal":…}]}`
    static func body(_ days: [RunDaySteps]) -> Data {
        let rows = days.map { ["epoch_day": $0.epochDay, "steps": Int64($0.steps), "goal": Int64($0.goal)] }
        return (try? JSONSerialization.data(withJSONObject: ["p_days": rows], options: [.sortedKeys])) ?? Data("{\"p_days\":[]}".utf8)
    }

    /// 이 폰 날짜의 epoch day(안드로이드 LocalDate.now().toEpochDay())
    static func epochDay(_ date: Date, calendar: Calendar = .current) -> Int64 {
        let start = calendar.startOfDay(for: date)
        let parts = calendar.dateComponents([.year, .month, .day], from: start)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let midnightUTC = utc.date(from: parts) ?? start
        return Int64((midnightUTC.timeIntervalSince1970 / 86_400).rounded(.down))
    }
}

/// 하루 걸음 상자(0128 step_box_claim)
struct RunStepBox: Equatable, Sendable {
    var on: Bool
    var need: Int
    var got: Bool
    var isNew: Bool
    /// 오늘 걸음(서버가 센 값 — 상자 받는 곳의 하루 걸음 카드)
    var steps: Int = 0

    static func parse(_ data: Data) -> RunStepBox? {
        guard let o = RunJSON.object(data) else { return nil }
        return RunStepBox(
            on: RunJSON.bool(o["on"]) ?? false,
            need: RunJSON.int(o["need"]) ?? 0,
            got: RunJSON.bool(o["got"]) ?? false,
            isNew: RunJSON.bool(o["new"]) ?? false,
            steps: RunJSON.int(o["steps"]) ?? 0
        )
    }
}

/// 3 · 2 · 1 · 0 → StepUP! 시간표(안드로이드 `FreeRunStartMotion` — 숫자 1초마다, 0 뒤 180ms 에 StepUP!, 3,760ms 에 펼침).
/// 기록은 t = 0(출발을 누른 순간)에 이미 시작했다(RECORD_AT = 0)
enum RunCountdownTimeline {
    static let stepMs: Int64 = 1_000
    static let zeroAt: Int64 = 3_000
    static let launchAt: Int64 = 3_180
    static let revealAt: Int64 = 3_760

    /// t(ms)에 보일 숫자 — 3 · 2 · 1 · 0, 그 뒤 nil(StepUP!)
    static func digit(at t: Int64) -> Int? {
        if t < stepMs { return 3 }
        if t < 2 * stepMs { return 2 }
        if t < zeroAt { return 1 }
        if t < launchAt { return 0 }
        return nil
    }
}

// MARK: - 신발 규칙(shoe_rules_v4)

/// 서버 신발 규칙 중 러닝 쪽이 쓰는 것 — 안드로이드 `ShoeRules`(grades 의 point_rate_bps · stats · goal). 못 읽으면 [fallback](0119 기본값)
struct RunShoeRules: Equatable, Sendable {
    struct Goal: Equatable, Sendable {
        var min: Int
        var max: Int
        var defaultGoal: Int
        var step: Int

        /// 가까운 단위 · 범위 밖은 끝값(서버 `economy.goal_clamp` · 안드로이드 `GoalRule.fit`)
        func fit(_ goal: Int) -> Int {
            let unit = Swift.max(1, step)
            let rounded = Int((Double(goal) / Double(unit)).rounded()) * unit
            return Swift.min(self.max, Swift.max(self.min, rounded))
        }
    }

    /// 등급 범위(안드로이드 `GradeRule`) — 막대 끝 · 포인트 값
    struct Grade: Equatable, Sendable {
        var rarity: String
        var efficiencyLo: Int
        var efficiencyHi: Int
        var comfortLo: Int
        var comfortHi: Int
        var pointRateBps: Int
    }

    var grades: [Grade]
    var wornRate: Double
    var effWearExp: Double
    var effEnergyExp: Double
    var wearPerMinute: Int
    var stepsPerEnergy: Double
    var goal: Goal

    /// 서버 0116 과 같은 표(안드로이드 `ShoeRules.FALLBACK`)
    static let fallbackGrades = [
        Grade(rarity: "COMMON", efficiencyLo: 0, efficiencyHi: 8000, comfortLo: 0, comfortHi: 4444, pointRateBps: 100),
        Grade(rarity: "RARE", efficiencyLo: 5000, efficiencyHi: 17000, comfortLo: 667, comfortHi: 4815, pointRateBps: 110),
        Grade(rarity: "EPIC", efficiencyLo: 12500, efficiencyHi: 30500, comfortLo: 1250, comfortHi: 5139, pointRateBps: 125),
        Grade(rarity: "LEGENDARY", efficiencyLo: 23750, efficiencyHi: 50750, comfortLo: 1765, comfortHi: 5425, pointRateBps: 140),
        Grade(rarity: "REDLINE", efficiencyLo: 40625, efficiencyHi: 81125, comfortLo: 2222, comfortHi: 5679, pointRateBps: 160),
        Grade(rarity: "FINISH", efficiencyLo: 65938, efficiencyHi: 126688, comfortLo: 2632, comfortHi: 5906, pointRateBps: 180),
    ]

    func grade(_ rarity: String) -> Grade {
        grades.first { $0.rarity == rarity } ?? grades.first ?? Self.fallbackGrades[0]
    }

    /// 효율 지수 100 + bps ÷ 100 · 착화감 지수 100 ÷ (1 − 절약)(안드로이드 `ShoeIndex`)
    static func efficiencyIndex(_ bps: Int) -> Double { 100 + Double(bps) / 100 }
    static func comfortIndex(_ bps: Int) -> Double { 100 / (1 - Double(min(9_999, max(0, bps))) / 10_000) }

    static let fallback = RunShoeRules(
        grades: fallbackGrades, wornRate: 0.30, effWearExp: 1, effEnergyExp: 1, wearPerMinute: 5, stepsPerEnergy: 600,
        goal: Goal(min: 4_000, max: 20_000, defaultGoal: 6_000, step: 500)
    )

    static func parse(_ data: Data) -> RunShoeRules? {
        guard let o = RunJSON.object(data) else { return nil }
        var rules = fallback
        var grades: [Grade] = []
        for case let g as [String: Any] in (o["grades"] as? [Any]) ?? [] {
            guard let rarity = RunJSON.string(g["rarity"]) else { continue }
            let base = fallbackGrades.first { $0.rarity == rarity } ?? fallbackGrades[0]
            let eff = (g["efficiency"] as? [Any])?.compactMap { RunJSON.int($0) } ?? []
            let comfort = (g["comfort"] as? [Any])?.compactMap { RunJSON.int($0) } ?? []
            grades.append(Grade(
                rarity: rarity,
                efficiencyLo: eff.count == 2 ? eff[0] : base.efficiencyLo,
                efficiencyHi: eff.count == 2 ? eff[1] : base.efficiencyHi,
                comfortLo: comfort.count == 2 ? comfort[0] : base.comfortLo,
                comfortHi: comfort.count == 2 ? comfort[1] : base.comfortHi,
                pointRateBps: RunJSON.int(g["point_rate_bps"]) ?? base.pointRateBps
            ))
        }
        if grades.count >= 6 { rules.grades = grades }
        if let st = o["stats"] as? [String: Any] {
            rules.wornRate = RunJSON.double(st["worn_rate"]) ?? rules.wornRate
            rules.effWearExp = min(1, max(0, RunJSON.double(st["eff_wear_exp"]) ?? rules.effWearExp))
            rules.effEnergyExp = min(1, max(0, RunJSON.double(st["eff_energy_exp"]) ?? rules.effEnergyExp))
            rules.wearPerMinute = RunJSON.int(st["wear_per_minute"]).flatMap { $0 > 0 ? $0 : nil } ?? rules.wearPerMinute
            rules.stepsPerEnergy = RunJSON.double(st["steps_per_energy"]).flatMap { $0 > 0 ? $0 : nil } ?? rules.stepsPerEnergy
        } else {
            // 0119 전 서버 — 효율 포인트의 부작용 · 닳은 뒤 적립이 없다(안드로이드 `StatRule.LEGACY`)
            rules.wornRate = 0
            rules.effWearExp = 0
            rules.effEnergyExp = 0
        }
        if let g = o["goal"] as? [String: Any], let lo = RunJSON.int(g["min"]), let hi = RunJSON.int(g["max"]), lo <= hi {
            rules.goal = Goal(min: lo, max: hi, defaultGoal: RunJSON.int(g["default"]) ?? rules.goal.defaultGoal,
                              step: RunJSON.int(g["step"]).flatMap { $0 > 0 ? $0 : nil } ?? 500)
        }
        return rules
    }

    func pointMult(rarity: String, points: Int) -> Double {
        1 + Double(grade(rarity).pointRateBps) * Double(max(0, points)) / 10_000
    }

    /// 신발에 배수를 채운다 — [v5] 면(능력치 5판 신발) 효율에 부작용이 없어 1(안드로이드 `wearPoints`)
    func apply(_ shoe: RunShoe, v5: Bool) -> RunShoe {
        var out = shoe
        let points = (v5 || !shoe.upgradable) ? 0 : shoe.pointsEfficiency
        let mult = pointMult(rarity: shoe.rarity, points: points)
        out.wearMult = pow(mult, effWearExp)
        out.energyMult = pow(mult, effEnergyExp)
        out.baseWearPerMinute = wearPerMinute
        return out
    }
}
