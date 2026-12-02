import SwiftUI

/// 아래 탭이 뜬 뒤(로그인 · 접속 코드를 지남) 한 번 — 푸시 권한 · 주소 올리기, 앱 연 날 세기(리뷰 요청 규칙),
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
                await PushManager.shared.start(service: model.service)
            }
            .onChange(of: router.requestedTab) { _, request in
                if let request { selection = request.tab }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                AccountPrefs.noteAppOpen()
                Task { await PushManager.shared.start(service: model.service) }
            }
    }
}
