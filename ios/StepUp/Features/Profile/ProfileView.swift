import SwiftUI

/// 내 정보 탭(안드로이드 `ProfileScreen` · `ProfileHome` 3판 — docs/redesign/profile-2026-12-01 01).
/// 사진 · 이름 · 연필(프로필 수정) · 러너 레벨 칩과 막대(서버 `runner_me` — 없으면 숨김) → 누적 카드(이 폰의 기록) → 지갑(SUP) →
/// 최근 러닝 셋("전체 보기"는 러닝 탭의 내 기록). 머리 오른쪽 톱니 = 설정.
/// 스토어 판이라 지갑 연결 · 체인 줄은 없다. 업적 · 알림함 · 스댕이(닫힘)는 아직 iOS 에 없다.
struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @State private var profile = ProfileModel()
    @State private var showLevel = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    RecordCard(totals: profile.totals)
                    walletTile
                    recentRuns
                }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .background(StepUpColors.background.ignoresSafeArea())
            .navigationTitle(L("tab_me"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape").font(.system(size: 18, weight: .semibold))
                    }
                    .accessibilityLabel(L("profile_tab_settings"))
                    .accessibilityIdentifier("profile-settings")
                }
            }
            .refreshable { await profile.reload(service: model.service) }
            .task { await profile.reload(service: model.service) }
            .onChange(of: model.run.result?.serverSessionId) { _, _ in
                profile.loadLocal(owner: model.service.currentUserID)
            }
            .sheet(isPresented: $showLevel) {
                if let level = profile.runnerLevel {
                    RunnerLevelSheet(level: level)
                        .presentationDetents([.medium, .large])
                }
            }
        }
        .environment(profile)
    }

    // MARK: - 머리

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            NavigationLink {
                ProfileEditView()
            } label: {
                ProfileAvatar(image: profile.avatar, size: 84)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("profile_row_edit"))

            VStack(alignment: .leading, spacing: 8) {
                NavigationLink {
                    ProfileEditView()
                } label: {
                    HStack(spacing: 8) {
                        Text(profile.nickname.isEmpty ? L("me_default_name") : profile.nickname)
                            .font(StepUpFont.sans(27, .black))
                            .foregroundStyle(StepUpColors.label)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: "pencil").font(.system(size: 18, weight: .semibold)).foregroundStyle(StepUpColors.tertiaryLabel)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-edit")

                if let level = profile.runnerLevel {
                    Button { showLevel = true } label: { LevelLine(level: level) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("profile-runner-level")
                }
            }
        }
        .frame(minHeight: 88)
    }

    // MARK: - 지갑

    private var walletTile: some View {
        HStack(spacing: 14) {
            SettingsIcon(systemImage: "wallet.pass", tint: .blue, size: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("me_path_wallet")).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                // 읽기 전에 "0 SUP"을 보이면 잔액이 사라진 것처럼 읽힌다
                if let balance = profile.balance {
                    NumberWithUnit(value: Self.sup(balance), unit: "SUP")
                } else {
                    NumberWithUnit(value: "—")
                }
            }
            Spacer()
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 26).fill(StepUpColors.card))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(StepUpColors.rim, lineWidth: StepUpMetrics.rimWidth))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile-wallet")
    }

    /// 잔고는 아래로 자른다(안드로이드 `formatSupDown` — 소수 둘째 자리)
    static func sup(_ value: Double) -> String {
        let down = (value * 100).rounded(.down) / 100
        return down.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_US")))
    }

    // MARK: - 최근 러닝

    private var recentRuns: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("d26_pf_recent")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
                Spacer()
                Button {
                    LinkRouter.shared.open(.records)
                } label: {
                    HStack(spacing: 2) {
                        Text(L("d26_pf_all")).stepUpText(StepUpType.smallButton)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(minHeight: 44)
                }
                .accessibilityIdentifier("profile-records")
            }
            if profile.recent.isEmpty {
                Text(L("pf_first_run"))
                    .stepUpText(StepUpType.body)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 22)
                    .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.card))
            } else {
                SettingsGroup {
                    ForEach(Array(profile.recent.enumerated()), id: \.element.id) { index, run in
                        if index > 0 { SettingsDivider() }
                        RecentRunRow(run: run)
                    }
                }
            }
        }
    }
}

/// 프로필 사진 — 이 폰에 고른 사진, 없으면 빈 원(기본 사람 아이콘 · 이니셜을 쓰지 않는다)
struct ProfileAvatar: View {
    let image: UIImage?
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Circle().fill(scheme == .dark ? Color(red: 0x18 / 255, green: 0x21 / 255, blue: 0x3A / 255) : Color(red: 0xEA / 255, green: 0xF0 / 255, blue: 1))
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(scheme == .dark ? Color(red: 0x20 / 255, green: 0x28 / 255, blue: 0x3D / 255) : .white, lineWidth: 4))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .accessibilityLabel(L("pe_photo_cd"))
    }
}

