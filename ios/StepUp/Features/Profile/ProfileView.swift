import SwiftUI

/// 내 정보 탭 — 안드로이드 `ProfileScreen` + 앱 셸 머리(`MainHeader` — 내 정보는 로고 · 설정 톱니) + `ProfileHome` 3판.
/// 화면 그림은 [ProfileHomeContent](상태 없음 — 화면 캡처가 바로 그린다), 서버 · 이 폰 값은 [ProfileModel].
struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @State private var profile = ProfileModel()
    @State private var achievements = AchievementsModel()
    @State private var path: [Route] = []
    @State private var showLevel = false

    enum Route: Hashable { case settings, edit, inbox, achievements, wallet }

    var body: some View {
        NavigationStack(path: $path) {
            ProfileHomeContent(
                profile: profile,
                achievements: achievements.loaded ? (achievements.unlockedCount, achievements.list.count) : nil,
                onAchievements: { path.append(.achievements) },
                onWallet: { path.append(.wallet) },
                onSettings: { path.append(.settings) },
                onEdit: { path.append(.edit) },
                onLevel: { showLevel = true },
                onRecords: { LinkRouter.shared.open(.records) },
                onRun: { LinkRouter.shared.open(.record($0)) }
            )
            .refreshable { await profile.reload(service: model.service, shoes: model.shoes) }
            .task {
                await profile.reload(service: model.service, shoes: model.shoes)
                await achievements.load(model: model)
            }
            .onChange(of: model.run.result?.serverSessionId) { _, _ in
                profile.loadLocal(owner: model.service.currentUserID)
            }
            .toolbar(.hidden, for: .navigationBar)
            // 머리의 알림 종(어느 탭이든) — 알림함은 내 정보 아래
            .onAppear { openLink(LinkRouter.shared.pending) }
            .onChange(of: LinkRouter.shared.pending) { _, link in openLink(link) }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .settings: SettingsView()
                case .edit: ProfileEditView()
                case .inbox: InboxView(onOpenSettings: { path.append(.settings) })
                case .achievements: AchievementsView()
                case .wallet: WalletView()
                }
            }
            .sheet(isPresented: $showLevel) {
                if let level = profile.runnerLevel {
                    RunnerLevelSheet(level: level).presentationDetents([.large])
                }
            }
        }
        .environment(profile)
        .environment(achievements)
    }

    private func openLink(_ link: AppLink?) {
        guard link == .inbox else { return }
        LinkRouter.shared.consume()
        path = [.inbox]
    }
}

/// 내 정보 첫 화면 그림(안드로이드 `ProfileHome` — 머리 · 사진 줄 · 파란 빗금 카드 · 지갑 칸 · 최근 러닝)
struct ProfileHomeContent: View {
    let profile: ProfileModel
    /// 캡처용 — 머리 종의 안 읽은 알림 수
    var unread: Int?
    /// 업적(모은 수, 전체) — 모르면 nil("—")
    var achievements: (Int, Int)?
    var onAchievements: () -> Void = {}
    /// 지갑 칸 → 지갑(안드로이드 `onOpenWallet`)
    var onWallet: () -> Void = {}
    var onSettings: () -> Void = {}
    var onEdit: () -> Void = {}
    var onLevel: () -> Void = {}
    var onRecords: () -> Void = {}
    var onRun: (Int64) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            MainHeader(onSettings: onSettings, unread: unread)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ProfileRow(profile: profile, onEdit: onEdit, onLevel: onLevel).padding(.top, 10)
                    RecordCard(records: profile.records, weekMeters: profile.weekMeters).padding(.top, 18)
                    HStack(spacing: 12) {
                        WalletTile(balance: profile.loaded ? profile.balance : nil, action: onWallet)
                        AchievementTileHome(value: achievements, action: onAchievements)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
                    RecentRuns(recent: profile.recent, onRecords: onRecords, onRun: onRun).padding(.top, 22)
                }
                .padding(.horizontal, V3.gutter)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
        }
        .background(RunTone.screen.ignoresSafeArea())
    }
}

/// 앱 셸 머리(내 정보) — 높이 52, 왼쪽 워드마크(115 × 20), 오른쪽 알림 종(빨간 점) · 회색 원 36(설정 톱니). 왼쪽 20 · 오른쪽 8
struct MainHeader: View {
    var onSettings: () -> Void
    /// 캡처용 — 안 읽은 알림 수를 정해 둔다
    var unread: Int?

