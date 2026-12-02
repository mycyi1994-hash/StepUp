import Foundation

/// Info.plist 에 적힌 앱 설정(Config/Shared.xcconfig 에서 온다) — 안드로이드 BuildConfig 의 SUPABASE_URL · SUPABASE_KEY 와 같은 값.
/// 모두 앱에 들어가는 공개 값이다. 서버 비밀 키는 앱 어디에도 없다.
struct AppConfig: Equatable {
    let supabaseURL: URL?
    let supabaseKey: String
    let googleClientID: String
    let appStoreID: String
    let marketingVersion: String
    /// 스토어 번호(1 ~ 999) — 요청마다 [AppVersion.headerName] 으로 보낸다
    let storeNumber: Int

    init(info: [String: Any]) {
        func text(_ key: String) -> String {
            (info[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let url = text("StepUpSupabaseURL")
        supabaseURL = url.hasPrefix("https://") ? URL(string: url) : nil
        supabaseKey = text("StepUpSupabaseKey")
        googleClientID = text("GIDClientID")
        appStoreID = text("StepUpAppStoreID")
        marketingVersion = text("CFBundleShortVersionString")
        storeNumber = AppVersion.storeNumber(bundleVersion: text("CFBundleVersion"))
    }

    static let current = AppConfig(info: Bundle.main.infoDictionary ?? [:])

    /// 서버 주소 · 키가 있는가(안드로이드 StepUpServer.isConfigured)
    var isConfigured: Bool { supabaseURL != nil && !supabaseKey.isEmpty }

    /// 구글 iOS 클라이언트 ID 를 넣었는가 — 자리 값이면 구글 버튼을 끈다(GIDSignIn 이 잘못된 설정으로 멈추지 않게)
    var googleConfigured: Bool {
        googleClientID.hasSuffix(".apps.googleusercontent.com") && !googleClientID.contains("PLACEHOLDER")
    }

    /// 업데이트 화면이 여는 App Store 주소 — 앱 번호가 없으면 nil
    var appStoreURL: URL? {
        guard !appStoreID.isEmpty, appStoreID.allSatisfy(\.isNumber) else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(appStoreID)")
    }
}