/// 러너 레벨 보라 칩 · 막대 · "걸음 / 레벨 걸음"
private struct LevelLine: View {
    let level: RunnerLevel

    var body: some View {
        HStack(spacing: 10) {
            Text("Lv.\(level.level)")
                .font(StepUpFont.number(19))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Capsule().fill(RunnerLevelSheet.violet))
            LevelBar(progress: level.progress, track: StepUpColors.fill, fill: RunnerLevelSheet.violet, height: 8)
            if let into = level.intoLevel {
                (Text(Self.steps(into.into)).foregroundStyle(StepUpColors.secondaryLabel)
                    + Text(" / \(Self.steps(into.span))").foregroundStyle(StepUpColors.tertiaryLabel))
                    .font(StepUpFont.number(17))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
    }

    static func steps(_ n: Int64) -> String {
        n.formatted(.number.locale(Locale(identifier: "en_US")))
    }
}

struct LevelBar: View {
    let progress: Double
    let track: Color
    let fill: Color
    let height: CGFloat

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: geo.size.width * min(1, max(0, progress)))
            }
        }
        .frame(height: height)
    }
}

/// 누적 카드 — 지금까지 달린 거리 · 러닝 수 · 이번 주(파란 빗금 카드 자리)
private struct RecordCard: View {
    let totals: ProfileRunTotals?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("profile_distance_hero")).font(StepUpFont.sans(17, .semibold)).foregroundStyle(.white.opacity(0.8))
            if let totals {
                NumberWithUnit(value: String(format: "%.1f", totals.meters / 1000), unit: "km", size: 64, color: .white)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 22) { stats(totals) }
                    VStack(alignment: .leading, spacing: 6) { stats(totals) }
                }
            } else {
                NumberWithUnit(value: "—", size: 64, color: .white)
                Text(L("me_path_loading")).stepUpText(StepUpType.caption).foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.vertical, 22)
        .background(RoundedRectangle(cornerRadius: 28).fill(StepUpColors.primary))
        .overlay(RoundedRectangle(cornerRadius: 28).stroke(StepUpColors.rimPrimary, lineWidth: StepUpMetrics.photoRimWidth))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile-record-card")
    }

    @ViewBuilder private func stats(_ totals: ProfileRunTotals) -> some View {
        stat(L("pv3_runs"), "\(totals.runs)", L("pv3_unit_times"))
        stat(L("pv3_this_week"), String(format: "%.2f", totals.weekMeters / 1000), "km")
    }

    private func stat(_ label: String, _ value: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).font(StepUpFont.sans(16, .semibold)).foregroundStyle(.white.opacity(0.8))
            NumberWithUnit(value: value, unit: unit, size: 24, color: .white)
        }
    }
}

/// 최근 러닝 한 줄 — 혼자 러닝 · 날짜와 시각 · 거리 · 시간. 누르면 러닝 탭의 그 러닝 상세(뒤로 가면 내 기록)
private struct RecentRunRow: View {
    let run: SavedRun

    var body: some View {
        Button {
            LinkRouter.shared.open(.record(run.startedAt))
        } label: {
            HStack(spacing: 14) {
                SettingsIcon(systemImage: "figure.run", tint: .gray, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("hv3_rec_solo")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                    Text(Self.whenText(run.startedAt)).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    if run.distanceMeters > 0 {
                        NumberWithUnit(value: String(format: "%.2f", run.distanceMeters / 1000), unit: "km", size: 24)
                    }
                    Text(Self.clock(run.durationSec)).font(StepUpFont.number(16)).foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(minHeight: 84)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// "오늘 07:12" · "어제 07:12" · 날짜 + 시각
    static func whenText(_ startedAt: Int64) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(startedAt) / 1000)
        let time = date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return L("pv3_today_at", time) }
        if calendar.isDateInYesterday(date) { return L("pv3_yesterday_at", time) }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: Date())
        let day = sameYear ? date.formatted(.dateTime.month().day()) : date.formatted(.dateTime.year().month().day())
        return "\(day) \(time)"
    }

    /// 달린 시간 "32:14" · 한 시간 넘으면 "1:05:20"
    static func clock(_ total: Int64) -> String {
        let h = total / 3600, m = total % 3600 / 60, s = total % 60
        return h > 0 ? String(format: "%lld:%02lld:%02lld", h, m, s) : String(format: "%lld:%02lld", m, s)
    }
}
