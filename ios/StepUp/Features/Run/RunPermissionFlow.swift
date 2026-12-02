import CoreLocation
import CoreMotion
import SwiftUI
import UIKit
import UserNotifications

/// 혼자 러닝 권한 안내(안드로이드 `RunPermissionFlow(minimal = true)` — 자유 러닝의 짧은 카드, 2026-10-14 v2).
/// 활동 → 위치 → 알림 차례. 이미 허용한 권한 · 이미 고른 알림은 건너뛴다. 시스템 권한 창은 카드의 주 버튼을 눌러야만 뜬다.
/// 정확한 위치가 없으면 시작하지 않는다. 알림은 거절해도 러닝을 막지 않는다. iOS 는 한 번 거절한 권한을 앱이 다시 물을 수 없어
/// 거절은 곧 "설정에서"(안드로이드의 ActivitySettings · WithoutLocation)다.
enum RunPermissionSheet: Equatable {
    case activityRationale
    case activitySettings
    case locationRationale
    case approximateLocation
    case withoutLocation
    case notificationRationale

    /// 예외 장면(빨간 빼기 · 노란 느낌표) — 버튼을 나란히, 바깥을 눌러도 닫히지 않는다
    enum Badge { case minus, caution }

    var badge: Badge? {
        switch self {
        case .activitySettings, .withoutLocation: return .minus
        case .approximateLocation: return .caution
        default: return nil
        }
    }

    var tag: String {
        switch self {
        case .activityRationale: return "activity"
        case .activitySettings: return "activity-settings"
        case .locationRationale: return "location"
        case .approximateLocation: return "location-approximate"
        case .withoutLocation: return "location-off"
        case .notificationRationale: return "notification"
        }
    }

    var icon: String {
        switch self {
        case .activityRationale: return "figure.run"
        case .activitySettings: return "gearshape.fill"
        case .locationRationale: return "mappin.and.ellipse"
        case .approximateLocation, .withoutLocation: return "mappin.circle.fill"
        case .notificationRationale: return "bell"
        }
    }

    /// 제목 · 설명 · 주 버튼 · 보조 버튼(안드로이드 `minimalSpecOf`)
    var keys: (title: String, body: String, primary: String, secondary: String) {
        switch self {
        case .activityRationale: return ("run_free_pm_activity_title", "run_free_pm_activity_body", "run_pm_allow", "run_perm_later")
        case .activitySettings: return ("run_free_pm_settings_title", "run_free_pm_settings_body", "run_pm_open_settings", "run_free_pm_home")
        case .locationRationale: return ("run_free_pm_location_title", "run_free_pm_location_body", "run_free_pm_location_allow", "common_cancel")
        case .approximateLocation: return ("run_free_pm_approx_title", "run_free_pm_approx_body", "run_pm_open_settings", "common_cancel")
        case .withoutLocation: return ("run_free_pm_no_location_title", "run_free_pm_no_location_body", "run_pm_open_settings", "common_cancel")
        case .notificationRationale: return ("run_free_pm_notify_title", "run_free_pm_notify_body", "run_pm_notify_allow", "run_perm_later")
        }
    }
}

/// 권한 묻기 — 다음 안내를 정하고(OS 에서 매번 다시 읽는다) 시스템 창을 띄운다
final class RunPermissionAsker: NSObject, CLLocationManagerDelegate, @unchecked Sendable {
    static let notificationChosenKey = "run_notification_chosen"

    private let manager = CLLocationManager()
    private var waiter: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
    }

    /// 안드로이드 `RunPermissionRules.next` — nil 이면 준비 완료
    func next() async -> RunPermissionSheet? {
        switch CMPedometer.authorizationStatus() {
        case .notDetermined: return .activityRationale
        case .denied, .restricted: return .activitySettings
        default: break
        }
        switch manager.authorizationStatus {
        case .notDetermined: return .locationRationale
        case .denied, .restricted: return .withoutLocation
        default: break
        }
        if manager.accuracyAuthorization == .reducedAccuracy { return .approximateLocation }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        if settings.authorizationStatus == .notDetermined && !UserDefaults.standard.bool(forKey: Self.notificationChosenKey) {
            return .notificationRationale
        }
        return nil
    }

    /// 걸음(활동) — 걸음 기록을 한 번 물으면 시스템 창이 뜬다
    func requestMotion() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            CMPedometer().queryPedometerData(from: Date().addingTimeInterval(-60), to: Date()) { _, _ in done.resume() }
        }
    }

    @MainActor func requestLocation() async {
        guard manager.authorizationStatus == .notDetermined else { return }
        await withCheckedContinuation { continuation in
            waiter = continuation
            manager.requestWhenInUseAuthorization()
        }
    }

    func requestNotifications() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        markNotificationChosen()
    }

    func markNotificationChosen() {
        UserDefaults.standard.set(true, forKey: Self.notificationChosenKey)
    }

    @MainActor func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined, let waiter else { return }
        self.waiter = nil
        waiter.resume()
    }
}

/// 짧은 카드 한 장(안드로이드 `MinimalPermissionCard`) — 그림 · 굵은 한 줄 · 설명 한 줄 · 버튼 둘(안내는 위아래, 예외는 나란히)
struct RunPermissionCard: View {
    let sheet: RunPermissionSheet
    let onPrimary: () -> Void
    let onSecondary: () -> Void
    let onDismiss: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let keys = sheet.keys
        ZStack {
            StepUpColors.sheetScrim.ignoresSafeArea()
                .onTapGesture { if sheet.badge == nil { onDismiss() } }
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                art
                Spacer().frame(height: 16)
                Text(L(keys.title)).runText(22, .extraBold, height: 1.22).tracking(-0.66).foregroundStyle(RunTone.text)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Spacer().frame(height: 6)
                Text(L(keys.body)).runText(15, .medium, height: 1.45).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
                Spacer().frame(height: 20)
                if sheet.badge == nil || typeSize > .large {
                    PrimaryButton(title: L(keys.primary), action: onPrimary).accessibilityIdentifier("perm-primary")
                    Spacer().frame(height: 10)
                    SecondaryButton(title: L(keys.secondary), action: onSecondary).accessibilityIdentifier("perm-secondary")
                } else {
                    HStack(spacing: 10) {
                        PrimaryButton(title: L(keys.primary), arrow: false, action: onPrimary).accessibilityIdentifier("perm-primary")
                        SecondaryButton(title: L(keys.secondary), action: onSecondary).accessibilityIdentifier("perm-secondary")
                    }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 24)
            .frame(maxWidth: 420)
            .background(RoundedRectangle(cornerRadius: 24).fill(RunTone.sheet))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(RunTone.panelEdge, lineWidth: 1))
            .padding(.horizontal, 24)
            .accessibilityIdentifier("perm-sheet-\(sheet.tag)")
        }
    }

    @ViewBuilder private var art: some View {
        if let badge = sheet.badge {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: sheet.icon).font(.system(size: 34)).foregroundStyle(RunTone.label)
                    .frame(width: 80, height: 80).background(Circle().fill(RunTone.panel))
                    .frame(width: 88, height: 88)
                ZStack {
                    Circle().fill(badge == .minus ? RunTone.dangerText : Color(argb: 0xFFFDB829))
                    if badge == .minus {
                        RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 12, height: 3)
                    } else {
                        Text("!").runText(16, .extraBold, height: 1.0).foregroundStyle(Color(argb: 0xFF14171D))
                    }
                }
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            }
        } else {
            Image(systemName: sheet.icon).font(.system(size: 54, weight: .light)).foregroundStyle(RunTone.label)
                .frame(width: 64, height: 64)
        }
    }
}
