import SwiftUI

/// 아래 탭이 뜬 뒤(로그인 · 접속 코드를 지남) 한 번 — 첫 실행 권한(위치 → 움직임 → 알림) · 푸시 주소 올리기, 앱 연 날 세기(리뷰 요청 규칙),
/// 그리고 링크 · 푸시가 고른 탭으로 옮긴다(안드로이드 로그인 뒤 "푸시 토큰 등록 · 링크 열기").
struct AccountBoot: ViewModifier {
    @Binding var selection: MainTabView.Tab
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @MainActor private var router: LinkRouter { LinkRouter.shared }

    func body(content: Content) -> some View {
        content
            .task {
                AccountPrefs.noteAppOpen()
                // 로그인 전에 눌러 둔 링크가 있으면 그 탭부터
                if let request = router.requestedTab { selection = request.tab }
                // 첫 실행이면 위치 → 움직임 → 알림 차례로 묻고, 그 뒤 푸시 주소를 올린다
                let asked = await FirstRunPermissions.shared.run()
                await PushManager.shared.start(service: model.service)
                // 방금 움직임 답이 나왔다 — 러닝 홈이 건너뛴 오늘 걸음을 다시 읽는다
                if asked { await model.run.refreshHome() }
                await DailyCheckIn.run(model: model)
            }
            .onChange(of: router.requestedTab) { _, request in
                if let request { selection = request.tab }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                AccountPrefs.noteAppOpen()
                Task {
                    await PushManager.shared.start(service: model.service)
                    await DailyCheckIn.run(model: model)
                }
            }
    }
}

/// 앱 출석 · 판 알리기(안드로이드 `EconomySync` 의 `checkIn` · `reportAppVersion`) — 계정 · 한국 날짜에 한 번. 실패하면 다음에 앱을 열 때 다시.
/// 출석은 보상이 없다(서버가 그날 앱을 연 것을 남긴다).
@MainActor
enum DailyCheckIn {
    private static let checkInKey = "daily_check_in"
    private static let reportKey = "app_version_reported"

    static func run(model: AppModel, defaults: UserDefaults = .standard) async {
        guard let owner = model.service.currentUserID else { return }
        let day = RunGameDay.of(EconomyTime.nowMillis())
        let api = model.shoes.api
        let checkIn = "\(owner):\(day)"
        if defaults.string(forKey: checkInKey) != checkIn, case .ok = await api.checkIn() {
            defaults.set(checkIn, forKey: checkInKey)
        }
        let info = Bundle.main.infoDictionary
        let name = info?["CFBundleShortVersionString"] as? String ?? ""
        // 빌드 번호 "33"(또는 "33.1") — 스토어 번호는 앞의 정수(안드로이드 versionCode % 1000 과 같은 수)
        let build = AppVersion.storeNumber(bundleVersion: info?["CFBundleVersion"] as? String)
        guard build > 0 else { return }
        let report = "\(owner):\(day):\(build)"
        if defaults.string(forKey: reportKey) != report, case .ok = await api.reportAppVersion(code: build, name: "\(name) iOS") {
            defaults.set(report, forKey: reportKey)
        }
    }
}
