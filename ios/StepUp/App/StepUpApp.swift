import SwiftUI

@main
struct StepUpApp: App {
    @State private var model = AppModel()

    /// 단위 검사가 앱을 띄울 때는 서버에 묻지 않는다(검사는 규칙만 본다)
    private let isUnitTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    var body: some Scene {
        WindowGroup {
            if isUnitTest {
                Color.clear
            } else {
                RootView()
                    .environment(model)
                    .onOpenURL { url in
                        // 구글 로그인에서 돌아온 주소. 공유 링크(stepupcrew.com/f/<id>)는 화면을 만들 때 여기서 나눈다
                        _ = GoogleSignInFlow.handle(url)
                    }
            }
        }
    }
}