    var body: some View {
        HStack(spacing: 0) {
            Image("Wordmark").resizable().scaledToFit().frame(width: 115, height: 20, alignment: .leading)
                .accessibilityLabel("StepUp")
            Spacer()
            HeaderBell(red: true, unread: unread)
            Button(action: onSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(StepUpColors.label)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(StepUpColors.fill))
                    .overlay(Circle().stroke(StepUpColors.rimControl, lineWidth: StepUpMetrics.rimWidth))
                    .frame(width: 48, height: 48)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("profile_tab_settings"))
            .accessibilityIdentifier("header-settings")
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .frame(minHeight: 52)
    }
}

/// 사진(84) · 이름(27 ExtraBold) · 연필(22), 아래 러너 레벨 줄
private struct ProfileRow: View {
    let profile: ProfileModel
    let onEdit: () -> Void
    let onLevel: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button(action: onEdit) {
                ProfileAvatar(face: profile.face, size: 84).shadow(color: .black.opacity(0.10), radius: 5, y: 2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("profile_row_edit"))
            VStack(alignment: .leading, spacing: 8) {
                Button(action: onEdit) {
                    HStack(spacing: 8) {
                        Text(profile.nickname.isEmpty ? L("me_default_name") : profile.nickname)
                            .font(StepUpFont.sans(27, .extraBold)).tracking(27 * -0.03)
                            .foregroundStyle(StepUpColors.label).lineLimit(1).truncationMode(.tail)
                        Image(systemName: "pencil").font(.system(size: 19, weight: .medium))
                            .foregroundStyle(StepUpColors.tertiaryLabel).frame(width: 22, height: 22)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-edit")
                if let level = profile.runnerLevel {
                    Button(action: onLevel) { LevelLine(level: level) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("profile-runner-level")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 88)
    }
}

/// 프로필 사진 — 고른 것(내 사진 · 기본 이미지), 아니면 신은 신발(옅은 원 위), 없으면 빈 원. 둘레 4(어둡게 #20283D · 밝게 흰색)
struct ProfileAvatar: View {
    let face: ProfileFace
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(StepUpColors.pair(light: 0xFFEAF0FF, dark: 0xFF18213A))
            switch face {
            case .photo(let image): Image(uiImage: image).resizable().scaledToFill()
            case .emoji(let emoji): Text(emoji).font(.system(size: size * 0.42))
            case .shoe(let shoe): ShoeImage(shoe).padding(size * 0.1)
            case .empty: EmptyView()
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF20283D), lineWidth: 4))
        .accessibilityLabel(L("pe_photo_cd"))
    }
}

/// "Lv.3" 보라 칩(19) · 보라 막대(8) · "4,200 / 10,000"(17)
private struct LevelLine: View {
    let level: RunnerLevel

    var body: some View {
        HStack(spacing: 10) {
            Text("Lv.\(level.level)").numberText(19).foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 4)
                .background(Capsule().fill(RunnerLevelSheet.violet))
            LevelBar(progress: level.progress, track: StepUpColors.fill, fill: RunnerLevelSheet.violet, height: 8)
            if let into = level.intoLevel {
                (Text(Self.steps(into.into)).foregroundStyle(StepUpColors.secondaryLabel)
                    + Text(" / \(Self.steps(into.span))").foregroundStyle(StepUpColors.tertiaryLabel))
                    .numberText(17).lineLimit(1).fixedSize()
            }
        }
        .frame(minHeight: 40)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    static func steps(_ n: Int64) -> String { n.formatted(.number.locale(Locale(identifier: "en_US"))) }
}

struct LevelBar: View {
    let progress: Double
    let track: Color
    let fill: Color
    let height: CGFloat

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height / 2).fill(track)
                RoundedRectangle(cornerRadius: height / 2).fill(fill).frame(width: geo.size.width * min(1, max(0, progress)))
            }
        }
        .frame(height: height)
    }
}

/// 파란 빗금 카드 — 지금까지 달린 거리(68) · 러닝 수 · 이번 주(24), 오른쪽 달리는 스댕이 원(122, 흰 둘레 5)
private struct RecordCard: View {
    let records: ProfileModel.Records
    let weekMeters: Double?

