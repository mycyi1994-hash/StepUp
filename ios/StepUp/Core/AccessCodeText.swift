import Foundation

/// 접속 코드 글 다루기(안드로이드 `pastedAccessCode`) — 코드 모양은 서버가 정하고 서버가 다시 맞춘다.
enum AccessCodeText {
    private static let dashed = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9])([A-Za-z0-9]{4})-([A-Za-z0-9]{4})(?![A-Za-z0-9])")
    private static let bare = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9])[A-Z0-9]{8}(?![A-Za-z0-9])")

    /// 공유받은 글을 통째로 붙여 넣었을 때 코드만 꺼낸다 — 글 안에 XXXX-XXXX(또는 대문자 8자)가 있으면 그것.
    /// 코드 글자(영문 · 숫자 · '-')만 쳤으면 그대로 둔다
    static func pasted(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.allSatisfy({ ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "-" }) { return raw }
        let range = NSRange(raw.startIndex..., in: raw)
        for regex in [dashed, bare] {
            if let match = regex.firstMatch(in: raw, range: range), let r = Range(match.range, in: raw) {
                return String(raw[r])
            }
        }
        return raw
    }

    /// 들어가기 버튼을 켤 만큼 쳤는가(영문 · 숫자 6자 이상)
    static func ready(_ code: String) -> Bool {
        code.filter { $0.isLetter || $0.isNumber }.count >= 6
    }
}
