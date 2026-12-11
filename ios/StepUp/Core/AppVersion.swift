import Foundation

/// 요청마다 보내는 이 앱의 판(서버 0120 강제 업데이트) — 안드로이드 `AppVersionHeader` 와 같은 뜻.
///
/// 서버 `public.access_gate` 는 머리글 값 % 1000 을 운영자가 정한 `app_min_version_code`(스토어 번호)와 맞대어 보고,
/// 낮으면 426 `update_required` 로 막는다. iOS 빌드 번호(CFBundleVersion)는 안드로이드 스토어 versionCode 와 **같은 수**를 쓴다 —
/// 서버가 두 앱을 한 숫자로 보기 때문이다(Config/Shared.xcconfig 의 CURRENT_PROJECT_VERSION).
enum AppVersion {
    static let headerName = "x-stepup-version"
    /// 서버는 아직 읽지 않는다 — 나중에 판을 앱마다 따로 막을 때 쓴다
    static let platformHeaderName = "x-stepup-platform"
    static let platform = "ios"

    /// 스토어 번호 — 끝 세 자리(안드로이드 `Math.floorMod(versionCode, 1000)`)
    static func storeNumber(build: Int) -> Int {
        ((build % 1000) + 1000) % 1000
    }

    /// CFBundleVersion("32" · "32.1") 의 앞 정수 — 못 읽으면 0(서버는 0 을 예전 앱으로 본다)
    static func storeNumber(bundleVersion: String?) -> Int {
        let lead = (bundleVersion ?? "").prefix { $0.isASCII && $0.isNumber }.prefix(9)
        return storeNumber(build: Int(lead) ?? 0)
    }

    static func headers(storeNumber: Int) -> [String: String] {
        [headerName: String(storeNumber), platformHeaderName: platform]
    }
}
