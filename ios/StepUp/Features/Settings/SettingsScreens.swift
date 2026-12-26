import CoreLocation
import CoreMotion
import SwiftUI
import UserNotifications

// 설정 상세 — 안드로이드 `NotificationSettingsScreen` · `PrivacyScreen` · `LanguageScreen` · `ThemeScreen` · `ExperienceSettingsScreen` ·
// `SupportScreen` · `PatchNotesUi.UpdateHistoryScreen` 의 그림을 한 줄씩 옮긴 것. 각 화면은 상태 없는 `…Content` 와 값을 붙이는 겉으로 나눈다.

// MARK: - 화면 테마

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

struct ThemeSettingsView: View {
    @AppStorage(AccountPrefs.Key.themeMode) private var raw = ThemeMode.system.rawValue

    var body: some View {
        ThemeContent(selected: ThemeMode.of(raw)) { raw = $0.rawValue }
    }
}

/// 화면 테마(시안 11) — 기기 설정 따르기 · 어둡게 · 밝게(안드로이드 차례). 카드마다 왼쪽 작은 화면 그림(72 × 102), 고른 카드는 파란 둘레 2
struct ThemeContent: View {
    let selected: ThemeMode
    var onPick: (ThemeMode) -> Void = { _ in }

    private static let options: [ThemeMode] = [.system, .dark, .light]

    private static func label(_ mode: ThemeMode) -> String {
        switch mode {
        case .system: return "set_theme_system"
        case .dark: return "set_theme_dark"
        case .light: return "set_theme_light"
        }
    }

    var body: some View {
        BluePage(title: L("set_theme")) {
            ForEach(Self.options, id: \.self) { mode in
                let labelKey = Self.label(mode)
                Button { onPick(mode) } label: {
                    HStack(spacing: 18) {
                        swatch(mode)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L(labelKey)).runText(19, .bold).foregroundStyle(StepUpColors.label)
                            if mode == .system {
                                Text(L("pv3_theme_system_desc")).runText(15, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        V3Check(selected: selected == mode)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: V3.radius).fill(V3.face))
                    .overlay(RoundedRectangle(cornerRadius: V3.radius)
                        .stroke(selected == mode ? StepUpColors.primary : V3.edge, lineWidth: selected == mode ? 2 : 1))
                    .contentShape(RoundedRectangle(cornerRadius: V3.radius))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected == mode ? .isSelected : [])
                .accessibilityIdentifier("theme-\(mode.rawValue.lowercased())")
            }
        }
    }

    private func swatch(_ mode: ThemeMode) -> some View {
        let light = Color(red: 0xF2 / 255, green: 0xF2 / 255, blue: 0xF7 / 255)
        let dark = Color(red: 0x0E / 255, green: 0x14 / 255, blue: 0x24 / 255)
        return ZStack(alignment: .trailing) {
            Rectangle().fill(mode == .dark ? dark : light)
            if mode == .system { Rectangle().fill(dark).frame(width: 36) }
        }
        .frame(width: 72, height: 102)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(red: 0x10 / 255, green: 0x19 / 255, blue: 0x2C / 255).opacity(0.1), lineWidth: 1))
    }
}

// MARK: - 언어

/// 언어(안드로이드 `LanguageScreen`) — 기기 설정 따르기 · 한국어 · English · 日本語 · 中文. iOS 는 앱 언어를 다음 실행부터 바꾼다(AppleLanguages)
struct LanguageSettingsView: View {
    @State private var selected = LanguageSettingsView.storedTag

    static let options: [(tag: String, name: String?)] = [("", nil), ("ko", "한국어"), ("en", "English"), ("ja", "日本語"), ("zh", "中文")]

    /// 저장된 고름("" = 기기 설정)
    static var storedTag: String { UserDefaults.standard.string(forKey: "app_language") ?? "" }

