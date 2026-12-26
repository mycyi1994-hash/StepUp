import CryptoKit
import Foundation

/// 로그인 한 번에 쓰는 일회용 값 — 공급자(구글 · 애플)에는 해시를, 서버(Supabase)에는 원래 값을 보낸다.
/// 서버가 원래 값을 해시해 ID 토큰 안의 값과 맞대어 본다(안드로이드 GoogleSignIn.kt 의 newNonce 와 같은 방식).
struct Nonce {
    let raw: String
    var hashed: String { Nonce.sha256(raw) }

    static func make(length: Int = 32) -> Nonce {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var generator = SystemRandomNumberGenerator()
        let raw = String((0..<length).map { _ in charset.randomElement(using: &generator)! })
        return Nonce(raw: raw)
    }

    static func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
