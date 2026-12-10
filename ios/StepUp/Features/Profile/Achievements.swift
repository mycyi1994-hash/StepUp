import SwiftUI

// 업적 100종(안드로이드 `domain/Achievements.kt` · `ui/screens/profile/AchievementsScreen.kt`) — 같은 임계값 · 같은 세는 법 · 같은 그림.

enum AchievementGrade: CaseIterable { case bronze, silver, gold, platinum, diamond }

enum AchievementCategory: String, CaseIterable {
    case STEPS, DISTANCE, SESSIONS, STREAK, SUP, MINT, COLLECTION, UPGRADE, PARTY, EVENT, CREW, POST, LEVEL

    var tiers: [Double] {
        switch self {
        case .STEPS: return [1e3, 5e3, 2e4, 5e4, 1e5, 2.5e5, 5e5, 1e6, 2e6, 3.5e6]
        case .DISTANCE: return [1, 5, 20, 50, 100, 250, 500, 1000, 1600, 2500]
        case .SESSIONS: return [1, 3, 10, 25, 50, 100, 180, 250, 365, 500]
        case .STREAK: return [2, 3, 5, 7, 14, 21, 30, 60]
        case .SUP: return [50, 200, 500, 1e3, 2.5e3, 5e3, 1e4, 2e4, 3.5e4, 6e4]
        case .MINT: return [1, 2, 3, 5, 8, 12, 20, 30]
        case .COLLECTION: return [2, 5, 9, 14, 21, 30, 40, 52]
        case .UPGRADE: return [1, 3, 7, 15, 25, 40, 60, 90]
        case .PARTY: return [1, 3, 7, 15, 30, 60, 100]
        case .EVENT: return [1, 3, 6, 12, 24]
        case .CREW: return [1, 2, 3, 4]
        case .POST: return [1, 3, 7, 15, 30, 60]
        case .LEVEL: return [2, 3, 5, 8, 12, 20]
        }
    }
}

struct AchievementMetrics: Equatable {
    var steps: Double = 0
    var km: Double = 0
    var sessions: Double = 0
    var streak: Double = 0
    var supEarned: Double = 0
    var mints: Double = 0
    var collectionSlots: Double = 0
    var upgrades: Double = 0
    var partyRuns: Double = 0
    var eventClaims: Double = 0
    var crews: Double = 0
    var posts: Double = 0
    var maxSneakerLevel: Double = 0

    func value(_ category: AchievementCategory) -> Double {
        switch category {
        case .STEPS: return steps
        case .DISTANCE: return km
        case .SESSIONS: return sessions
        case .STREAK: return streak
        case .SUP: return supEarned
        case .MINT: return mints
        case .COLLECTION: return collectionSlots
        case .UPGRADE: return upgrades
        case .PARTY: return partyRuns
        case .EVENT: return eventClaims
        case .CREW: return crews
        case .POST: return posts
        case .LEVEL: return maxSneakerLevel
        }
    }
}

struct Achievement: Equatable, Identifiable {
    let category: AchievementCategory
    let tier: Int
    let threshold: Double
    let grade: AchievementGrade
    let unlocked: Bool
    let progress: Double
    let current: Double

    var id: String { category.rawValue + "\(tier)" }
}

enum AchievementBook {
    static let total = AchievementCategory.allCases.reduce(0) { $0 + $1.tiers.count }
    static let drawOrigins: Set<String> = ["FREE_DRAW", "BONUS_DRAW", "PAID_DRAW"]

    static func gradeOf(_ tier: Int, _ count: Int) -> AchievementGrade {
        let f = Double(tier + 1) / Double(count)
        if f <= 0.25 { return .bronze }
        if f <= 0.50 { return .silver }
        if f <= 0.75 { return .gold }
        if f <= 0.90 { return .platinum }
        return .diamond
    }

    /// 지금 값과 이 계정이 닿은 가장 큰 값 중 큰 쪽으로 연다(한 번 연 티어는 다시 잠기지 않는다)
    static func build(_ metrics: AchievementMetrics, best: [String: Double] = [:]) -> [Achievement] {
        AchievementCategory.allCases.flatMap { category -> [Achievement] in
            let value = max(metrics.value(category), best[category.rawValue] ?? 0)
            return category.tiers.enumerated().map { tier, threshold in
                Achievement(category: category, tier: tier, threshold: threshold, grade: gradeOf(tier, category.tiers.count),
                            unlocked: value >= threshold, progress: min(1, max(0, value / threshold)), current: value)
            }
        }
    }