    /// 설정 줄의 값(안드로이드 `languageValue`)
    static var currentValue: String {
        switch storedTag {
        case "en": return "English"
        case "ko": return "한국어"
        case "zh": return "中文"
        case "ja": return "日本語"
        default: return L("set_follow_device")
        }
    }

    var body: some View {
        LanguageContent(selected: selected) { tag in
            selected = tag
            UserDefaults.standard.set(tag, forKey: "app_language")
            if tag.isEmpty {
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            } else {
                UserDefaults.standard.set([tag == "zh" ? "zh-Hans" : tag], forKey: "AppleLanguages")
            }
        }
    }
}

struct LanguageContent: View {
    let selected: String
    var onPick: (String) -> Void = { _ in }

    var body: some View {
        BluePage(title: L("set_language")) {
            V3Group {
                ForEach(Array(LanguageSettingsView.options.enumerated()), id: \.offset) { index, option in
                    if index > 0 { V3Divider() }
                    V3ChoiceRow(title: option.name ?? L("set_theme_system"), selected: option.tag == selected) { onPick(option.tag) }
                        .accessibilityIdentifier("language-\(option.tag.isEmpty ? "system" : option.tag)")
                }
            }
            BlueNote(text: L("set_language_note")).padding(.top, 2)
        }
    }
}

// MARK: - 소리, 진동, 동작

/// 소리, 진동, 동작(시안 10) — 이 폰에만. 버튼 누름 소리는 기본 끔(안드로이드 `UserPrefs.tapSounds`)
struct ExperienceSettingsView: View {
    @AppStorage(AccountPrefs.Key.sounds) private var sounds = true
    @AppStorage(AccountPrefs.Key.ambience) private var ambience = true
    @AppStorage(AccountPrefs.Key.tapSounds) private var tapSounds = false
    @AppStorage(AccountPrefs.Key.haptics) private var haptics = true
    @AppStorage(AccountPrefs.Key.reducedMotion) private var reducedMotion = false
    @AppStorage(AccountPrefs.Key.weatherBackground) private var weather = false

    var body: some View {
        ExperienceContent(sounds: $sounds, ambience: $ambience, tapSounds: $tapSounds, haptics: $haptics, reducedMotion: $reducedMotion,
                          weather: $weather, onPreview: { SoundPlayer.shared.play(.achievement) })
            // 끄면 받아 둔 날씨를 버린다(안드로이드 `WeatherBackground.clear`)
            .onChange(of: weather) { _, on in if !on { WeatherBackground.shared.clear() } }
    }
}

/// 소리, 진동, 동작(안드로이드 `ExperienceContent`) — 다섯 스위치 + 날씨 풍경 스위치, 아래 "효과 미리 듣기"(업적 소리 한 번 —
/// 효과음이나 진동이 켜져 있을 때만), 스댕이 그림
struct ExperienceContent: View {
    @Binding var sounds: Bool
    @Binding var ambience: Bool
    @Binding var tapSounds: Bool
    @Binding var haptics: Bool
    @Binding var reducedMotion: Bool
    @Binding var weather: Bool
    var onPreview: () -> Void = {}

    var body: some View {
        BluePage(title: L("set_experience")) {
            V3Group {
                V3SwitchRow(title: L("experience_sound"), description: L("experience_sound_desc"), isOn: $sounds)
                V3Divider()
                V3SwitchRow(title: L("experience_ambience"), description: L("experience_ambience_desc"), isOn: $ambience)
                V3Divider()
                V3SwitchRow(title: L("experience_tap_sound"), description: L("experience_tap_sound_desc"), isOn: $tapSounds)
                V3Divider()
                V3SwitchRow(title: L("experience_haptic"), description: L("experience_haptic_desc"), isOn: $haptics)
                V3Divider()
                V3SwitchRow(title: L("experience_motion"), description: L("experience_motion_desc"), isOn: $reducedMotion)
                V3Divider()
                V3SwitchRow(title: L("experience_weather"), description: L("experience_weather_desc"), isOn: $weather)
            }
            V3OutlinedButton(text: L("experience_preview"), enabled: sounds || haptics, action: onPreview)
                .accessibilityIdentifier("experience-preview")
            PupSceneCard()
        }
    }
}

