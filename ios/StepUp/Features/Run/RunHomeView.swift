import CoreMotion
import SwiftUI
import UIKit

/// 러닝 홈 — 안드로이드 `HomeContent`(2026-12-02 시안 C1)를 한 줄씩 옮겼다:
/// 러너 레벨 · 오늘 적립 남은 시간 · 오늘 걸음 카드(`HomeLevelCard`) → 지금 신은 신발(`HomeShoeSection`) → 스댕이 키우기 배너(`PupBanner`,
/// 누르면 "준비 중" 팝업 — `PupFeature.OPEN = false`) → 러닝 시작(아래 고정). 값은 모두 서버 · 이 폰 기록(모르면 "—").
struct RunHomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let onStart: () -> Void

    @State private var todayShown = false
    @State private var earnShown = false
    @State private var levelInfoShown = false
    @State private var pupSoon = false
    @State private var repairShoe: ServerSneaker?

    private var run: RunController { model.run }
    private var home: RunHomeModel { model.run.home }

    var body: some View {
        RunHomeContent(
            level: home.runnerLevel, earn: earnTime, today: todayStepsShown(),
            needsPermission: home.bar(pendingSteps: 0) == nil && motionDenied,
            shoe: model.shoes.equipped, shoeName: model.shoes.equipped.map { model.shoes.name($0) },
            v5: model.shoes.equipped.flatMap { model.shoes.v5?.shoes[$0.id] },
            urgent: home.shoe?.repairUrgent ?? false,
            runItem: HomeRunItem.of(bag: model.items.bag, picks: model.items.picks),
            rules: home.rules ?? .fallback,
            running: run.isRecording,
            balance: model.shoes.economy?.balance,
            actions: RunHomeActions(
                onStart: onStart, onLevel: { levelInfoShown = true }, onPermission: openSettings,
                onDetails: { todayShown = true }, onEarn: { earnShown = true }, onOpenShoe: { RunTabLinks.openShoes() },
                onRepair: { repairShoe = model.shoes.equipped }, onOpenItems: { RunTabLinks.open("items") },
                onOpenShoes: { RunTabLinks.openShoes() }, onPup: { pupSoon = true }
            )
        )
        .background(StepUpColors.background.ignoresSafeArea())
        .refreshable { await run.refreshHome() }
        .overlay {
            if pupSoon {
                CenterDialog(onDismiss: { pupSoon = false }) { PupSoonDialog { pupSoon = false } }
            }
        }
        .animation(.easeOut(duration: 0.15), value: pupSoon)
        .sheet(isPresented: $todayShown) {
            RunTodaySheet().environment(model)
        }
        .sheet(isPresented: $earnShown) {
            // 적립 시간 칸 › — 적립 시간 창(안드로이드 `EarnTimeSheet`, 2026-12-09)
            EarnTimeSheet(earn: earnTime, level: home.runnerLevel)
        }
        .sheet(isPresented: $levelInfoShown) {
            if let level = home.runnerLevel { RunnerLevelSheet(level: level) }
        }
        .sheet(item: $repairShoe) { shoe in
            ShoeRepairSheet(shoe: shoe).environment(model)
        }
    }

    private var motionDenied: Bool {
        switch CMPedometer.authorizationStatus() {
        case .denied, .restricted: return true
        default: return false
        }
    }

    /// 오늘 걸음 — 오늘의 보상(0118)이 있으면 서버가 센 러닝 걸음 · 그 날의 목표, 없으면 이 폰의 하루 걸음 · 목표
    private func todayStepsShown() -> HomeTodaySteps {
        if let bar = home.bar(pendingSteps: 0) {
            return HomeTodaySteps(steps: bar.known ? bar.rewardSteps : nil, goal: bar.known ? bar.goal : nil)
        }
        if !motionDenied, let steps = run.dailySteps.todaySteps {
            return HomeTodaySteps(steps: steps, goal: home.goalRule.defaultGoal)
        }
        return HomeTodaySteps(steps: nil, goal: nil)
    }

    /// 오늘 적립 남은 시간(안드로이드 `homeEarnTime`)
    private var earnTime: HomeEarnTime {
        let minutes = home.earnMinutes
        return HomeEarnTime(minutesLeft: minutes, fraction: minutes == nil ? 0 : home.energyFraction,
                            dailyMinutes: home.runnerLevel?.energyMinutes)
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}

