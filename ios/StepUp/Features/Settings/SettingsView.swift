import StoreKit
import SwiftUI

/// 설정 첫 화면 3판(안드로이드 `SettingsHomeScreen` · `SettingsHomeContent`, main) — 네 묶음:
/// 러닝(하루 러닝 목표 · 알림 · 개인정보와 앱 권한) · 앱(언어 · 화면 테마 · 소리, 진동, 동작) · 계정(연결된 계정 · 베타 초대 코드 — 만들 수 있는 사람만,
/// 친구 초대는 `InviteFeature.ENABLED` false 라 없음) · 도움(도움말과 문의 · 업데이트 내역 · StepUp 평가하기), 맨 아래 판.
/// 데모 줄은 켜 둔 사람만(iOS 는 데모가 없어 늘 없음) · 시험 판 줄 · 블록체인 줄은 스토어 판에 없다.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var canIssueCodes = false
    @State private var goalOpen = false
    @State private var route: Route?
    @AppStorage(AccountPrefs.Key.themeMode) private var themeRaw = ThemeMode.system.rawValue

    enum Route: Hashable { case notifications, privacy, language, theme, experience, connected, betaCodes, support, updates }

    var body: some View {
        SettingsHomeContent(
            goal: model.run.home.rewards?.goal,
            google: AccountAPI(service: model.service).signedInWithGoogle,
            apple: AccountAPI(service: model.service).signedInWithApple,
            canIssue: canIssueCodes,
            theme: ThemeMode.of(themeRaw),
            version: model.service.config.marketingVersion,
            onOpen: { route = $0 },
            onGoal: { goalOpen = true },
            onRate: rate
        )
        .navigationDestination(item: $route) { route in
            switch route {
            case .notifications: NotificationSettingsView()
            case .privacy: PrivacySettingsView()
            case .language: LanguageSettingsView()
            case .theme: ThemeSettingsView()
            case .experience: ExperienceSettingsView()
            case .connected: ConnectedAccountsView()
            case .betaCodes: BetaCodesView()
            case .support: SupportView()
            case .updates: PatchNotesView()
            }
        }
        .sheet(isPresented: $goalOpen) {
            DailyGoalSheet().presentationDetents([.medium, .large])
        }
        .task {
            canIssueCodes = await AccountAPI(service: model.service).betaCodeStatus()?.canIssue ?? false
        }
    }

    /// StepUp 평가하기 — App Store 의 이 앱 리뷰 쓰는 곳(안드로이드는 Play 스토어). 앱 번호가 아직 없으면 시스템 리뷰 요청
    private func rate() {
        if let url = ReviewRequest.writeReviewURL(appStoreID: model.service.config.appStoreID) {
            openURL(url)
        } else if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            AppStore.requestReview(in: scene)
        }
    }

    static var mailURL: URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = L("support_email")
        parts.queryItems = [URLQueryItem(name: "subject", value: L("set_mail_subject"))]
        return parts.url
    }
}

/// 설정 첫 화면 그림 — 상태 없음(화면 캡처가 바로 그린다). [goal] 은 읽기 전 nil
struct SettingsHomeContent: View {
    let goal: Int?
    let google: Bool
    var apple = false
    let canIssue: Bool
    let theme: ThemeMode
    let version: String
    var onOpen: (SettingsView.Route) -> Void = { _ in }
    var onGoal: () -> Void = {}
    var onRate: () -> Void = {}