// MARK: - 알림

/// 알림(시안 08) — 모든 푸시 알림(큰 스위치) + 아래 셋(끄면 흐리게 · 막음). 이 폰에 먼저 적고 서버(`notify_prefs_set`)에.
/// 휴대폰에서 꺼져 있으면 위에 안내 칸(아래 파란 버튼) · 서버에 못 보냈으면 다시 반영하기 칩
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
        NotificationSettingsContent(
            push: $push, goal: $goal, invite: $invite, event: $event,
            osBlocked: status == .denied || status == .notDetermined,
            askPermission: status == .notDetermined,
            pending: unsent, sending: sending,
            onOpenPhoneSettings: {
                if status == .notDetermined {
                    Task {
                        _ = await PushManager.shared.requestAuthorization()
                        status = await PushManager.shared.authorization()
                    }
                } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    openURL(url)
                }
            },
            onRetrySync: { Task { await send() } }
        )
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
        let ok = await AccountAPI(service: model.service).setNotifyPrefs(push: push, goalReminder: goal, partyInvite: invite, eventNews: event)
        unsent = !ok
    }
}

struct NotificationSettingsContent: View {
    @Binding var push: Bool
    @Binding var goal: Bool
    @Binding var invite: Bool
    @Binding var event: Bool
    var osBlocked = false
    var askPermission = false
    var pending = false
    var sending = false
    var onOpenPhoneSettings: () -> Void = {}
    var onRetrySync: () -> Void = {}

    var body: some View {
        BluePage(title: L("set_notifications")) {
            let anyOn = push || goal || invite || event
            if osBlocked && anyOn {
                BlueNotice(title: L("set_notif_blocked"), body_: L("set_notif_blocked_body"),
                           actionLabel: L(askPermission ? "set_notif_allow" : "set_open_phone_settings"),
                           actionStyle: .primary, onAction: onOpenPhoneSettings)
            } else if pending {
                BlueNotice(title: L("set_sync_pending"), body_: L("set_sync_pending_body"),
                           actionLabel: L(sending ? "set_sync_sending" : "set_sync_retry"), actionEnabled: !sending, onAction: onRetrySync)
            }
            V3Group {
                V3SwitchRow(title: L("set_notif_push"), isOn: $push)
            }
            V3Group {
                V3SwitchRow(title: L("set_notif_goal"), description: L("set_notif_goal_desc"), isOn: $goal, enabled: push)
                V3Divider()
                V3SwitchRow(title: L("set_notif_invite"), description: L("set_notif_invite_desc"), isOn: $invite, enabled: push)
                V3Divider()
                V3SwitchRow(title: L("set_notif_event"), description: L("set_notif_event_desc"), isOn: $event, enabled: push)
            }
            .opacity(push ? 1 : 0.5)
            PupSceneCard()
        }
    }
}

// MARK: - 개인정보와 앱 권한

/// 개인정보와 앱 권한(시안 09) — 권한은 휴대폰의 실제 상태(칩), 휴대폰 설정 열기, 기록 · 데이터(보관 안내 · 처리방침 · 약관)
struct PrivacySettingsView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var permissions = PermissionSnapshot.read()
    @State private var storedOpen = false
    @State private var clearOpen = false
    @State private var toast: String?

    static let privacyURL = URL(string: "https://stepupcrew.com/privacy.html")
    static let termsURL = URL(string: "https://stepupcrew.com/terms.html")

    var body: some View {
        PrivacyContent(
            permissions: permissions,
            onOpenPhoneSettings: { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } },
            onOpenStored: { storedOpen = true },
            onAskClear: { clearOpen = true },
            onOpenPolicy: { if let url = Self.privacyURL { openURL(url) } },
            onOpenTerms: { if let url = Self.termsURL { openURL(url) } }
        )
        .task { permissions = await PermissionSnapshot.readNow() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { permissions = await PermissionSnapshot.readNow() } }
        }
        .sheet(isPresented: $storedOpen) {
            StoredInfoSheet().presentationDetents([.large])
        }
        .sheet(isPresented: $clearOpen) {
            ClearHistorySheet {
                InboxStore.shared.clearHistory()
                clearOpen = false
                toast = L("set_cleared")
                Task {
                    try? await Task.sleep(for: .seconds(2.5))
                    toast = nil
                }
            }
            .presentationDetents([.medium])
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast).runText(16, .medium, height: 1.45).foregroundStyle(RunTone.text)
                    .padding(.horizontal, 18).padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16).fill(RunTone.sheet))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(RunTone.panelEdge, lineWidth: 1))
                    .padding(.horizontal, 24).padding(.vertical, 16)
            }
        }
    }
}

