import Foundation

/// 접속 코드 문(서버 0079 `access_status`)의 답 — 안드로이드 `AccessStatusRow`. 문 · 권한 · 코드는 모두 서버가 정한다.
struct AccessStatus: Codable, Equatable {
    /// OPEN · CLOSED_BETA · OPEN_BETA
    var mode: String = "OPEN"
    var granted: Bool = true
    var source: String?
    var revoked: Bool = false
    var canIssue: Bool = false

    enum CodingKeys: String, CodingKey {
        case mode, granted, source, revoked
        case canIssue = "can_issue"
    }

    init(mode: String = "OPEN", granted: Bool = true, source: String? = nil, revoked: Bool = false, canIssue: Bool = false) {
        self.mode = mode
        self.granted = granted
        self.source = source
        self.revoked = revoked
        self.canIssue = canIssue
    }

    // 서버가 칸을 빼고 보내도 안드로이드 기본값과 같게 읽는다
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.decodeIfPresent(String.self, forKey: .mode) ?? "OPEN"
        granted = try c.decodeIfPresent(Bool.self, forKey: .granted) ?? true
        source = try c.decodeIfPresent(String.self, forKey: .source)
        revoked = try c.decodeIfPresent(Bool.self, forKey: .revoked) ?? false
        canIssue = try c.decodeIfPresent(Bool.self, forKey: .canIssue) ?? false
    }

    /// 막혀 있는가 — 문이 닫혔고 권한이 없다
    var blocked: Bool { mode != "OPEN" && !granted }
}

/// 코드 넣기(`access_redeem`)의 답 — error: not_found · revoked · expired · used_up · too_many · blocked
struct AccessRedeemResult: Codable, Equatable {
    var ok: Bool = false
    var error: String?

    init(ok: Bool = false, error: String? = nil) {
        self.ok = ok
        self.error = error
    }

    // 빠진 칸은 안드로이드 기본값(ok = false)으로
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ok = try c.decodeIfPresent(Bool.self, forKey: .ok) ?? false
        error = try c.decodeIfPresent(String.self, forKey: .error)
    }

    /// 화면에 보일 글의 키(안드로이드 `errorText`)
    static func errorKey(_ error: String?) -> String {
        switch error {
        case "not_found": return "access_error_not_found"
        case "revoked": return "access_error_revoked"
        case "expired": return "access_error_expired"
        case "used_up": return "access_error_used_up"
        case "too_many": return "access_error_too_many"
        case "blocked": return "access_body_revoked"
        default: return "access_error_network"
        }
    }
}