    var body: some View {
        BluePage(title: L("profile_tab_settings")) {
            VStack(spacing: 0) {
                V3GroupLabel(text: L("pv3_group_running"))
                V3Group {
                    V3NavRow(title: L("set_goal"), value: goal.map { L("set_goal_value", Self.grouped($0)) } ?? "—",
                             systemImage: "chart.line.uptrend.xyaxis", tint: .blue, action: onGoal)
                        .accessibilityIdentifier("settings-goal")
                    V3Divider()
                    V3NavRow(title: L("set_notifications"), systemImage: "bell", tint: .violet) { onOpen(.notifications) }
                    V3Divider()
                    V3NavRow(title: L("set_privacy"), systemImage: "shield", tint: .green) { onOpen(.privacy) }
                }
            }
            VStack(spacing: 0) {
                V3GroupLabel(text: L("pv3_group_app"))
                V3Group {
                    V3NavRow(title: L("set_language"), value: LanguageSettingsView.currentValue, systemImage: "globe", tint: .blue) { onOpen(.language) }
                    V3Divider()
                    V3NavRow(title: L("set_theme"), value: L(theme.valueKey), systemImage: "moon", tint: .violet) { onOpen(.theme) }
                    V3Divider()
                    V3NavRow(title: L("set_experience"), systemImage: "speaker.wave.2", tint: .amber) { onOpen(.experience) }
                }
            }
            VStack(spacing: 0) {
                V3GroupLabel(text: L("pv3_group_account"))
                V3Group {
                    V3NavRow(title: L("set_connected"), value: google ? "Google" : (apple ? "Apple" : nil), systemImage: "person", tint: .gray) {
                        onOpen(.connected)
                    }
                    if canIssue {
                        V3Divider()
                        V3NavRow(title: L("beta_codes_title"), systemImage: "ticket", tint: .blue) { onOpen(.betaCodes) }
                    }
                }
            }
            VStack(spacing: 0) {
                V3GroupLabel(text: L("pv3_group_help"))
                V3Group {
                    V3NavRow(title: L("set_support"), systemImage: "questionmark.circle", tint: .green) { onOpen(.support) }
                    V3Divider()
                    V3NavRow(title: L("pn_settings_row"), systemImage: "arrow.down.app", tint: .violet) { onOpen(.updates) }
                    V3Divider()
                    V3NavRow(title: L("review_settings_row"), systemImage: "star", tint: .amber, action: onRate)
                }
            }
            HStack(spacing: 8) {
                Text(L("about_version")).runText(14, .medium).foregroundStyle(StepUpColors.tertiaryLabel)
                Text("StepUp \(version)").runText(14, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .padding(.top, 6)
            .accessibilityElement(children: .combine)
        }
    }

    static func grouped(_ n: Int) -> String { n.formatted(.number.locale(Locale(identifier: "en_US"))) }
}

extension ThemeMode {
    /// 설정 줄의 값(안드로이드 `themeValue` — 기기 설정은 "기기 설정 따르기")
    var valueKey: String {
        switch self {
        case .system: return "set_follow_device"
        case .dark: return "set_theme_dark"
        case .light: return "set_theme_light"
        }
    }
}

// MARK: - 하루 러닝 목표

/// 하루 러닝 목표 시트(안드로이드 `DailyGoalSheet`) — 큰 숫자와 − · + 한 단계. 누를 때마다 바로 저장(마지막 값이 남는다), 못 하면 저장된 값으로 되돌림
struct DailyGoalSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var shown: Int?
    @State private var failed = false
    @State private var saveTask: Task<Void, Never>?

    var body: some View {
        let home = model.run.home
        let current = shown ?? home.rewards?.goal
        StepUpSheet(title: L("set_goal")) {
            GoalSheetBody(current: current, rule: home.goalRule, note: note(home), failed: failed,
                          onMinus: { change(-home.goalRule.step) }, onPlus: { change(home.goalRule.step) })
        } actions: {
            PrimaryButton(title: L("common_ok"), arrow: false) { dismiss() }.accessibilityIdentifier("goal-close")
        }
    }

    private func note(_ home: RunHomeModel) -> String {
        if failed { return L("set_goal_save_failed") }
        guard let state = home.rewards else { return L("set_goal_note") }
        if state.day != RunGameDay.of(RunController.nowMs()) { return L("dr_goal_rule") }
        if let next = state.goalNext { return L("dr_goal_next_saved", SettingsHomeContent.grouped(next), SettingsHomeContent.grouped(state.goal)) }
        if state.rewardStepsToday > 0 { return L("dr_goal_from_tomorrow_today", SettingsHomeContent.grouped(state.goal)) }
        return L("dr_goal_from_today")
    }

    private func change(_ delta: Int) {
        let home = model.run.home
        guard let base = shown ?? home.rewards?.goal else { return }
        let next = home.goalRule.fit(base + delta)
        guard next != base else { return }
        shown = next
        saveTask?.cancel()
        saveTask = Task {
            let saved = await home.setGoal(next)
            guard !Task.isCancelled else { return }
            if let saved {
                failed = false
                if saved != next { shown = saved }
            } else {
                failed = true
                shown = home.rewards?.goal
            }
        }
    }
}

/// 목표 시트 본문 — − (64 원) · 큰 숫자(62) · + (파란 64 원), 거리로 · 채우면 두 칸, 아래 안내 한 줄
struct GoalSheetBody: View {
    let current: Int?
    let rule: RunShoeRules.Goal
    let note: String
    let failed: Bool
    var onMinus: () -> Void = {}
    var onPlus: () -> Void = {}