struct RunHomeActions {
    var onStart: () -> Void = {}
    var onLevel: () -> Void = {}
    var onPermission: () -> Void = {}
    var onDetails: () -> Void = {}
    /// 적립 시간 칸 — 적립 시간 창(없으면 오늘의 활동)
    var onEarn: (() -> Void)? = nil
    var onOpenShoe: () -> Void = {}
    var onRepair: () -> Void = {}
    var onOpenItems: () -> Void = {}
    var onOpenShoes: () -> Void = {}
    var onPup: () -> Void = {}
}

/// 러닝 홈 그림(상태 없음 — 화면 캡처가 견본 값으로 그린다). 머리(`MainHeader` — 로고 · SUP) → 본문(넘치면 넘어감) → 러닝 시작(아래 고정)
struct RunHomeContent: View {
    let level: RunnerLevel?
    let earn: HomeEarnTime
    let today: HomeTodaySteps
    let needsPermission: Bool
    let shoe: ServerSneaker?
    let shoeName: String?
    let v5: StatV5Snapshot.Shoe?
    let urgent: Bool
    let runItem: HomeRunItem?
    let rules: RunShoeRules
    let running: Bool
    let balance: Double?
    var actions = RunHomeActions()
    /// 캡처 — 알림 종의 안 읽은 수(nil 이면 알림함 값)
    var bellUnread: Int? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            RunMainHeader(balance: balance, bellUnread: bellUnread)
            GeometryReader { proxy in
                let roomy = !typeSize.isAccessibilitySize && typeSize <= .xLarge && proxy.size.height >= 600
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            Spacer().frame(height: 6)
                            HomeLevelCard(level: level, earn: earn, today: today, needsPermission: needsPermission,
                                          onLevel: actions.onLevel, onRequestPermission: actions.onPermission, onOpenDetails: actions.onDetails,
                                          onOpenEarn: actions.onEarn)
                            Spacer().frame(height: 14)
                            HomeShoeSection(shoe: shoe, name: shoeName, v5: v5, urgent: urgent, runItem: runItem, rules: rules,
                                            onOpenShoe: actions.onOpenShoe, onRepair: actions.onRepair,
                                            onOpenItems: actions.onOpenItems, onOpenShoes: actions.onOpenShoes)
                            Spacer().frame(height: 14)
                            PupBanner(onClick: actions.onPup)
                            Spacer().frame(height: roomy ? 4 : 16)
                        }
                        .padding(.horizontal, StepUpMetrics.gutter)
                    }
                    .scrollIndicators(.hidden)
                    PrimaryButton(title: L(running ? "home_continue_run" : "home_start_run"), large: true, action: actions.onStart)
                        .accessibilityIdentifier("home-start-run")
                        .padding(.horizontal, StepUpMetrics.gutter)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                }
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
    }
}

/// 앱 셸 머리(안드로이드 `MainHeader`) — 높이 52, 왼쪽 워드마크 115 × 20, 오른쪽 SUP 알약. 알림 종은 iOS 에 알림함이 없어 두지 않는다
struct RunMainHeader: View {
    let balance: Double?
    var bellUnread: Int? = nil