    static func drawCount(paidDraws: Int, grantsUsed: Int, drawnShoes: Int, purchases: Int) -> Int {
        max(max(0, paidDraws) + max(0, grantsUsed), drawnShoes - max(0, purchases), 0)
    }

    // MARK: 계정마다 최고값(이 폰에)

    private static func key(_ owner: String) -> String { "achievement_best_\(owner)" }

    static func best(owner: String) -> [String: Double] {
        (UserDefaults.standard.dictionary(forKey: key(owner)) as? [String: Double]) ?? [:]
    }

    /// 읽은 값으로 최고값을 올린다 — 올렸으면 새 최고값
    @discardableResult
    static func raise(owner: String, _ metrics: AchievementMetrics, trusted: Set<AchievementCategory>) -> [String: Double] {
        var best = best(owner: owner)
        for category in trusted {
            let value = metrics.value(category)
            if value.isFinite, value > (best[category.rawValue] ?? 0) { best[category.rawValue] = value }
        }
        UserDefaults.standard.set(best, forKey: key(owner))
        return best
    }
}

/// 업적 재료를 서버 · 이 폰에서 모은다(안드로이드 `AchievementsViewModel`) — 원장(sup_ledger) · 뽑기 기회(draw_grants) · 강화 수(my_forge_successes) ·
/// 신발(가진 것) · 크루(crew_feed 의 joined) · 글(post_feed 의 mine) · 연속(box_status streak_best) · 러닝(이 폰).
@MainActor
@Observable
final class AchievementsModel {
    private(set) var list: [Achievement] = []
    private(set) var loaded = false

    init(list: [Achievement] = [], loaded: Bool = false) {
        self.list = list
        self.loaded = loaded
    }

    var unlockedCount: Int { list.filter(\.unlocked).count }

    func load(model: AppModel) async {
        guard let owner = model.service.currentUserID else { return }
        let service = model.service
        let runs = RunStore.standard().runs().filter { $0.owner == owner && $0.localVerdict != .void && $0.serverVerdict != "VOID" }
        var metrics = AchievementMetrics()
        metrics.sessions = Double(runs.count)
        let steps = runs.reduce(0.0) { $0 + Double($1.countedSteps) }
        metrics.steps = steps
        // 누적 거리는 그 계정 러닝의 거리(무효 빼고 — 안드로이드 `observeRunTotalsFor`, 2026-12-09). 걸음 × 보폭이 아니다
        metrics.km = runs.reduce(0.0) { $0 + max(0, $1.distanceMeters) } / 1000
        metrics.streak = Double(model.run.home.rewards?.streakBest ?? 0)
        var trusted: Set<AchievementCategory> = [.SESSIONS]

        async let ledgerRead = LedgerStore.fetchAll(service: service)
        async let grantsRead = Self.grantsUsed(service: service)
        async let forgeRead = Self.forgeSuccesses(service: service)
        async let crewsRead = try? TogetherServer(service: service).crews()
        async let postsRead = try? TogetherServer(service: service).posts()
        if !model.shoes.loaded { await model.shoes.refresh() }
        let (ledger, grants, forge, crews, posts) = await (ledgerRead, grantsRead, forgeRead, crewsRead, postsRead)

        let shoes = model.shoes.sneakers
        if let ledger, let grants {
            let earnedKinds: Set<String> = ["EARN_WALK", "BONUS_GOAL", "EARN_EVENT", "EARN_PARTY", "EARN_COURSE", "EARN_INVITE"]
            metrics.supEarned = ledger.filter { $0.amount > 0 && earnedKinds.contains($0.kind) }.reduce(0) { $0 + $1.amount }
            let count = { (kinds: Set<String>) in ledger.filter { kinds.contains($0.kind) }.count }
            metrics.mints = Double(AchievementBook.drawCount(
                paidDraws: count(["SPEND_DRAW"]), grantsUsed: grants,
                drawnShoes: shoes.filter { AchievementBook.drawOrigins.contains($0.origin) }.count,
                purchases: count(["TRADE_BUY", "ESCROW_LOCK"])))
            metrics.upgrades = Double(max(count(["SPEND_UPGRADE"]), forge ?? 0))
            metrics.partyRuns = Double(count(["EARN_PARTY"]))
            metrics.eventClaims = Double(count(["EARN_EVENT"]))
            metrics.collectionSlots = Double(Set(shoes.map { "\($0.modelId ?? 0):\($0.faction):\($0.rarity):\($0.variant)" }).count)
            metrics.maxSneakerLevel = Double(shoes.map(\.level).max() ?? 0)
            trusted.formUnion([.SUP, .MINT, .UPGRADE, .PARTY, .EVENT, .COLLECTION, .LEVEL])
        }
        if let crews {
            metrics.crews = Double(crews.filter { $0.joined == true }.count)
            trusted.insert(.CREW)
        }
        if let posts {
            metrics.posts = Double(posts.filter { $0.mine == true }.count)
            trusted.insert(.POST)
        }
        let best = AchievementBook.raise(owner: owner, metrics, trusted: trusted)
        list = AchievementBook.build(metrics, best: best)
        loaded = true
    }

