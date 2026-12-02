import SwiftUI

@main
struct StepUpApp: App {
    @State private var model = AppModel()
    /// 푸시(APNs 토큰) — Core/Push
    @UIApplicationDelegateAdaptor(StepUpAppDelegate.self) private var appDelegate

    /// 단위 검사가 앱을 띄울 때는 서버에 묻지 않는다(검사는 규칙만 본다)
    private let isUnitTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    var body: some Scene {
        WindowGroup {
            if isUnitTest {
                Color.clear
            } else {
                RootView()
                    .environment(model)
                    .stepUpThemed()
                    .onOpenURL { url in
                        // 구글 로그인에서 돌아온 주소, 아니면 공유 링크(stepupcrew.com/c/<uuid> · /f/<id> — Core/Links)
                        if !GoogleSignInFlow.handle(url) { LinkRouter.shared.open(url: url) }
                    }
            }
        }
    }
}
