import Foundation

/// 서버 문지기(`public.access_gate`)가 요청을 막은 까닭 — 안드로이드 `isAccessRequired` · `isUpdateRequired` 와 같다.
/// 둘 다 거절로 굳히지 않는다: 코드를 넣거나 업데이트하면 같은 요청이 다시 된다.
enum ServerGate: Equatable {
    /// 403 · `access_required` — 접속 코드 문(0079), 또는 구글이 아닌 로그인(0126 `email_not_allowed`)
    case accessRequired
    /// 426 · `update_required` — 운영자가 정한 판보다 옛 앱(0120)
    case updateRequired

    static let accessReason = "access_required"
    static let updateReason = "update_required"

    /// - status: HTTP 상태(모르면 nil — supabase-swift 의 PostgrestError 는 상태를 들고 있지 않다)
    /// - message · hint: PostgREST 오류 글의 칸. 다른 오류 글에 같은 낱말이 섞여도 잘못 읽지 않게 칸 값으로 본다
    static func classify(status: Int?, message: String?, hint: String?) -> ServerGate? {
        if status == 426 { return .updateRequired }
        if let status, !(400...499).contains(status) { return nil }
        if message == updateReason || hint == updateReason { return .updateRequired }
        if status == nil || status == 403, message == accessReason || hint == accessReason { return .accessRequired }
        return nil
    }

    /// PostgREST 가 돌려준 오류 글(JSON)에서
    static func classify(status: Int?, body: Data?) -> ServerGate? {
        let object = body.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        return classify(status: status, message: object?["message"] as? String, hint: object?["hint"] as? String)
    }

    /// supabase-swift 가 던진 오류에서. 라이브러리 판마다 칸 이름이 조금씩 달라 형(PostgrestError · HTTPError)에 묶지 않고
    /// 칸 이름(message · hint · response · data)으로 읽는다
    static func of(_ error: Error) -> ServerGate? {
        var message: String?
        var hint: String?
        var status: Int?
        var body: Data?
        for child in Mirror(reflecting: error).children {
            switch child.label {
            case "message": message = child.value as? String
            case "hint": hint = child.value as? String
            case "response": status = (child.value as? HTTPURLResponse)?.statusCode
            case "data": body = child.value as? Data
            default: break
            }
        }
        if let found = classify(status: status, message: message, hint: hint) { return found }
        return body.flatMap { classify(status: status, body: $0) }
    }
}
