import SwiftUI
import UIKit
import XCTest
@testable import StepUp

/// 화면 캡처(안드로이드 `app/src/test/java/com/stepup/android/shots/ShotRule.kt` 의 iOS 판) — docs/ios/SHOTS.md.
///
/// - `STEPUP_SHOTS=1` 일 때만 돈다(평소 검사에서는 건너뛴다 — `XCTSkip`). xcodebuild 에서는 `TEST_RUNNER_STEPUP_SHOTS=1` 로 넘긴다.
/// - 통과 · 실패를 보지 않는다. PNG 만 남긴다: `STEPUP_SHOTS_DIR`(있으면 그 폴더 — 시뮬레이터는 맥의 파일 시스템을 그대로 쓴다)와
///   xcresult 첨부(늘 — CI 가 `xcresulttool export attachments` 로 꺼낸다) 둘 다.
/// - 크기는 390 × 844pt @2x 고정(아이폰 14 · 15 · 16). 이름은 안드로이드 장면 이름 그대로 `<이름>_<light|dark>_390.png`.
/// - 화면은 서버 없이 그린다 — 각 화면의 `…Content` 에 가짜 값(장면 값은 안드로이드 *ShotsTest.kt 와 같게)을 넣는다.
///   `AppModel` 은 만들지 않는다(위치 · 백그라운드 일꾼을 켜므로).
enum Shots {
    static let size = CGSize(width: 390, height: 844)
    static let scale: CGFloat = 2
    static let sizeTag = "390"

    static var on: Bool { ProcessInfo.processInfo.environment["STEPUP_SHOTS"] == "1" }

    static var dir: URL? {
        guard let path = ProcessInfo.processInfo.environment["STEPUP_SHOTS_DIR"], !path.isEmpty else { return nil }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func require() throws {
        try XCTSkipUnless(on, "캡처는 STEPUP_SHOTS=1 로만")
    }
}

/// 캡처하는 검사의 바탕 — `try Shots.require()` 를 `setUp` 에서 부른다
class ShotTestCase: XCTestCase {
    override func setUpWithError() throws {
        try Shots.require()
        continueAfterFailure = true
        // 안드로이드 캡처와 같은 시간대(한국) — 최근 러닝 시각이 같게
        NSTimeZone.default = TimeZone(identifier: "Asia/Seoul") ?? .current
    }

    /// 밝게 · 어둡게 둘 다
    @MainActor
    func shotBoth<V: View>(_ name: String, @ViewBuilder _ content: @escaping () -> V) {
        shot(name, dark: false, content)
        shot(name, dark: true, content)
    }

    /// 한 장 — 앱 창 장면에 붙인 창에 그리고(스크롤 · 글 칸 · 스위치 같은 UIKit 바탕 부품까지 그리려고) 2배로 찍는다
    @MainActor
    func shot<V: View>(_ name: String, dark: Bool, @ViewBuilder _ content: @escaping () -> V) {
        let root = ShotFrame(dark: dark, content: content)
        let host = UIHostingController(rootView: root)
        // 안드로이드 캡처처럼 상태 표시줄 · 홈 막대 자리 없이 화면 전체(안전 영역 0)
        host.safeAreaRegions = []
        let frame = CGRect(origin: .zero, size: Shots.size)
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: frame)
        }
        window.frame = frame
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        window.rootViewController = host
        window.isHidden = false
        host.view.frame = frame
        // SwiftUI 가 자리를 잡고 글꼴 · 그림 · 처음 나타남(onAppear)을 마치게 잠깐 돌린다
        for _ in 0..<6 {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = Shots.scale
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: Shots.size, format: format).image { _ in
            host.view.drawHierarchy(in: frame, afterScreenUpdates: true)
        }
        window.isHidden = true
        window.rootViewController = nil
        guard let png = image.pngData() else { return }
        let file = "\(name)_\(dark ? "dark" : "light")_\(Shots.sizeTag).png"
        if let dir = Shots.dir {
            try? png.write(to: dir.appendingPathComponent(file))
        }
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = file
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// 찍는 틀 — 고정 크기 · 테마 · 한국어 · 앱 바탕색(안드로이드 `shot` 의 `requiredSize` · `background(t.screen)`)
private struct ShotFrame<Content: View>: View {
    let dark: Bool
    let content: () -> Content

    var body: some View {
        content()
            .frame(width: Shots.size.width, height: Shots.size.height)
            .background(StepUpColors.background)
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.locale, Locale(identifier: "ko_KR"))
    }
}