    var body: some View {
        HStack(spacing: 0) {
            Image("Wordmark").resizable().scaledToFit().frame(width: 115, height: 20, alignment: .leading)
                .accessibilityLabel("StepUp")
            Spacer()
            SupPill(balance: balance)
            // 알림함 — 안드로이드 `MainHeader` 의 종(러닝 탭은 파란 점)
            HeaderBell(unread: bellUnread)
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .frame(minHeight: 52)
        .accessibilityIdentifier("main-header")
    }
}

// MARK: - 맨 위 카드(안드로이드 HomeLevelCard.kt)

struct HomeEarnTime {
    var minutesLeft: Int?
    var fraction: Double
    var dailyMinutes: Int?
}

struct HomeTodaySteps {
    var steps: Int?
    var goal: Int?
}

private enum LevelCardInk {
    static let violet = Color(red: 0x7B / 255, green: 0x5C / 255, blue: 1)
    static let violetSoft = Color(red: 0xA6 / 255, green: 0x8B / 255, blue: 1)
    static let energy = StepUpColors.pair(light: 0xFF3D74FA, dark: 0xFF6E9BFF)
    static let steps = StepUpColors.pair(light: 0xFF1FB57E, dark: 0xFF4CD5A0)
    /// 빈 막대도 보이게(2026-12-09 테스터 "막대가 잘 안 보인다") — 예전 #DFE4EE · #20283D 는 칸 바탕과 거의 같았다
    static let track = StepUpColors.pair(light: 0xFFC9D2E3, dark: 0x29FFFFFF)
}

struct HomeLevelCard: View {
    let level: RunnerLevel?
    let earn: HomeEarnTime
    let today: HomeTodaySteps
    let needsPermission: Bool
    let onLevel: () -> Void
    let onRequestPermission: () -> Void
    let onOpenDetails: () -> Void
    /// 적립 시간 칸 — 적립 시간 창(없으면 오늘의 활동)
    var onOpenEarn: (() -> Void)? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: 26)
        VStack(alignment: .leading, spacing: 0) {
            if let level {
                LevelRow(level: level, onClick: onLevel)
                Spacer().frame(height: 16)
            }
            HStack(alignment: .top, spacing: 10) {
                EarnTile(earn: earn, onClick: onOpenEarn ?? onOpenDetails)
                StepsTile(today: today, needsPermission: needsPermission, onRequestPermission: onRequestPermission, onClick: onOpenDetails)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            shape.fill(LinearGradient(
                colors: dark ? [Color(argb: 0xFF16224A), Color(argb: 0xFF0F1829)] : [Color(argb: 0xFFE9EEFF), Color(argb: 0xFFFFFFFF)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
        )
        .clipShape(shape)
        .stepUpRim(shape, .surface)
        .accessibilityIdentifier("home-level-card")
    }
}

private struct LevelRow: View {
    let level: RunnerLevel
    let onClick: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 24).fill(scheme == .dark ? Color(argb: 0xFF24336A) : Color(argb: 0xFFDCE4FF))
                    BundleArt(name: "home_level_pup")
                        .frame(width: 76 * 0.84, height: 76 * 0.9 - 2)
                        .padding(.bottom, 2)
                }
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(L("rl_info_title")).ktext(14, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                        Text(verbatim: "Lv.\(level.level)")
                            .font(StepUpFont.number(28))
                            .foregroundStyle(StepUpColors.label)
                            .lineLimit(1)
                            .accessibilityIdentifier("home-runner-level-value")
                    }
                    Spacer().frame(height: 8)
                    RoundBar(fraction: level.progress,
                             fill: AnyShapeStyle(LinearGradient(colors: [LevelCardInk.violet, LevelCardInk.violetSoft], startPoint: .leading, endPoint: .trailing)),
                             track: LevelCardInk.track, height: 8)
                    Spacer().frame(height: 6)
                    Text(level.stepsToNext.map { L("rl_card_to_next", RunGrouped.text($0)) } ?? L("rl_card_max"))
                        .ktext(12)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                        .lineLimit(1)
                        .accessibilityIdentifier("home-runner-level-next")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 6)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(StepUpColors.accentText)
                    .frame(width: 20, height: 20)
            }
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("hc1_level_open"))
        .accessibilityIdentifier("home-runner-level")
    }
}

private struct EarnTile: View {
    let earn: HomeEarnTime
    let onClick: () -> Void

    var body: some View {
        HomeTile(systemImage: "timer", title: L("hc1_earn_left"), onClick: onClick) {
            let minutes = earn.minutesLeft
            BigNumber(value: minutes.map(String.init) ?? "—", unit: minutes == nil ? nil : L("hc1_min_unit"))
                .accessibilityIdentifier("home-earn-time-value")
            Spacer().frame(height: 8)
            RoundBar(fraction: minutes == nil ? 0 : earn.fraction, fill: AnyShapeStyle(LevelCardInk.energy), track: LevelCardInk.track, height: 9)
            Spacer().frame(height: 6)
            if let foot = foot(minutes) {
                Text(foot).ktext(12).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(2)
                    .accessibilityIdentifier("home-earn-time-foot")
            }
        }
        .accessibilityIdentifier("home-earn-time")
    }