    var body: some View {
        StripedBlueCard {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("profile_distance_hero")).runText(17, .semibold).foregroundStyle(V3.stripeLabel)
                    switch records {
                    case .failed:
                        Text(L("me_path_failed")).runText(18, .bold).foregroundStyle(.white).padding(.top, 12)
                    case .loading:
                        V3Number(value: "—", color: .white, unitColor: .white, size: 68, unitSize: 24).padding(.top, 2)
                        Text(L("me_path_loading")).runText(14, .medium).foregroundStyle(V3.stripeLabel).padding(.top, 10)
                    case .ready(let meters, let runs):
                        V3Number(value: Self.km1(meters), unit: "km", color: .white, unitColor: .white, size: 68, unitSize: 24)
                            .padding(.top, 2)
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 22) { stats(runs) }
                            VStack(alignment: .leading, spacing: 6) { stats(runs) }
                        }
                        .padding(.top, 12)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PupBadge(size: 122)
            }
            .padding(.leading, 24)
            .padding(.trailing, 16)
            .padding(.vertical, 22)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile-record-card")
    }

    @ViewBuilder private func stats(_ runs: Int) -> some View {
        stat(L("pv3_runs"), "\(runs)", L("pv3_unit_times"))
        if let weekMeters { stat(L("pv3_this_week"), String(format: "%.2f", weekMeters / 1000), "km") }
    }

    private func stat(_ label: String, _ value: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).runText(16, .semibold).foregroundStyle(V3.stripeLabel)
            V3Number(value: value, unit: unit, color: .white, unitColor: V3.stripeLabel, size: 24, unitSize: 14)
        }
    }

    /// "42.3" · 천 단위 쉼표(안드로이드 "%,.1f")
    static func km1(_ meters: Double) -> String {
        (meters / 1000).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US")))
    }
}

/// 달리는 스댕이 원 — 그림 폭의 78% 정사각형(가로 50% · 세로 58% 가운데)을 흰 둘레 5 원에
private struct PupBadge: View {
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            if let image = BundleImage.named(scheme == .dark ? "home_pup_night" : "home_pup_track"), let cg = image.cgImage {
                let w = CGFloat(cg.width), h = CGFloat(cg.height)
                let side = min(w * 0.78, h)
                let x = min(max(0, w * 0.5 - side / 2), w - side)
                let y = min(max(0, h * 0.58 - side / 2), h - side)
                if let crop = cg.cropping(to: CGRect(x: x, y: y, width: side, height: side)) {
                    Image(uiImage: UIImage(cgImage: crop)).resizable().scaledToFill()
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white, lineWidth: 5))
        .accessibilityHidden(true)
    }
}

/// 지갑 칸 — 색 칸 아이콘(46) · 이름(17 SemiBold) · 큰 숫자(30). 모서리 26, 안쪽 18
private struct WalletTile: View {
    let balance: Double?
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                V3IconTile(systemImage: "wallet.pass", tint: .blue, size: 46)
                Text(L("me_path_wallet")).runText(17, .semibold).foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 14)
                // 읽기 전에 "0 SUP"을 보이면 잔액이 사라진 것처럼 읽힌다
                V3Number(value: balance.map(ProfileHomeContent.sup) ?? "—", unit: balance == nil ? nil : "SUP", size: 30, unitSize: 17)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(18)
            .v3Box(radius: 26)
            .contentShape(RoundedRectangle(cornerRadius: 26))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile-wallet")
    }
}

/// 업적 칸 — 주황 색 칸(트로피) · "업적" · "12 / 100"(읽기 전 "—")
private struct AchievementTileHome: View {
    let value: (Int, Int)?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                V3IconTile(systemImage: "trophy", tint: .amber, size: 46)
                Text(L("v12_achievements")).runText(17, .semibold).foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 14)
                if let value {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("\(value.0)").numberText(30).foregroundStyle(StepUpColors.label)
                        Text(" / \(value.1)").numberText(21).foregroundStyle(StepUpColors.tertiaryLabel)
                    }
                    .padding(.top, 4)
                } else {
                    V3Number(value: "—", size: 30, unitSize: 17).padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(18)
            .v3Box(radius: 26)
            .contentShape(RoundedRectangle(cornerRadius: 26))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile-achievements")
    }
}