    /// 안드로이드 `RewardEconomy.STRIDE_METERS` · `GOAL_BONUS_PER_1K`
    static let strideMeters = 0.762
    static let goalBonusPer1k = 2.5

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                step("−", enabled: (current ?? 0) > rule.min && current != nil, primary: false, action: onMinus)
                    .accessibilityLabel(L("set_goal_decrease", SettingsHomeContent.grouped(rule.step)))
                VStack(spacing: 0) {
                    Text(current.map(SettingsHomeContent.grouped) ?? "—").numberText(62).foregroundStyle(StepUpColors.label).lineLimit(1)
                    Text(L("set_goal_steps")).runText(17, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                }
                .frame(maxWidth: .infinity)
                step("+", enabled: current != nil && (current ?? 0) < rule.max, primary: true, action: onPlus)
                    .accessibilityLabel(L("set_goal_increase", SettingsHomeContent.grouped(rule.step)))
            }
            HStack(spacing: 12) {
                fact(L("pv3_goal_as_distance"), current.map { String(format: "%.1f", Double($0) * Self.strideMeters / 1000) }, "km",
                     prefix: L("pv3_about"))
                fact(L("pv3_goal_when_met"), current.map { "+" + Self.supText(Double($0) / 1000 * Self.goalBonusPer1k) }, "SUP")
            }
            .padding(.top, 6)
            Text(note).runText(15, failed ? .semibold : .medium)
                .foregroundStyle(failed ? RunTone.dangerText : StepUpColors.secondaryLabel)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("goal-note")
        }
    }

    private func step(_ label: String, enabled: Bool, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).runText(32, .bold)
                .foregroundStyle(!enabled ? StepUpColors.tertiaryLabel : (primary ? .white : StepUpColors.label))
                .frame(width: 64, height: 64)
                .background(Circle().fill(!enabled ? StepUpColors.fill.opacity(0.6) : (primary ? StepUpColors.primary : StepUpColors.fill)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func fact(_ label: String, _ value: String?, _ unit: String, prefix: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).runText(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if let prefix, value != nil { Text(prefix).runText(19, .bold).foregroundStyle(StepUpColors.label).padding(.trailing, 6) }
                V3Number(value: value ?? "—", unit: value == nil ? nil : unit, size: 26, unitSize: 15)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20).fill(StepUpColors.fillSecondary))
        .accessibilityElement(children: .combine)
    }

    /// 안드로이드 `DailyRewardsBar.supText` — 소수 둘째 자리 아래로, 뒤 0 없음
    static func supText(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let down = ((value * 10_000).rounded() / 10_000 * 100).rounded(.down) / 100
        return down.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_US")))
    }
}

/// 리뷰 요청(가이드라인 5.6.1) — 때는 안드로이드 `ReviewPrompt` 그대로, 띄우는 것은 시스템(`requestReview`).
enum ReviewRequest {
    static func writeReviewURL(appStoreID: String) -> URL? {
        guard AppStoreLink.isReal(appStoreID) else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review")
    }

    static func shouldAskAfterRun(runs: Int, confirmed: Bool, today: Int64 = AccountPrefs.epochDay()) -> Bool {
        ReviewPrompt.afterRun(lastShownDay: AccountPrefs.int64(AccountPrefs.Key.reviewShownDay), today: today, runs: runs, confirmed: confirmed)
    }

    static func shouldAskOnHome(running: Bool, today: Int64 = AccountPrefs.epochDay()) -> Bool {
        ReviewPrompt.onHome(
            lastShownDay: AccountPrefs.int64(AccountPrefs.Key.reviewShownDay),
            today: today,
            firstOpenDay: AccountPrefs.int64(AccountPrefs.Key.reviewFirstDay),
            openDays: Int(AccountPrefs.int64(AccountPrefs.Key.reviewOpenDays) ?? 0),
            running: running
        )
    }

    static func markShown(today: Int64 = AccountPrefs.epochDay()) {
        AccountPrefs.set(today, AccountPrefs.Key.reviewShownDay)
    }
}