    private func foot(_ minutes: Int?) -> String? {
        if minutes == 0 { return L("hc1_refill") }
        if minutes != nil, let daily = earn.dailyMinutes { return L("hc1_daily_minutes", daily) }
        return nil
    }
}

private struct StepsTile: View {
    let today: HomeTodaySteps
    let needsPermission: Bool
    let onRequestPermission: () -> Void
    let onClick: () -> Void

    var body: some View {
        HomeTile(systemImage: "figure.walk", title: L("home_total_steps"), onClick: onClick) {
            BigNumber(value: today.steps.map { RunGrouped.text($0) } ?? "—", unit: nil)
                .accessibilityIdentifier("home-steps-value")
            Spacer().frame(height: 8)
            let goal = today.goal.flatMap { $0 > 0 ? $0 : nil }
            let fraction = (today.steps != nil && goal != nil) ? min(1, max(0, Double(today.steps!) / Double(goal!))) : 0
            RoundBar(fraction: fraction, fill: AnyShapeStyle(LevelCardInk.steps), track: LevelCardInk.track, height: 9)
            Spacer().frame(height: 6)
            if needsPermission {
                Button(action: onRequestPermission) {
                    Text(L("perm_allow")).ktext(12, .bold).foregroundStyle(StepUpColors.accentText)
                }
                .accessibilityIdentifier("home-permission")
            } else if let goal {
                Text(L("home_goal_short", RunGrouped.text(goal))).ktext(12).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                    .accessibilityIdentifier("home-steps-goal")
            }
        }
        .accessibilityLabel(L("home_open_details"))
        .accessibilityIdentifier("home-steps")
    }
}

private struct HomeTile<Content: View>: View {
    let systemImage: String
    let title: String
    let onClick: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: 18)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: systemImage).font(.system(size: 13)).foregroundStyle(StepUpColors.secondaryLabel).frame(width: 15, height: 15)
                Text(title).ktext(13, .semibold).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // 누를 수 있다는 표시(2026-12-09 테스터 "칸을 누를 수 있는지 몰랐다") — 두 칸 모두 파란 ›
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(StepUpColors.accentText)
                    .frame(width: 20, height: 20)
            }
            Spacer().frame(height: 4)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(shape.fill(dark ? Color.white.opacity(0.06) : Color(argb: 0xFFF2F5FB)))
        .overlay { if !dark { shape.stroke(Color(argb: 0x0F10192C), lineWidth: 1) } }
        .contentShape(shape)
        .onTapGesture(perform: onClick)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

private struct BigNumber: View {
    let value: String
    let unit: String?

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            Text(value).font(StepUpFont.number(32)).foregroundStyle(StepUpColors.label).lineLimit(1).fixedSize()
            if let unit {
                Text(unit).ktext(14, .semibold).foregroundStyle(StepUpColors.secondaryLabel).padding(.bottom, 5)
            }
        }
    }
}

// MARK: - 지금 신은 신발(안드로이드 HomeShoeCard.kt)

/// 다음 러닝에 쓸 아이템 줄 — 고른 것이 있으면 그것, 없으면 가방에 든 러닝 아이템 수, 그것도 없으면 줄을 두지 않는다
enum HomeRunItem: Equatable {
    case picked(ItemKind)
    case owned(Int)

    static func of(bag: Bag?, picks: Set<ItemKind>) -> HomeRunItem? {
        if let picked = picks.sorted(by: { $0.rawValue < $1.rawValue }).first(where: { bag == nil || bag!.qty($0) > 0 }) { return .picked(picked) }
        let owned = (bag?.items ?? []).filter { $0.kind.runPick }.reduce(0) { $0 + $1.qty }
        return owned > 0 ? .owned(owned) : nil
    }
}

let repairOrange = Color(argb: 0xFFFF7A1A)

