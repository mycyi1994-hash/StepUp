import UIKit

/// 앱 대리자 — 푸시(APNs 토큰 받기)만. 화면은 SwiftUI(`StepUpApp`)
final class StepUpAppDelegate: NSObject, UIApplicationDelegate {
    /// 단위 검사가 앱을 띄울 때는 알림 · Firebase 를 건드리지 않는다
    private var isUnitTest: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if !isUnitTest { PushManager.shared.launch() }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushManager.shared.didRegister(deviceToken: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // 시뮬레이터 · 서명 없는 빌드 — 푸시만 없이 간다
    }
}
