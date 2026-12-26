import CoreLocation
import CoreMotion
import Foundation
import UserNotifications

/// 첫 실행 권한 — 아래 탭이 처음 뜰 때(로그인 · 접속 코드 뒤) 한 번, 위치 → 움직임(걸음) → 알림 차례로 시스템 창을 띄운다.
/// 이미 답한 권한은 묻지 않는다. 우리 창(미리 "허용" 버튼)은 두지 않는다 — 시스템 창의 사용 목적 글(InfoPlist.strings)이 까닭이다.
/// 한 번에 창 하나만 뜨게 앞 창의 답을 기다린 뒤 다음을 묻는다. 걸음 읽기(러닝 홈 · 하루 걸음)는 [motionAsked] 전에는 움직임 창을 열지 않는다.
@MainActor
final class FirstRunPermissions: NSObject, CLLocationManagerDelegate {
    static let shared = FirstRunPermissions()

    /// 이 설치에서 차례를 한 번 마쳤는가
    nonisolated static let doneKey = "first_run_permissions_done"

    /// 움직임 권한 창을 이미 띄웠는가(또는 답했다) — 그 전에는 걸음을 읽지 않는다(창이 위치 창과 겹치지 않게)
    nonisolated static var motionAsked: Bool {
        UserDefaults.standard.bool(forKey: doneKey) || CMPedometer.authorizationStatus() != .notDetermined
    }

    private var manager: CLLocationManager?
    private var locationWaiter: CheckedContinuation<Void, Never>?
    private var running = false

    /// 차례대로 묻는다(이미 마쳤으면 바로 끝) — 이번에 차례를 돌았으면 true
    @discardableResult
    func run() async -> Bool {
        guard !running, !UserDefaults.standard.bool(forKey: Self.doneKey) else { return false }
        running = true
        defer { running = false }
        await askLocation()
        await askMotion()
        await askNotifications()
        UserDefaults.standard.set(true, forKey: Self.doneKey)
        return true
    }

    // MARK: - 위치(러닝 중에만 쓰므로 "앱을 쓰는 동안")

    private func askLocation() async {
        let manager = CLLocationManager()
        guard manager.authorizationStatus == .notDetermined else { return }
        self.manager = manager
        manager.delegate = self
        await withCheckedContinuation { continuation in
            locationWaiter = continuation
            manager.requestWhenInUseAuthorization()
        }
        self.manager = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard status != .notDetermined else { return }
            self.locationWaiter?.resume()
            self.locationWaiter = nil
        }
    }

    // MARK: - 움직임(걸음) — 걸음을 한 번 읽으면 시스템이 묻는다. 답한 뒤에 결과가 온다

    private func askMotion() async {
        guard CMPedometer.isStepCountingAvailable(), CMPedometer.authorizationStatus() == .notDetermined else { return }
        let pedometer = CMPedometer()
        let now = Date()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            pedometer.queryPedometerData(from: now.addingTimeInterval(-60), to: now) { _, _ in
                continuation.resume()
            }
        }
    }

    // MARK: - 알림

    private func askNotifications() async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        _ = await PushManager.shared.requestAuthorization()
    }
}