struct HomeShoeSection: View {
    let shoe: ServerSneaker?
    let name: String?
    let v5: StatV5Snapshot.Shoe?
    let urgent: Bool
    let runItem: HomeRunItem?
    let rules: RunShoeRules
    let onOpenShoe: () -> Void
    let onRepair: () -> Void
    let onOpenItems: () -> Void
    let onOpenShoes: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if let shoe {
                card(shoe)
            } else {
                Button(action: onOpenShoes) {
                    HStack(spacing: 0) {
                        Text(L("v12_home_shoe_none")).ktext(15).foregroundStyle(StepUpColors.secondaryLabel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(L("v12_home_shoe_pick")).ktext(15, .bold).foregroundStyle(StepUpColors.accentText)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(StepUpColors.accentText)
                            .frame(width: 20, height: 20)
                    }
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.card))
                    .stepUpRim(RoundedRectangle(cornerRadius: 22), .surface)
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("home-shoe-none")
            }
        }
        .accessibilityIdentifier("home-shoe")
    }

    private func card(_ shoe: ServerSneaker) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                Button(action: onOpenShoe) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 0) {
                            Text(name ?? "").ktext(22, .extraBold).foregroundStyle(StepUpColors.label).lineLimit(2)
                            Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(StepUpColors.secondaryLabel).frame(width: 22, height: 22)
                        }
                        Spacer().frame(height: 8)
                        HStack(spacing: 8) {
                            ShoeGradeBadge(rarity: shoe.rarity)
                            Text(verbatim: "Lv.\(shoe.level)").ktext(14, .bold).foregroundStyle(StepUpColors.secondaryLabel)
                                .accessibilityIdentifier("home-shoe-level")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home-shoe-name")
                Spacer().frame(width: 8)
                ZStack(alignment: .bottom) {
                    Capsule().fill(Color.black.opacity(scheme == .dark ? 0.35 : 0.10)).frame(width: 96, height: 10).padding(.bottom, 6)
                    ShoeImage(shoe).frame(height: 84).frame(maxHeight: .infinity, alignment: .center)
                }
                .frame(width: 132, height: 92)
                .accessibilityIdentifier("home-shoe-art")
            }
            Spacer().frame(height: 16)
            ShoeStatRows(shoe: shoe, v5: v5, urgent: urgent, rules: rules, durabilityAsLife: true,
                         trailing: shoe.missingDurability > 0 ? AnyView(RepairChip(urgent: urgent, onClick: onRepair)) : nil)
                .accessibilityIdentifier("home-shoe-durability")
            if let runItem {
                Spacer().frame(height: 16)
                Rectangle().fill(StepUpColors.separator).frame(height: 1)
                RunItemLine(item: runItem, onClick: onOpenItems)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .background(shape.fill(StepUpColors.card))
        .clipShape(shape)
        .stepUpRim(shape, .surface)
    }
}

/// 수리 칩(안드로이드 `V12RepairChip`) — 러닝 홈 신발 카드 · 결과의 신발 칸
struct RepairChip: View {
    let urgent: Bool
    var tag = "home-shoe-repair"
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 5) {
                Image(systemName: "wrench.adjustable").font(.system(size: 13))
                Text(L("v12_repair_short")).ktext(14, .bold)
            }
            .foregroundStyle(urgent ? repairOrange : StepUpColors.label)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 14).fill(urgent ? repairOrange.opacity(0.14) : StepUpColors.fill))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier(tag)
    }
}

private struct RunItemLine: View {
    let item: HomeRunItem
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                Text(L("v12_home_run_item")).ktext(15).foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                switch item {
                case .picked(let kind):
                    BundleArt(name: kind.imageName).frame(width: 34, height: 34)
                    Spacer().frame(width: 6)
                    Text(L(kind.nameKey)).ktext(15, .bold).foregroundStyle(StepUpColors.label).lineLimit(1)
                case .owned(let count):
                    Text(L("v12_home_run_item_owned", count)).ktext(15, .bold).foregroundStyle(StepUpColors.label)
                }
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(StepUpColors.secondaryLabel).frame(width: 20, height: 20)
            }
            .frame(minHeight: 44)
            .padding(.top, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home-shoe-item")
    }
}

