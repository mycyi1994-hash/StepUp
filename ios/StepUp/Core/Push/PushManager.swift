import FirebaseCore
import FirebaseMessaging
import Foundation
import UIKit
import UserNotifications

/// 푸시(안드로이드 `push/PushRegistrar.kt` · `PushService.kt`의 iOS 판).
///
/// - 서버 `push-send` 는 FCM HTTP v1 하나로 보낸다 — iOS 도 Firebase Messaging 으로 FCM 토큰을 받아 `push_register(p_platform 'ios')` 에 올린다.
///   APNs 토큰은 Firebase 에 넘길 뿐 서버에 보내지 않는다(Info.plist `FirebaseAppDelegateProxyEnabled` false — 직접 넘긴다).
/// - `GoogleService-Info.plist` 는 저장소에 넣지 않는다. 파일이 없으면 Firebase 를 켜지 않고 푸시만 조용히 꺼진다(빌드 · 실행 · CI 모두 그대로).
/// - 받은 알림의 `link` 칸은 [LinkRouter] 로 연다. 앱이 앞에 있어도 배너를 띄운다.
@MainActor
final class PushManager: NSObject {
    static let shared = PushManager()

    /// Firebase 를 켰는가(설정 파일이 있었다)
    private(set) var available = false
    private weak var service: SupabaseService?
    private var fcmToken: String?
    private var launched = false

    /// 앱이 뜰 때 한 번(앱 대리자)
    func launch() {
        guard !launched else { return }
        launched = true
        UNUserNotificationCenter.current().delegate = self
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        available = FirebaseApp.app() != nil
        guard available else { return }
        Messaging.messaging().isAutoInitEnabled = true
        Messaging.messaging().delegate = self
    }

    /// 로그인 · 접속 코드를 지나 아래 탭이 뜬 뒤 — 알림 권한을 묻고(처음 한 번) 이 폰 주소를 서버에 올린다
    func start(service: SupabaseService) async {
        self.service = service
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        guard available else { return }
        UIApplication.shared.registerForRemoteNotifications()
        if fcmToken == nil { fcmToken = try? await Messaging.messaging().token() }
        await upload()
    }

    /// APNs 가 이 기기 토큰을 줬다 — Firebase 에 넘긴다(FCM 토큰이 그 뒤에 나온다)
    func didRegister(deviceToken: Data) {
        guard available else { return }
        Messaging.messaging().apnsToken = deviceToken
        Task {
            if let token = try? await Messaging.messaging().token() { await self.tokenChanged(token) }
        }
    }

    fileprivate func tokenChanged(_ token: String?) async {
        guard let token, !token.isEmpty else { return }
        fcmToken = token
        await upload()
    }

    /// 이 계정에 아직 안 올린 토큰이면 올린다(바뀐 계정 · 바뀐 토큰만)
    private func upload() async {
        guard let service, let token = fcmToken, let owner = service.currentUserID else { return }
        let mark = "\(owner):\(token)"
        if AccountPrefs.string(AccountPrefs.Key.pushRegistered) == mark { return }
        let locale = Locale.current.language.languageCode?.identifier ?? "ko"
        if await AccountAPI(service: service).registerPush(token: token, locale: locale) {
            AccountPrefs.set(token, AccountPrefs.Key.pushToken)
            AccountPrefs.set(mark, AccountPrefs.Key.pushRegistered)
        }
    }

    /// 로그아웃 · 계정 삭제 전 — 이 폰 주소를 이 계정에서 뗀다(잠깐만 기다리고 실패해도 넘어간다)
    func unregister(service: SupabaseService) async {
        defer { AccountPrefs.set(nil as String?, AccountPrefs.Key.pushRegistered) }
        guard let token = fcmToken ?? AccountPrefs.string(AccountPrefs.Key.pushToken) else { return }
        let api = AccountAPI(service: service)
        let work = Task { await api.unregisterPush(token: token) }
        let timeout = Task { try? await Task.sleep(for: .seconds(3)); work.cancel() }
        await work.value
        timeout.cancel()
    }

    /// 휴대폰에서 알림을 허용했는가(설정 화면 — 꺼져 있으면 휴대폰 설정으로)
    func authorization() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// 아직 묻지 않았으면 묻는다 — 허용했으면 true
    func requestAuthorization() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if granted, available { UIApplication.shared.registerForRemoteNotifications() }
        return granted
    }
}

extension PushManager: MessagingDelegate {
    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        Task { @MainActor in await PushManager.shared.tokenChanged(fcmToken) }
    }
}

extension PushManager: UNUserNotificationCenterDelegate {
    /// 앱이 앞에 있어도 배너 · 소리
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// 알림을 눌렀다 — 링크 칸의 자리로(FCM data 칸은 userInfo 맨 위에 온다)
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let link = response.notification.request.content.userInfo["link"] as? String
        await MainActor.run { LinkRouter.shared.openPush(link) }
    }
}
