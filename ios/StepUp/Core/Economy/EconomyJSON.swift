import Foundation

/// 서버 JSON 한 덩어리를 읽는 작은 도우미(안드로이드 각 도메인의 `JsonObject.int / dbl / str` 와 같은 너그러운 읽기).
/// PostgREST 는 numeric 을 숫자로, 가끔 글자로 준다 — 둘 다 받는다. 빠진 칸 · null 은 nil.
struct JSONObject {
    let raw: [String: Any]

    init(_ raw: [String: Any]) {
        self.raw = raw
    }

    /// 응답 본문 → 객체. 배열로 싸여 오면(표를 돌려주는 함수) 첫 줄
    init?(data: Data) {
        guard let any = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        if let object = any as? [String: Any] {
            raw = object
        } else if let array = any as? [Any], let first = array.first as? [String: Any] {
            raw = first
        } else {
            return nil
        }
    }

    /// 표를 돌려주는 함수의 모든 줄
    static func rows(_ data: Data) -> [JSONObject]? {
        guard let any = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        if let array = any as? [Any] { return array.compactMap { ($0 as? [String: Any]).map { JSONObject($0) } } }
        if let object = any as? [String: Any] { return [JSONObject(object)] }
        return nil
    }

    func has(_ key: String) -> Bool {
        guard let value = raw[key] else { return false }
        return !(value is NSNull)
    }

    func double(_ key: String) -> Double? {
        switch raw[key] {
        case let number as NSNumber:
            // 참 · 거짓은 숫자로 읽지 않는다
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            let value = number.doubleValue
            return value.isFinite ? value : nil
        case let text as String:
            return Double(text.trimmingCharacters(in: .whitespaces)).flatMap { $0.isFinite ? $0 : nil }
        default:
            return nil
        }
    }

    func int(_ key: String) -> Int? {
        guard let value = double(key), abs(value) < 9.0e15 else { return nil }
        return Int(value.rounded(.towardZero))
    }

    func int64(_ key: String) -> Int64? {
        if let text = raw[key] as? String, let exact = Int64(text) { return exact }
        if let number = raw[key] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            if let exact = Int64(exactly: number.doubleValue) { return exact }
            return number.int64Value
        }
        return nil
    }

    func string(_ key: String) -> String? {
        raw[key] as? String
    }

    func bool(_ key: String) -> Bool? {
        switch raw[key] {
        case let number as NSNumber where CFGetTypeID(number) == CFBooleanGetTypeID():
            return number.boolValue
        case let text as String:
            return text == "true" ? true : (text == "false" ? false : nil)
        default:
            return nil
        }
    }

    func object(_ key: String) -> JSONObject? {
        (raw[key] as? [String: Any]).map { JSONObject($0) }
    }

    func objects(_ key: String) -> [JSONObject] {
        ((raw[key] as? [Any]) ?? []).compactMap { ($0 as? [String: Any]).map { JSONObject($0) } }
    }

    func strings(_ key: String) -> [String] {
        ((raw[key] as? [Any]) ?? []).compactMap { $0 as? String }
    }

    func ints(_ key: String) -> [Int] {
        ((raw[key] as? [Any]) ?? []).compactMap { item -> Int? in
            if let number = item as? NSNumber { return number.intValue }
            if let text = item as? String { return Int(text) }
            return nil
        }
    }

    /// 서버 시각(timestamptz) → epoch ms
    func millis(_ key: String) -> Int64? {
        string(key).flatMap(EconomyTime.millis)
    }
}

enum EconomyTime {
    /// "2026-12-02T01:02:03.456+00:00" · "2026-12-02 01:02:03+00" 모두
    static func millis(_ iso: String) -> Int64? {
        let text = iso.replacingOccurrences(of: " ", with: "T")
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        for candidate in [text, text + ":00"] {
            if let date = withFraction.date(from: candidate) ?? plain.date(from: candidate) {
                return Int64((date.timeIntervalSince1970 * 1000).rounded())
            }
        }
        return nil
    }

    static func nowMillis() -> Int64 {
        Int64((Date().timeIntervalSince1970 * 1000).rounded())
    }
}

/// 서버 함수가 아직 없다(PostgREST PGRST202) — 안드로이드 `missingServerFunction`
func isMissingServerFunction(_ reason: String) -> Bool {
    reason.contains("Could not find the function") || reason.contains("PGRST202")
}

/// 숫자 글자 — 서버 값을 보일 때(소수 둘째 자리까지, 끝 0 은 지움). 안드로이드 화면의 SUP 표기와 같은 모양
enum EconomyFormat {
    static func sup(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// "12,400"(안드로이드 `"%,d"` — 늘 쉼표 묶음)
    static func whole(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.groupingSize = 3
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// 0.1 → "10%", 0.025 → "2.5%"(퍼센트 기호 없이 숫자만)
    static func percent(_ fraction: Double) -> String {
        let value = (fraction * 1000).rounded() / 10
        return value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }

    /// 2.0 → "2", 1.5 → "1.5"
    static func multiplier(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(format: "%g", rounded)
    }
}