/// 등급 배지(안드로이드 `ShoeGradeBadge`) — 채운 알약 24 · 흰 글자 12 SemiBold · 양옆 10
struct ShoeGradeBadge: View {
    let rarity: ShoeRarity

    static func fill(_ rarity: ShoeRarity) -> Color {
        switch rarity {
        case .common: return Color(argb: 0xFF596777)
        case .rare: return Color(argb: 0xFF165DDF)
        case .epic: return Color(argb: 0xFF7941C6)
        case .legendary: return Color(argb: 0xFFA96710)
        case .redline: return Color(argb: 0xFFC74143)
        case .finish: return Color(argb: 0xFF128071)
        }
    }

    var body: some View {
        Text(L(rarity.nameKey))
            .font(StepUpFont.sans(12, .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .frame(minHeight: 24)
            .background(Capsule().fill(Self.fill(rarity)))
            .accessibilityIdentifier("tier-badge-\(rarity.rawValue.lowercased())")
    }
}

/// 능력치 줄(안드로이드 `ShoeStatRows` 넓은 모양) — 효율 · 착화감 · 내구도(러닝 홈은 "신발 수명 N%") · 5판이면 행운
struct ShoeStatRows: View {
    let shoe: ServerSneaker
    let v5: StatV5Snapshot.Shoe?
    let urgent: Bool
    let rules: RunShoeRules
    var durabilityAsLife = false
    var only: Set<String> = ["efficiency", "comfort", "durability"]
    var trailing: AnyView?

    static let efficiencyColor = Color(argb: 0xFF3D74FA)
    static let comfortColor = Color(argb: 0xFF8B5CF6)
    static let luckColor = Color(argb: 0xFF22C55E)

    var body: some View {
        let grade = rules.grade(shoe.rarity.rawValue)
        let percent = min(100, max(0, Int(shoe.durabilityPct.rounded(.down))))
        let worn = shoe.durabilityPct <= 0
        VStack(alignment: .leading, spacing: 10) {
            if only.contains("efficiency") {
                let index = RunShoeRules.efficiencyIndex(shoe.efficiencyBps)
                row(L("my_shoes_stat_efficiency"), RunGrouped.text(Int(index.rounded())), StepUpColors.label,
                    fraction: index / RunShoeRules.efficiencyIndex(grade.efficiencyHi), color: Self.efficiencyColor, tag: "efficiency")
            }
            if only.contains("comfort") {
                let index = RunShoeRules.comfortIndex(shoe.comfortBps)
                let value = v5.map { "+" + String(format: "%.1f", $0.comfortPct) + "%" } ?? RunGrouped.text(Int(index.rounded()))
                row(L("sdv_stat_comfort"), value, StepUpColors.label,
                    fraction: index / RunShoeRules.comfortIndex(grade.comfortHi), color: Self.comfortColor, tag: "comfort")
            }
            if only.contains("durability") {
                let value: String = {
                    if v5?.damaged == true { return L("v5_damaged") }
                    if worn { return L("v13_shoe_worn") }
                    if durabilityAsLife || shoe.durabilityMax <= 0 { return "\(percent)%" }
                    return L("v4s_minutes", "\(shoe.minutesLeft) / \(shoe.minutesFull)")
                }()
                let alert = urgent || worn || v5?.damaged == true
                row(L(durabilityAsLife ? "hc1_shoe_life" : "sdv_stat_durability"), value, alert ? StepUpColors.live : StepUpColors.label,
                    fraction: shoe.durabilityMax > 0 ? Double(shoe.durabilityNow) / Double(shoe.durabilityMax) : Double(percent) / 100,
                    color: (urgent || percent < 30) ? repairOrange : StepUpColors.secondaryLabel.opacity(0.85), tag: "durability", trailing: trailing)
            }
            if let v5, only.count > 1 {
                row(L("v5_stat_luck"), String(format: "%.0f", v5.luck), StepUpColors.label, fraction: v5.luck / 100, color: Self.luckColor, tag: "luck")
            }
        }
    }

    private func row(_ label: String, _ value: String, _ valueColor: Color, fraction: Double, color: Color, tag: String, trailing: AnyView? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 0) {
                Text(label).ktext(15, .semibold).foregroundStyle(StepUpColors.label).frame(maxWidth: .infinity, alignment: .leading)
                Text(value).ktext(15, .bold).foregroundStyle(valueColor).accessibilityIdentifier("shoe-stat-\(tag)-value")
                if let trailing {
                    Spacer().frame(width: 8)
                    trailing
                }
            }
            RoundBar(fraction: fraction, fill: AnyShapeStyle(color), track: StepUpColors.fill, height: 5)
        }
        .accessibilityIdentifier("shoe-stat-\(tag)")
    }
}

