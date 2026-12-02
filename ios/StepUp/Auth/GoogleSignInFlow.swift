import Foundation
import GoogleSignIn
import UIKit

/// 구글 로그인 — 구글에서 ID 토큰을 받아 서버(Supabase)에 넘긴다(안드로이드 `GoogleSignIn.kt` → `signInWithGoogle`).
/// 클라이언트 ID 는 Info.plist 의 GIDClientID(iOS 클라이언트), 토큰의 수신자는 GIDServerClientID(안드로이드와 같은 웹 클라이언트).
@MainActor
enum GoogleSignInFlow {
    enum FlowError: Error {
        case noWindow
        case noIdToken
        case cancelled
    }

    struct Tokens {
        let idToken: String
        let accessToken: String
    }

    /// 로그인 창을 띄워 토큰을 받는다. 공급자에는 nonce 의 해시를 보낸다(서버가 원래 값을 해시해 맞대어 본다)
    static func signIn(nonce: Nonce) async throws -> Tokens {
        guard let presenter = UIApplication.shared.stepUpTopViewController else { throw FlowError.noWindow }
        let result: GIDSignInResult = try await withCheckedThrowingContinuation { continuation in
            GIDSignIn.sharedInstance.signIn(
                withPresenting: presenter,
                hint: nil,
                additionalScopes: nil,
                nonce: nonce.hashed
            ) { result, error in
                if let result {
                    continuation.resume(returning: result)
                } else if let error = error as NSError?, error.domain == kGIDSignInErrorDomain, error.code == -5 {
                    // kGIDSignInErrorCodeCanceled — 사람이 닫았다(실패 글을 보이지 않는다)
                    continuation.resume(throwing: FlowError.cancelled)
                } else {
                    continuation.resume(throwing: error ?? FlowError.noIdToken)
                }
            }
        }
        guard let idToken = result.user.idToken?.tokenString else { throw FlowError.noIdToken }
        return Tokens(idToken: idToken, accessToken: result.user.accessToken.tokenString)
    }

    /// 앱으로 돌아온 로그인 주소(URL 스킴) — 구글 것이면 true
    static func handle(_ url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    static func signOut() {
        GIDSignIn.sharedInstance.signOut()
    }
}

extension UIApplication {
    /// 지금 맨 위 화면 — 로그인 창을 띄울 곳
    var stepUpTopViewController: UIViewController? {
        let scenes = connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