extension ProfileHomeContent {
    /// 잔고는 아래로 자른다(안드로이드 `formatSupDown` — 소수 넷째 자리 반올림 뒤 정수로 내림, 천 단위 쉼표)
    static func sup(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let down = ((value * 10_000).rounded() / 10_000).rounded(.down)
        return down.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "en_US")))
    }
}

/// 최근 러닝 셋 — 머리(23 · 전체 보기 ›) · 카드 하나 안의 줄
private struct RecentRuns: View {
    let recent: [ProfileModel.RecentRun]?
    let onRecords: () -> Void
    let onRun: (Int64) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("d26_pf_recent")).font(StepUpFont.sans(23, .extraBold)).tracking(23 * -0.04)
                    .foregroundStyle(StepUpColors.label).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: onRecords) {
                    HStack(spacing: 0) {
                        Text(L("d26_pf_all")).runText(16, .semibold)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).frame(width: 20, height: 20)
                    }
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .padding(.leading, 8)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-records")
            }
            if let recent {
                if recent.isEmpty {
                    Text(L("pf_first_run")).runText(16, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.vertical, 22)
                        .v3Box()
                } else {
                    V3Group {
                        ForEach(Array(recent.enumerated()), id: \.element.id) { index, run in
                            if index > 0 { V3Divider() }
                            RecentRow(run: run) { onRun(run.id) }
                        }
                    }
                }
            }
        }
    }
}

/// 최근 러닝 한 줄 — 종류 칸(혼자 회색 · 크루 보라 · 번개 파랑, 50) · 이름(19 Bold) · 날짜와 시각(15) · 거리(24) · 시간(16)
private struct RecentRow: View {
    let run: ProfileModel.RecentRun
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                V3IconTile(systemImage: icon, tint: tint, size: 50)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).runText(19, .bold).foregroundStyle(StepUpColors.label).lineLimit(1)
                    Text(Self.whenText(run.startedAt)).runText(15, .medium).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 14)
                VStack(alignment: .trailing, spacing: 2) {
                    if run.distanceMeters > 0 {
                        V3Number(value: String(format: "%.2f", run.distanceMeters / 1000), unit: "km", size: 24, unitSize: 15)
                    }
                    Text(Self.clock(run.durationSec)).numberText(16).foregroundStyle(StepUpColors.secondaryLabel)
                }
                .padding(.leading, 8)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(minHeight: 84)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch run.kind {
        case .crew: return run.crewName ?? L("hv3_rec_crew")
        case .flash: return L("hv3_rec_flash")
        case .solo: return L("hv3_rec_solo")
        }
    }

    private var icon: String {
        switch run.kind {
        case .crew: return "person.3.fill"
        case .flash: return "bolt.fill"
        case .solo: return "figure.run"
        }
    }

    private var tint: V3Tint {
        switch run.kind {
        case .crew: return .violet
        case .flash: return .blue
        case .solo: return .gray
        }
    }

    /// "오늘 07:12" · "어제 07:12" · "11월 29일 19:30"(올해가 아니면 연도까지 — pv3_date · pv3_date_year)
    static func whenText(_ startedAt: Int64, now: Date = Date()) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(startedAt) / 1000)
        let calendar = Calendar.current
        let parts = calendar.dateComponents([.year, .hour, .minute], from: date)
        let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        if calendar.isDate(date, inSameDayAs: now) { return L("pv3_today_at", time) }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return L("pv3_yesterday_at", time)
        }
        let sameYear = parts.year == calendar.component(.year, from: now)
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = AndroidDatePattern.ios(L(sameYear ? "pv3_date" : "pv3_date_year"))
        return formatter.string(from: date) + " " + time
    }

    /// 달린 시간 "32:14" · 한 시간 넘으면 "1:05:20"
    static func clock(_ total: Int64) -> String {
        let h = total / 3600, m = total % 3600 / 60, s = total % 60
        return h > 0 ? String(format: "%lld:%02lld:%02lld", h, m, s) : String(format: "%lld:%02lld", m, s)
    }
}

/// 안드로이드 DateTimeFormatter 무늬 → iOS DateFormatter 무늬(작은따옴표 글자는 그대로 — 둘 다 같은 규칙)
enum AndroidDatePattern {
    static func ios(_ pattern: String) -> String { pattern }
}
