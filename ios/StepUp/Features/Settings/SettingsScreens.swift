import SwiftUI
import UserNotifications

// MARK: - 화면 테마

/// 화면 테마(시안 11) — 기기 설정 따르기 · 밝게 · 어둡게. 고르면 바로 앱 전체에(`stepUpThemed`)
struct ThemeSettingsView: View {
    @Binding var theme: ThemeMode

    var body: some View {
        SettingsPage(title: L("set_theme")) {
            VStack(spacing: 12) {
                ForEach(ThemeMode.allCases, id: \.self) { mode in
                    Button {
                        theme = mode
                        AccountPrefs.themeMode = mode
                    } label: {
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L(mode.titleKey)).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                                Text(L(mode.descKey)).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                            }
                            Spacer()
                            Image(systemName: theme == mode ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22))
                                .foregroundStyle(theme == mode ? StepUpColors.primary : StepUpColors.tertiaryLabel)
                        }
                        .padding(18)
                        .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.card))
                        .overlay(RoundedRectangle(cornerRadius: 24).stroke(theme == mode ? StepUpColors.primary : StepUpColors.rim, lineWidth: theme == mode ? 2 : 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(theme == mode ? .isSelected : [])
                    .accessibilityIdentifier("theme-\(mode.rawValue.lowercased())")
                }
            }
        }
    }
}

extension View {
    /// 고른 화면 테마를 앱에 입힌다(기기 따르기면 nil). 앱 맨 위에 한 번
    func stepUpThemed() -> some View { modifier(ThemeApplier()) }
}

private struct ThemeApplier: ViewModifier {
    @AppStorage(AccountPrefs.Key.themeMode) private var raw = ThemeMode.system.rawValue

    func body(content: Content) -> some View {
        switch ThemeMode.of(raw) {
        case .system: content.preferredColorScheme(nil)
        case .light: content.preferredColorScheme(.light)
        case .dark: content.preferredColorScheme(.dark)
        }
    }
}

// MARK: - 소리, 진동, 동작

/// 소리, 진동, 동작(시안 10) — 이 폰에만. 버튼 누름 소리는 기본 끔(안드로이드 `UserPrefs.tapSounds`).
/// iOS 에는 아직 효과음 · 진동을 내는 곳이 없다 — 값만 같은 키로 둔다(소리를 달 때 이 값을 읽는다)
struct ExperienceSettingsView: View {
    @AppStorage(AccountPrefs.Key.sounds) private var sounds = true
    @AppStorage(AccountPrefs.Key.tapSounds) private var tapSounds = false
    @AppStorage(AccountPrefs.Key.haptics) private var haptics = true
    @AppStorage(AccountPrefs.Key.reducedMotion) private var reducedMotion = false

    var body: some View {
        SettingsPage(title: L("set_experience")) {
            SettingsGroup {
                SettingsToggleRow(title: L("experience_sound"), subtitle: L("experience_sound_desc"), isOn: $sounds)
                SettingsDivider(inset: 18)
                SettingsToggleRow(title: L("experience_tap_sound"), subtitle: L("experience_tap_sound_desc"), isOn: $tapSounds, enabled: sounds)
                SettingsDivider(inset: 18)
                SettingsToggleRow(title: L("experience_haptic"), subtitle: L("experience_haptic_desc"), isOn: $haptics)
                SettingsDivider(inset: 18)
                SettingsToggleRow(title: L("experience_motion"), subtitle: L("experience_motion_desc"), isOn: $reducedMotion)
            }
        }
    }
}

// MARK: - 알림