/// 휴대폰 권한의 지금 상태(안드로이드 `PermissionSnapshot`)
struct PermissionSnapshot: Equatable {
    var activity: Bool
    var preciseLocation: Bool
    var approximateLocation: Bool
    var notifications: Bool

    static func read() -> PermissionSnapshot {
        let location = CLLocationManager()
        let allowed = [.authorizedWhenInUse, .authorizedAlways].contains(location.authorizationStatus)
        return PermissionSnapshot(
            activity: CMPedometer.authorizationStatus() == .authorized,
            preciseLocation: allowed && location.accuracyAuthorization == .fullAccuracy,
            approximateLocation: allowed,
            notifications: false
        )
    }

    static func readNow() async -> PermissionSnapshot {
        var snapshot = read()
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        snapshot.notifications = status == .authorized || status == .provisional || status == .ephemeral
        return snapshot
    }
}

struct PrivacyContent: View {
    let permissions: PermissionSnapshot
    var onOpenPhoneSettings: () -> Void = {}
    var onOpenStored: () -> Void = {}
    var onAskClear: () -> Void = {}
    var onOpenPolicy: () -> Void = {}
    var onOpenTerms: () -> Void = {}

    var body: some View {
        BluePage(title: L("set_privacy")) {
            VStack(spacing: 0) {
                V3GroupLabel(text: L("set_group_permissions"))
                V3Group {
                    V3StatusRow(title: L("set_perm_activity"), description: L("set_perm_activity_desc"),
                                status: L(permissions.activity ? "set_perm_allowed" : "set_perm_denied"), strong: permissions.activity)
                    V3Divider()
                    V3StatusRow(title: L("set_perm_location"), description: L("set_perm_location_desc"),
                                status: L(permissions.preciseLocation ? "set_perm_precise"
                                    : (permissions.approximateLocation ? "set_perm_approximate" : "set_perm_denied")),
                                strong: permissions.preciseLocation)
                    V3Divider()
                    V3StatusRow(title: L("set_perm_notifications"), description: L("set_perm_notifications_desc"),
                                status: L(permissions.notifications ? "set_perm_allowed" : "set_perm_denied"), strong: permissions.notifications)
                }
            }
            V3OutlinedButton(text: L("set_open_phone_settings"), action: onOpenPhoneSettings).padding(.top, 2)
            VStack(spacing: 0) {
                V3GroupLabel(text: L("pv3_group_records"))
                V3Group {
                    V3NavRow(title: L("set_stored_info_desc"), action: onOpenStored)
                    V3Divider()
                    V3NavRow(title: L("set_clear_history"), action: onAskClear)
                    V3Divider()
                    V3NavRow(title: L("pv3_privacy_policy"), action: onOpenPolicy)
                    V3Divider()
                    V3NavRow(title: L("pv3_terms"), action: onOpenTerms)
                }
            }
        }
    }
}

