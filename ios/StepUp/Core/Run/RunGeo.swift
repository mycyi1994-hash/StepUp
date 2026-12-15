import Foundation

/// 위경도 한 점(안드로이드 `domain/GeoPoint`)
struct GeoPoint: Codable, Equatable, Sendable {
    var lat: Double
    var lng: Double
}

/// 두 점 사이 거리(m) — 안드로이드 `haversineMeters`(domain/RunCourse.kt)와 같은 식 · 같은 지구 반지름
func haversineMeters(_ a: GeoPoint, _ b: GeoPoint) -> Double {
    let r = 6_371_000.0
    let dLat = (b.lat - a.lat) * .pi / 180
    let dLng = (b.lng - a.lng) * .pi / 180
    let s = sin(dLat / 2) * sin(dLat / 2) +
        cos(a.lat * .pi / 180) * cos(b.lat * .pi / 180) * sin(dLng / 2) * sin(dLng / 2)
    return r * 2 * atan2(s.squareRoot(), (1 - s).squareRoot())
}

/// 시각이 붙은 경로 점(안드로이드 `TrackPoint`) — [at] 은 epoch 밀리초(서버 판정이 같은 단위로 읽는다)
struct TrackPoint: Codable, Equatable, Sendable {
    var lat: Double
    var lng: Double
    var at: Int64

    var geo: GeoPoint { GeoPoint(lat: lat, lng: lng) }
}

/// 경로 문자열 `위도,경도,시각ms;…` — 안드로이드 `domain/RunTrack.kt` 와 같은 모양(좌표 소수 6자리).
/// 이 모양을 바꾸면 서버(record_session)의 경로 판정이 조용히 틀어진다.
enum RunTrack {
    static let coordDecimals = 6

    /// 자바 `Math.round(x * 1e6) / 1e6` 과 같게(반은 위로 — 음수에서도 floor(x + 0.5))
    static func trimmed(_ value: Double) -> String {
        let factor = 1_000_000.0
        let rounded = (value * factor + 0.5).rounded(.down) / factor
        return "\(rounded)"
    }

    static func encode(_ points: [TrackPoint]) -> String {
        points.map { "\(trimmed($0.lat)),\(trimmed($0.lng)),\($0.at)" }.joined(separator: ";")
    }

    /// 읽을 수 없는 조각은 건너뛴다(한 점이 깨졌다고 나머지를 버리지 않는다)
    static func decode(_ raw: String) -> [TrackPoint] {
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [] }
        return raw.split(separator: ";", omittingEmptySubsequences: false).compactMap { chunk in
            let parts = chunk.split(separator: ",", omittingEmptySubsequences: false)
            guard parts.count == 3,
                  let lat = Double(parts[0]), let lng = Double(parts[1]), let at = Int64(parts[2]) else { return nil }
            return TrackPoint(lat: lat, lng: lng, at: at)
        }
    }
}