    private static func grantsUsed(service: SupabaseService) async -> Int? {
        struct Row: Decodable { let used: Int? }
        let rows: [Row]? = try? await service.send { client in
            try await client.from("draw_grants").select("used").execute().value
        }
        return rows.map { $0.reduce(0) { $0 + max(0, $1.used ?? 0) } }
    }

    private static func forgeSuccesses(service: SupabaseService) async -> Int? {
        guard case .ok(let data) = await service.rpcRaw("my_forge_successes", body: Data("{}".utf8)) else { return nil }
        return Int(String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// 업적 화면 — 겉
struct AchievementsView: View {
    @Environment(AppModel.self) private var model
    @Environment(AchievementsModel.self) private var achievements
    @State private var group: AchievementsContent.Group = .all

    var body: some View {
        AchievementsContent(list: achievements.list, group: group) { group = $0 }
            .task { await achievements.load(model: model) }
    }
}

/// 업적 3판 그림(안드로이드 `AchievementsContent`) — 모은 업적 카드(반원 게이지 · N / 전체), 묶음 칩, 업적 카드
struct AchievementsContent: View {
    enum Group: CaseIterable {
        case all, run, shoes, crew

        var categories: Set<AchievementCategory>? {
            switch self {
            case .all: return nil
            case .run: return [.STEPS, .DISTANCE, .SESSIONS, .STREAK, .SUP, .EVENT]
            case .shoes: return [.MINT, .COLLECTION, .UPGRADE, .LEVEL]
            case .crew: return [.PARTY, .CREW, .POST]
            }
        }

        var key: String {
            switch self {
            case .all: return "post_cat_all"
            case .run: return "pv3_ach_run"
            case .shoes: return "pv3_ach_shoes"
            case .crew: return "pv3_ach_crew"
            }
        }
    }

    let list: [Achievement]
    let group: Group
    var onGroup: (Group) -> Void = { _ in }

    var body: some View {
        let unlocked = list.filter(\.unlocked).count
        BluePage(title: L("v12_achievements")) {
            HStack(spacing: 22) {
                ArcGauge(fraction: list.isEmpty ? 0 : Double(unlocked) / Double(list.count)).frame(width: 110, height: 72)
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("pv3_ach_earned")).runText(16, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                    V3Number(value: list.isEmpty ? "—" : "\(unlocked)", unit: list.isEmpty ? nil : "/ \(list.count)",
                             color: StepUpColors.label, unitColor: StepUpColors.tertiaryLabel, size: 44, unitSize: 24)
                }
                Spacer(minLength: 0)
            }
            .padding(22)
            .v3Box(radius: 28)
            .accessibilityElement(children: .combine)
            HStack(spacing: 8) {
                ForEach(Group.allCases, id: \.self) { g in
                    let on = g == group
                    Button { onGroup(g) } label: {
                        Text(L(g.key)).runText(16, .bold)
                            .foregroundStyle(on ? StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF000000) : StepUpColors.label)
                            .padding(.horizontal, 18).frame(minHeight: 46)
                            .background(Capsule().fill(on ? StepUpColors.label : V3.face))
                            .overlay(Capsule().stroke(on ? StepUpColors.label : V3.edge, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 2)
            ForEach(list.filter { group.categories?.contains($0.category) ?? true }) { a in
                AchievementTile(achievement: a)
            }
        }
    }
}

/// 반원 게이지 — 회색 반원 위 파란 호(굵기 12, 둥근 끝), 가운데 "%"
private struct ArcGauge: View {
    let fraction: Double

    var body: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { geo in
                let stroke: CGFloat = 12
                let d = min(geo.size.width, geo.size.height * 2) - stroke
                let rect = CGRect(x: (geo.size.width - d) / 2, y: stroke / 2, width: d, height: d)
                Path { p in p.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: d / 2, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false) }
                    .stroke(StepUpColors.fill, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                if fraction > 0 {
                    Path { p in p.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: d / 2, startAngle: .degrees(180),
                                         endAngle: .degrees(180 + 180 * fraction), clockwise: false) }
                        .stroke(StepUpColors.primary, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                }
            }
            V3Number(value: "\(Int((fraction * 100).rounded()))", unit: "%", size: 26, unitSize: 15)
        }
    }
}

/// 업적 카드 — 아이콘 칸(이룬 것 초록 · 아니면 자물쇠 회색, 52) · 목표(18 Bold) · 지금 / 목표(17) · 막대 8(진행 파랑, 연속 보라, 이룸 초록)
private struct AchievementTile: View {
    let achievement: Achievement

    var body: some View {
        let done = achievement.unlocked
        let bar: Color = done ? Color(red: 0x14 / 255, green: 0xB8 / 255, blue: 0x8A / 255)
            : (achievement.category == .STREAK ? RunnerLevelSheet.violet : StepUpColors.primary)
        HStack(spacing: 16) {
            V3IconTile(systemImage: done ? Self.icon(achievement.category) : "lock.fill", tint: done ? .green : .gray, size: 52)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(goal).runText(18, .bold).foregroundStyle(StepUpColors.label).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(Self.number(min(achievement.current, achievement.threshold))) / \(Self.number(achievement.threshold))")
                        .numberText(17).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                }
                LevelBar(progress: achievement.progress, track: StepUpColors.fill, fill: bar, height: 8)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .v3Box(radius: 26)
        .accessibilityElement(children: .combine)
    }

    private var goal: String {
        let n = Int64(achievement.threshold).formatted(.number.locale(Locale(identifier: "en_US")))
        switch achievement.category {
        case .STEPS: return L("ach_goal_steps", n)
        case .DISTANCE: return L("ach_goal_distance", n)
        case .SESSIONS: return L("ach_goal_sessions", n)
        case .STREAK: return L("ach_goal_streak", n)
        case .SUP: return L("ach_goal_sup", n)
        case .MINT: return L("ach_goal_draw_all", n)
        case .COLLECTION: return L("ach_goal_collection", n)
        case .UPGRADE: return L("ach_goal_upgrade", n)
        case .PARTY: return L("ach_goal_party", n)
        case .EVENT: return L("ach_goal_event", n)
        case .CREW: return L("ach_goal_crew", n)
        case .POST: return L("ach_goal_post", n)
        case .LEVEL: return L("ach_goal_level", n)
        }
    }

    static func icon(_ category: AchievementCategory) -> String {
        switch category {
        case .STEPS: return "chart.bar.fill"
        case .DISTANCE: return "figure.walk"
        case .SESSIONS: return "trophy.fill"
        case .STREAK: return "flame.fill"
        case .SUP: return "wallet.pass.fill"
        case .MINT: return "sparkles"
        case .COLLECTION: return "rosette"
        case .UPGRADE: return "chart.line.uptrend.xyaxis"
        case .PARTY: return "bolt.fill"
        case .EVENT: return "gift.fill"
        case .CREW: return "person.3.fill"
        case .POST: return "bubble.left.and.bubble.right.fill"
        case .LEVEL: return "shield.fill"
        }
    }

    /// 정수면 쉼표, 아니면 소수 한 자리(거리)
    static func number(_ v: Double) -> String {
        if v == v.rounded(.down) { return Int64(v).formatted(.number.locale(Locale(identifier: "en_US"))) }
        return v.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US")))
    }
}