/// 저장하는 정보 시트(안드로이드 `StoredInfoSheet`)
private struct StoredInfoSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StepUpSheet(title: L("set_stored_info")) {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("set_stored_heading")).runText(20, .bold).foregroundStyle(RunTone.text)
                Text(L("set_stored_body")).runText(16, .medium, height: 1.5).foregroundStyle(RunTone.text.opacity(0.92))
                Text(L("privacy_data_body")).runText(15, .medium, height: 1.5).foregroundStyle(RunTone.label)
                Text(L("set_stored_delete_note")).runText(16, .semibold, height: 1.45).foregroundStyle(RunTone.text)
                Text(L("set_stored_clear_note")).runText(15, .medium, height: 1.45).foregroundStyle(RunTone.label)
            }
        } actions: {
            PrimaryButton(title: L("set_ok"), arrow: false) { dismiss() }
        }
    }
}

/// 알림 기록 지우기 확인(안드로이드 `ClearHistorySheet`) — 처리하지 않은 초대 · 보상은 남긴다
private struct ClearHistorySheet: View {
    let onClear: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StepUpSheet(title: L("set_clear_title")) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("set_clear_heading")).runText(19, .bold).foregroundStyle(RunTone.label)
                Text(L("set_clear_cannot_undo")).runText(16, .semibold, height: 1.5).foregroundStyle(RunTone.text)
                Text(L("set_clear_keeps_data")).runText(16, .medium, height: 1.5).foregroundStyle(RunTone.label)
                Text(L("set_clear_keeps_pending")).runText(16, .medium, height: 1.5).foregroundStyle(RunTone.label)
            }
        } actions: {
            HStack(spacing: 12) {
                SecondaryButton(title: L("set_cancel")) { dismiss() }
                DangerButton(title: L("set_clear_action"), action: onClear)
            }
        }
    }
}

// MARK: - 도움말과 문의

/// 도움말과 문의(안드로이드 `SupportContent`) — 자주 묻는 질문(하나만 펼침) · 메일로 문의하기 · 달리는 스댕이
struct SupportView: View {
    @State private var expanded = -1
    @State private var contactOpen = false
    @State private var guideOpen = false

    var body: some View {
        SupportContent(expanded: expanded, onToggle: { expanded = expanded == $0 ? -1 : $0 }, onOpenContact: { contactOpen = true },
                       onOpenGuide: { guideOpen = true })
            .sheet(isPresented: $contactOpen) { ContactSheet().presentationDetents([.medium]) }
            // 앱 사용 안내 — 한 장짜리 다시 보기(뒤로 가면 여기로)
            .navigationDestination(isPresented: $guideOpen) { GuideReplayView() }
    }
}

struct SupportContent: View {
    var expanded = -1
    var onToggle: (Int) -> Void = { _ in }
    var onOpenContact: () -> Void = {}
    var onOpenGuide: () -> Void = {}

    /// 스토어 판(WEB3 꺼짐)의 질문 — 꺼내기(출금)는 없다
    static let faq: [(String, String)] = [
        ("set_faq_q_earn", "set_faq_a_earn"), ("set_faq_q_stopped", "set_faq_a_stopped"), ("set_faq_q_grade", "set_faq_a_grade"),
        ("set_faq_q_draw", "set_faq_a_draw"), ("pv3_faq_q_worn", "pv3_faq_a_worn"),
    ]

    var body: some View {
        BluePage(title: L("set_support")) {
            VStack(spacing: 0) {
                V3GroupLabel(text: L("set_faq"))
                V3Group {
                    ForEach(Array(Self.faq.enumerated()), id: \.offset) { index, item in
                        if index > 0 { V3Divider() }
                        faqRow(L(item.0), L(item.1), open: expanded == index) { onToggle(index) }
                    }
                }
            }
            V3Group {
                V3NavRow(title: L("set_contact_mail"), description: L("pv3_mail_desc"), systemImage: "envelope", tint: .blue, action: onOpenContact)
                V3Divider()
                V3NavRow(title: L("onb_guide_row_desc"), systemImage: "book.fill", tint: .green, action: onOpenGuide)
                    .accessibilityIdentifier("support-guide")
            }
            .padding(.top, 4)
            PupSceneCard().padding(.top, 4)
        }
    }