/// 알림(시안 08) — 모든 푸시 알림 + 아래 셋(끄면 흐리게). 이 폰에 먼저 적고 서버(`notify_prefs_set`)에 보낸다.
/// 휴대폰에서 알림이 꺼져 있으면 위에 한 줄 + 휴대폰 설정 열기
struct NotificationSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(AccountPrefs.Key.notifyPush) private var push = true
    @AppStorage(AccountPrefs.Key.notifyGoal) private var goal = true
    @AppStorage(AccountPrefs.Key.notifyInvite) private var invite = true
    @AppStorage(AccountPrefs.Key.notifyEvent) private var event = true
    @AppStorage(AccountPrefs.Key.notifyUnsent) private var unsent = false
    @State private var status: UNAuthorizationStatus = .authorized
    @State private var sending = false

    var body: some View {
        SettingsPage(title: L("set_notifications")) {
            if status == .denied || status == .notDetermined {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("set_notif_blocked")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                    Text(L("set_notif_blocked_body")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                    PrimaryButton(title: status == .denied ? L("set_open_phone_settings") : L("set_notif_allow"), arrow: false) {
                        if status == .denied {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        } else {
                            Task {
                                _ = await PushManager.shared.requestAuthorization()
                                status = await PushManager.shared.authorization()
                            }
                        }
                    }
                }
                .padding(18)
                .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.card))
            }
            SettingsGroup {
                SettingsToggleRow(title: L("set_notif_push"), isOn: $push)
            }
            SettingsGroup {
                SettingsToggleRow(title: L("set_notif_goal"), subtitle: L("set_notif_goal_desc"), isOn: $goal, enabled: push)
                SettingsDivider(inset: 18)
                SettingsToggleRow(title: L("set_notif_invite"), subtitle: L("set_notif_invite_desc"), isOn: $invite, enabled: push)
                SettingsDivider(inset: 18)
                SettingsToggleRow(title: L("set_notif_event"), subtitle: L("set_notif_event_desc"), isOn: $event, enabled: push)
            }
            if unsent {
                VStack(alignment: .leading, spacing: 8) {
                    SettingsNote(text: L("set_sync_pending"))
                    SettingsNote(text: L("set_sync_pending_body"))
                    Button(L("set_sync_retry")) { Task { await send() } }
                        .stepUpText(StepUpType.smallButton)
                        .disabled(sending)
                        .padding(.horizontal, 6)
                }
            }
        }
        .onChange(of: push) { _, _ in Task { await send() } }
        .onChange(of: goal) { _, _ in Task { await send() } }
        .onChange(of: invite) { _, _ in Task { await send() } }
        .onChange(of: event) { _, _ in Task { await send() } }
        .task {
            status = await PushManager.shared.authorization()
            if unsent { await send() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { status = await PushManager.shared.authorization() } }
        }
    }

    private func send() async {
        sending = true
        defer { sending = false }
        let ok = await AccountAPI(service: model.service)
            .setNotifyPrefs(push: push, goalReminder: goal, partyInvite: invite, eventNews: event)
        unsent = !ok
    }
}

// MARK: - 개인정보와 앱 권한

/// 개인정보와 앱 권한(시안 09) — 권한은 휴대폰 설정에서, 문서는 홈페이지(안드로이드 `PRIVACY_URL` · `TERMS_URL` 과 같은 주소)
struct PrivacySettingsView: View {
    @Environment(\.openURL) private var openURL

    static let privacyURL = URL(string: "https://stepupcrew.com/privacy.html")
    static let termsURL = URL(string: "https://stepupcrew.com/terms.html")

    var body: some View {
        SettingsPage(title: L("set_privacy")) {
            SettingsGroup(title: L("set_group_permissions")) {
                SettingsNavRow(title: L("set_open_phone_settings"), systemImage: "gearshape.fill", tint: .gray) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            SettingsGroup(title: L("pv3_group_records")) {
                SettingsNavRow(title: L("pv3_privacy_policy"), systemImage: "hand.raised.fill", tint: .blue) {
                    if let url = Self.privacyURL { openURL(url) }
                }
                SettingsDivider()
                SettingsNavRow(title: L("pv3_terms"), systemImage: "doc.text.fill", tint: .gray) {
                    if let url = Self.termsURL { openURL(url) }
                }
            }
            SettingsNote(text: L("privacy_data_body"))
        }
    }
}

// MARK: - 업데이트 내역

/// 업데이트 내역(시안 15) — 판마다 카드(판 번호 · 날짜 · 지금 버전 칩 · 점 목록)
struct PatchNotesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SettingsPage(title: L("pn_history_title")) {
            ForEach(PatchRelease.all, id: \.version) { release in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Text(release.version).font(StepUpFont.number(26)).foregroundStyle(StepUpColors.label)
                        Text(release.date).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                        Spacer()
                        if release.version == model.service.config.marketingVersion {
                            Text(L("pn_current"))
                                .stepUpText(StepUpType.smallButton)
                                .foregroundStyle(StepUpColors.onPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(StepUpColors.primary))
                        }
                    }
                    ForEach(release.notes, id: \.key) { note in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle().fill(StepUpColors.tertiaryLabel).frame(width: 5, height: 5)
                            Text(L(note.key)).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.label)
                            if note.isNew {
                                Text(L("pn_new")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.accentText)
                            }
                        }
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.card))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(StepUpColors.rim, lineWidth: 1))
            }
        }
    }
}
