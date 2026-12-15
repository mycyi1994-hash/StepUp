import SwiftUI

/// 아래 탭이 뜬 뒤(로그인 · 접속 코드를 지남) 한 번 — 첫 실행 권한(위치 → 움직임 → 알림) · 푸시 주소 올리기, 앱 연 날 세기(리뷰 요청 규칙),
/// 접속 선물(상급 뽑기 — 계정마다 한 번, 받으면 알림 한 번), 그리고 링크 · 푸시가 고른 탭으로 옮긴다(안드로이드 로그인 뒤 "푸시 토큰 등록 · 링크 열기").
struct AccountBoot: ViewModifier {
    @Binding var selection: MainTabView.Tab
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @MainActor private var router: LinkRouter { LinkRouter.shared }
    @State private var giftDraws = 0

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
                await claimGift()
                await DailyVersionReport.run(model: model)
            }
            .onChange(of: router.requestedTab) { _, request in
                if let request { selection = request.tab }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                AccountPrefs.noteAppOpen()
                Task {
                    await PushManager.shared.start(service: model.service)
                    await claimGift()
                    await DailyVersionReport.run(model: model)
                }
            }
            .alert(L("access_gift_title"), isPresented: Binding(get: { giftDraws > 0 }, set: { if !$0 { giftDraws = 0 } })) {
                Button(L("common_ok")) { giftDraws = 0 }
            } message: {
                Text(L("access_gift_body", giftDraws))
            }
    }

    private func claimGift() async {
        let given = await AccessGift.claim(model: model)
        if given > 0 { giftDraws = given }
    }
}

/// 접속 선물(서버 0148 `ios_access_gift`) — 계정마다 한 번 묻는다. 서버가 처음 주면 그 수(뽑기 현황도 다시 읽는다),
/// 이미 받았으면(다른 앱의 같은 선물 포함) 0 — 그 계정은 다시 묻지 않는다. 못 물었거나 서버에 아직 없으면 다음 접속 때 다시.
@MainActor
enum AccessGift {
    private static let askedKey = "ios_access_gift_asked"
    private static var busy = false

    static func claim(model: AppModel, defaults: UserDefaults = .standard) async -> Int {
        guard let owner = model.service.currentUserID, !busy else { return 0 }
        let key = "\(askedKey).\(owner)"
        guard !defaults.bool(forKey: key) else { return 0 }
        busy = true
        defer { busy = false }
        guard case .ok(let answer) = await model.shoes.api.accessGift(), let given = answer else { return 0 }
        defaults.set(true, forKey: key)
        if given > 0 { await model.draws.refresh() }
        return given
    }
}

/// 계정 · 한국 날짜별로 앱 버전만 보고한다. 실패하면 다음 실행 때 다시 시도한다.
@MainActor
enum DailyVersionReport {
    private static let reportKey = "app_version_reported"

    static func run(model: AppModel, defaults: UserDefaults = .standard) async {
        guard let owner = model.service.currentUserID else { return }
        let day = RunGameDay.of(EconomyTime.nowMillis())
        let api = model.shoes.api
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