// MARK: - 스댕이(안드로이드 pup/PupSoon.kt)

private let bannerBlue = Color(argb: 0xFF2E62D9)
private let bannerNight = Color(argb: 0xFF3A3F8F)

/// 스댕이 키우기 배너 — 왼쪽 글(제목 ›, 두 줄), 오른쪽은 그림 속 스댕이(3.1 : 1)
struct PupBanner: View {
    let onClick: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: 22)
        Button(action: onClick) {
            Color.clear
                .aspectRatio(3.1, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .background(dark ? bannerNight : bannerBlue)
                .overlay {
                    BundleArt(name: dark ? "pup_banner_night" : "pup_banner_day", mode: .fill)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                }
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 0) {
                                Text(L("pup_title")).ktext(22, .extraBold).foregroundStyle(.white).lineLimit(1).fixedSize()
                                Image(systemName: "chevron.right").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                            }
                            Text(L("pup_banner_body")).ktext(13, .medium, line: 18).foregroundStyle(.white.opacity(0.86)).lineLimit(2)
                        }
                        .padding(.leading, 20)
                        .padding(.trailing, 4)
                        .frame(width: proxy.size.width * 0.62, height: proxy.size.height, alignment: .leading)
                    }
                }
                .clipShape(shape)
                .shadow(color: dark ? .clear : bannerBlue.opacity(0.35), radius: 10, y: 4)
                .contentShape(shape)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("pup_banner_cd"))
        .accessibilityIdentifier("pup-banner")
    }
}

/// "준비 중" 팝업 — 방석 위 스댕이 그림 · 준비 중 칩 · 제목 · 글 · 주 버튼 하나(확인)
struct PupSoonDialog: View {
    let onDismiss: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let card = dark ? Color(argb: 0xFF172236) : Color.white
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                BundleArt(name: "pup_soon_cushion", mode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .clipped()
                LinearGradient(colors: [.clear, card], startPoint: .top, endPoint: .bottom).frame(height: 36)
            }
            .aspectRatio(2.2, contentMode: .fit)
            VStack(spacing: 0) {
                Text(L("pup_soon_chip")).ktext(13, .bold).foregroundStyle(bannerBlue)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Capsule().fill(bannerBlue.opacity(dark ? 0.22 : 0.1)))
                    .accessibilityIdentifier("pup-soon-chip")
                Spacer().frame(height: 12)
                Text(L("pup_soon_title")).ktext(21, .extraBold).foregroundStyle(dark ? .white : Color(argb: 0xFF111A2E))
                    .multilineTextAlignment(.center).accessibilityIdentifier("pup-soon-title")
                Spacer().frame(height: 10)
                Text(L("pup_soon_body")).ktext(15, line: 22).foregroundStyle(dark ? Color(argb: 0xFFB7C1D6) : Color(argb: 0xFF5A6478))
                    .multilineTextAlignment(.center)
                Spacer().frame(height: 22)
                PrimaryButton(title: L("pup_soon_ok"), arrow: false, action: onDismiss).accessibilityIdentifier("pup-soon-ok")
            }
            .padding(.horizontal, 24)
            .padding(.top, 6)
            .padding(.bottom, 22)
        }
        .frame(maxWidth: 380)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .padding(.horizontal, 28)
        .accessibilityIdentifier("pup-soon")
    }
}

extension Color {
    init(argb: UInt32) { self.init(uiColor: UIColor(argb: argb)) }
}