    private func faqRow(_ question: String, _ answer: String, open: Bool, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Text(question).runText(18, .bold, height: 1.35).foregroundStyle(StepUpColors.label)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(StepUpColors.tertiaryLabel).frame(width: 24, height: 24)
                }
                .padding(.leading, 20).padding(.trailing, 16).padding(.vertical, 12)
                .frame(minHeight: 64)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                Text(answer).runText(15, .medium, height: 1.6).foregroundStyle(StepUpColors.secondaryLabel)
                    .padding(.horizontal, 20).padding(.bottom, 18)
            }
        }
    }
}

/// 메일로 문의(안드로이드 `ContactSheet`) — 메일 앱 열기 · 주소 복사. 메일 앱을 못 열면 주소 복사 · 닫기
struct ContactSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var failed = false
    @State private var copied = false

    var body: some View {
        StepUpSheet(title: L(failed ? "set_mail_open_failed" : "set_contact_mail")) {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: "envelope").font(.system(size: 28)).foregroundStyle(RunTone.cyan)
                    Text(L("support_email")).runText(20, .semibold).foregroundStyle(RunTone.text)
                }
                Text(L(failed ? "set_mail_open_failed_body" : "set_contact_body")).runText(15, .medium, height: 1.5)
                    .foregroundStyle(RunTone.label).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        } actions: {
            VStack(spacing: 10) {
                if failed {
                    PrimaryButton(title: L("set_copy_mail_address"), arrow: false, action: copy)
                    SecondaryButton(title: L("set_close")) { dismiss() }
                } else {
                    PrimaryButton(title: L("set_open_mail_app"), arrow: false) {
                        if let url = SettingsView.mailURL {
                            openURL(url) { accepted in if !accepted { failed = true } }
                        }
                    }
                    SecondaryButton(title: L("set_copy_address"), action: copy)
                }
                if copied { Text(L("set_address_copied")).runText(15, .medium).foregroundStyle(RunTone.label) }
            }
        }
    }

    private func copy() {
        UIPasteboard.general.string = L("support_email")
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            copied = false
        }
    }
}

// MARK: - 업데이트 내역

/// 업데이트 내역(안드로이드 `UpdateHistoryScreen`) — 판마다 카드(판 26 · 날짜 16 · 지금 판 칩), 점 8 · 글 17 SemiBold · NEW
struct PatchNotesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PatchNotesContent(current: model.service.config.marketingVersion)
    }
}

struct PatchNotesContent: View {
    let current: String

    var body: some View {
        BluePage(title: L("pn_history_title")) {
            ForEach(PatchRelease.all, id: \.version) { release in
                let now = release.version == current
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        Text(release.version).numberText(26).foregroundStyle(now ? StepUpColors.accentText : StepUpColors.label)
                        Text(release.date).runText(16, .semibold).foregroundStyle(StepUpColors.tertiaryLabel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if now {
                            Text(L("pn_current")).runText(14, .bold).foregroundStyle(.white)
                                .padding(.horizontal, 12).padding(.vertical, 5)
                                .background(Capsule().fill(StepUpColors.primary))
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(release.notes, id: \.key) { note in
                            HStack(spacing: 0) {
                                Circle().fill(now ? StepUpColors.primary : StepUpColors.tertiaryLabel).frame(width: 8, height: 8)
                                Text(L(note.key)).runText(17, .semibold).foregroundStyle(StepUpColors.label).padding(.leading, 14)
                                if note.isNew {
                                    Text(L("pn_new")).runText(13, .bold).foregroundStyle(StepUpColors.accentText).padding(.leading, 6)
                                }
                            }
                            .padding(.vertical, 4)
                            .frame(minHeight: 36)
                        }
                    }
                    .padding(.top, 10)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .v3Box()
            }
        }
    }
}
