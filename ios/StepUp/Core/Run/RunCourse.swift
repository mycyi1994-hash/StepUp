import Foundation

/// 러닝 코스 — GPS 로 기록한 실제 경로(안드로이드 `domain/RunCourse.kt`).
/// 좌표는 글자 하나로 보관한다(`위도,경도;위도,경도;…`). 서버는 이 글자(길)로 코스를 찾는다 — 모양을 바꾸지 않는다.
struct RunCourse: Codable, Equatable, Identifiable, Sendable {
    var id: Int64
    var name: String
    var area: String
    var distanceKm: Double
    var elevationM: Int
    var points: [GeoPoint]
    var author: String
    /// 내가 만든 코스
    var mine: Bool
    /// 코스 게시판에 공유했는지
    var shared: Bool
    var likes: Int
    var liked: Bool
    var runCount: Int
    /// epoch ms
    var createdAt: Int64

    /// 게시판(서버) 코스의 폰 번호는 서버 번호에 이 값을 더한다 — 폰에서 만든 코스와 섞이지 않게
    static let serverIdBase: Int64 = 1_000_000_000_000

    /// 완주 보상(SUP) — 거리에 정비례(서버 없이 도는 폰 경제용)
    var reward: Double { CourseRewards.forDistance(distanceKm) }

    /// 서버가 주는 완주 보상의 최대치 — 게시판의 **남이 만든** 코스에만, km 를 버린 값으로(0024 course_run_submit). 체험 · 내 코스는 0
    var serverReward: Double {
        guard id >= Self.serverIdBase, !mine else { return 0 }
        return min(max(distanceKm.rounded(.down), 0), CourseRewards.maxReward)
    }

    /// 좌표가 없으면 지도를 그릴 수 없다
    var hasTrack: Bool { points.count >= 2 }

    func normalized() -> [(Double, Double)] { RunCourseGeo.normalizedTrack(points) }

    /// 코틀린 `"${lat},${lng}"`(Double.toString) 과 같은 글자 — 같은 길이 서버에서 같은 코스로 찾아진다
    func encode() -> String { Self.encode(points) }

    static func encode(_ points: [GeoPoint]) -> String {
        points.map { "\(RunCourseGeo.javaDouble($0.lat)),\(RunCourseGeo.javaDouble($0.lng))" }.joined(separator: ";")
    }

    static func decode(_ raw: String) -> [GeoPoint] {
        raw.split(separator: ";", omittingEmptySubsequences: false).compactMap { chunk in
            let parts = chunk.split(separator: ",", omittingEmptySubsequences: false)
            guard parts.count == 2, let lat = Double(parts[0]), let lng = Double(parts[1]) else { return nil }
            return GeoPoint(lat: lat, lng: lng)
        }
    }

    /// 검색어가 이름 · 동네 · 만든 사람 중 하나에 걸리는지. 빈 검색어는 전부 통과
    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return true }
        return name.localizedCaseInsensitiveContains(q) || area.localizedCaseInsensitiveContains(q) || author.localizedCaseInsensitiveContains(q)
    }

    /// 출발점이 이 자리에서 [meters] 안인가(아주 러프하게)
    func startsNear(_ point: GeoPoint, meters: Double = 400) -> Bool {
        guard let first = points.first else { return false }
        return haversineMeters(first, point) <= meters
    }
}

/// 완주 보상 규칙 — 거리 1km 당 정액
enum CourseRewards {
    /// 1km 완주당 SUP
    static let supPerKm = 1.0
    /// 한 코스에서 받을 수 있는 최대 보상(하프코스 이상은 같다)
    static let maxReward = 42.0

    static func forDistance(_ km: Double) -> Double {
        min(max(km * supPerKm, 0), maxReward)
    }
}

/// 코스 러닝 규칙(안드로이드 `WalkScreen` · `CourseRepository` 의 상수)
enum RunCourseRules {
    /// 코스 선에서 이만큼(m) 넘게 떨어지면 이탈(K05)
    static let offCourseMeters = 60.0
    /// 이탈이 이만큼(ms) 이어지면 한 번 알린다
    static let offCourseMs: Int64 = 15_000
    /// 코스 거리의 98% 이상 달리면 완주(GPS 오차 허용)
    static let finishRatio = 0.98
    /// 코스로 만들 수 있는 가장 짧은 길(km)
    static let minCourseKm = 0.2

    static func finished(sessionKm: Double, courseKm: Double) -> Bool {
        sessionKm >= courseKm * finishRatio
    }

    /// 지금 자리가 코스에서 벗어났는가 — 흐린 위치(오차 50m 초과)로는 보지 않는다
    static func offCourse(here: GeoPoint?, accurate: Bool, course: [GeoPoint]) -> Bool {
        guard let here, accurate, course.count >= 2 else { return false }
        return RunCourseGeo.distanceToPathMeters(here, course) > offCourseMeters
    }
}

enum RunCourseGeo {
    /// 코틀린 `Double.toString()` — 정수면 `.0`, 아주 작거나 큰 수는 지수(코스 좌표는 늘 보통 범위)
    static func javaDouble(_ value: Double) -> String {
        if value.isFinite, value == value.rounded(), abs(value) < 1e7 { return String(format: "%.1f", value) }
        return "\(value)"
    }

    /// 좌표를 0..1 화면 비율로 편다 — 경도는 cos(위도)만큼 좁히고 짧은 축은 가운데로
    static func normalizedTrack(_ points: [GeoPoint]) -> [(Double, Double)] {
        guard points.count >= 2 else { return [] }
        let lats = points.map(\.lat)
        let lngs = points.map(\.lng)
        let minLat = lats.min() ?? 0
        let maxLat = lats.max() ?? 0
        let minLng = lngs.min() ?? 0
        let maxLng = lngs.max() ?? 0
        let midLat = (minLat + maxLat) / 2
        let scaleLng = max(cos(midLat * .pi / 180), 0.05)
        let spanY = max(maxLat - minLat, 1e-6)
        let spanX = max((maxLng - minLng) * scaleLng, 1e-6)
        let span = max(spanX, spanY)
        let padX = (span - spanX) / 2
        let padY = (span - spanY) / 2
        return points.map { p in
            let x = ((p.lng - minLng) * scaleLng + padX) / span
            let y = 1.0 - ((p.lat - minLat) + padY) / span
            return (min(max(x, 0), 1), min(max(y, 0), 1))
        }
    }

    /// 소수 둘째 자리(약 1km)로 뭉갠 좌표(반은 위로 — 자바 `RoundingMode.HALF_UP`)
    static func coarse(_ p: GeoPoint) -> GeoPoint {
        GeoPoint(lat: coarse(p.lat), lng: coarse(p.lng))
    }

    static func coarse(_ value: Double) -> Double {
        let decimal = NSDecimalNumber(string: "\(value)")
        let handler = NSDecimalNumberHandler(roundingMode: .plain, scale: 2, raiseOnExactness: false,
                                             raiseOnOverflow: false, raiseOnUnderflow: false, raiseOnDivideByZero: false)
        return decimal.rounding(accordingToBehavior: handler).doubleValue
    }

    /// 한 점에서 경로(꺾은선)까지 가장 가까운 거리(m) — 그 점 둘레를 평면으로 펴서 선분까지 잰다. 경로가 비었으면 무한대
    static func distanceToPathMeters(_ point: GeoPoint, _ path: [GeoPoint]) -> Double {
        guard !path.isEmpty else { return .infinity }
        if path.count == 1 { return haversineMeters(point, path[0]) }
        let r = 6_371_000.0
        let cosLat = cos(point.lat * .pi / 180)
        func x(_ g: GeoPoint) -> Double { (g.lng - point.lng) * .pi / 180 * cosLat * r }
        func y(_ g: GeoPoint) -> Double { (g.lat - point.lat) * .pi / 180 * r }
        var best = Double.infinity
        for i in 1..<path.count {
            let ax = x(path[i - 1])
            let ay = y(path[i - 1])
            let dx = x(path[i]) - ax
            let dy = y(path[i]) - ay
            let len2 = dx * dx + dy * dy
            let t: Double = len2 <= 0 ? 0 : min(max((-ax * dx - ay * dy) / len2, 0), 1)
            let px = ax + t * dx
            let py = ay + t * dy
            best = min(best, (px * px + py * py).squareRoot())
        }
        return best
    }

    /// 경로 전체 길이(km)
    static func trackDistanceKm(_ points: [GeoPoint]) -> Double {
        guard points.count >= 2 else { return 0 }
        var total = 0.0
        for i in 1..<points.count { total += haversineMeters(points[i - 1], points[i]) }
        return total / 1000
    }

    /// 좌표를 솎아낸다 — 직전에 남긴 점에서 [minMeters] 이상 움직였을 때만 새 점
    static func simplify(_ points: [GeoPoint], minMeters: Double = 12) -> [GeoPoint] {
        guard points.count >= 2, let first = points.first else { return points }
        var out = [first]
        for p in points.dropFirst() where haversineMeters(out[out.count - 1], p) >= minMeters {
            out.append(p)
        }
        if out.count < 2, let last = points.last { out.append(last) }
        return out
    }
}

// MARK: - 기본 코스(안드로이드 `ParkCourses` 판 3 — 큰 공원 안을 도는 고리)

struct ParkLoop: Sendable {
    let name: String
    let area: String
    let center: GeoPoint
    let halfNorthM: Double
    let halfEastM: Double
    let shape: [Double]

    func track() -> [GeoPoint] {
        ParkCourses.parkLoop(center: center, radiusNorthM: halfNorthM * ParkCourses.fit, radiusEastM: halfEastM * ParkCourses.fit,
                             shape: shape, spacingM: ParkCourses.spacingM)
    }

    /// 이 공원 상자 안에 있는 좌표인가
    func contains(_ point: GeoPoint) -> Bool {
        let north = (point.lat - center.lat) * ParkCourses.metersPerDegreeLat
        let east = (point.lng - center.lng) * ParkCourses.metersPerDegreeLng(center.lat)
        return abs(north) <= halfNorthM && abs(east) <= halfEastM
    }
}

enum ParkCourses {
    /// 데모 코스의 판 번호 — 좌표를 고치면 올린다(안드로이드와 같게)
    static let version = 3
    /// 기본 코스의 "만든 사람"
    static let author = "StepUp"
    static let spacingM = 40.0
    static let fit = 0.86
    static let metersPerDegreeLat = 111_320.0

    static func metersPerDegreeLng(_ lat: Double) -> Double {
        metersPerDegreeLat * max(cos(lat * .pi / 180), 0.01)
    }

    static let parks: [ParkLoop] = [
        ParkLoop(name: "서울숲 순환", area: "성수", center: GeoPoint(lat: 37.5444, lng: 127.0374), halfNorthM: 380, halfEastM: 430,
                 shape: [1.0, 0.93, 0.97, 0.89, 1.0, 0.92, 0.96, 0.9, 0.98, 0.91, 0.95, 0.94]),
        ParkLoop(name: "올림픽공원 순환", area: "송파", center: GeoPoint(lat: 37.5202, lng: 127.1216), halfNorthM: 420, halfEastM: 580,
                 shape: [0.98, 1.0, 0.92, 0.95, 0.9, 1.0, 0.94, 0.97, 0.89, 0.96, 0.93, 0.99]),
        ParkLoop(name: "여의도공원 순환", area: "여의도", center: GeoPoint(lat: 37.5265, lng: 126.9240), halfNorthM: 480, halfEastM: 130,
                 shape: [1.0, 0.96, 0.99, 0.94, 1.0, 0.97, 1.0, 0.95, 0.98, 0.93, 0.99, 0.96]),
        ParkLoop(name: "평화의공원 순환", area: "상암", center: GeoPoint(lat: 37.5700, lng: 126.8850), halfNorthM: 330, halfEastM: 430,
                 shape: [0.95, 1.0, 0.91, 0.97, 0.93, 0.99, 0.9, 0.96, 1.0, 0.92, 0.98, 0.94]),
        ParkLoop(name: "보라매공원 순환", area: "동작", center: GeoPoint(lat: 37.4928, lng: 126.9203), halfNorthM: 290, halfEastM: 340,
                 shape: [1.0, 0.92, 0.98, 0.9, 0.96, 0.94, 1.0, 0.91, 0.97, 0.93, 0.99, 0.95]),
    ]

    /// 한 점을 중심으로 도는 닫힌 고리 — 방향마다 기준점 하나, 그 사이를 캣멀롬 곡선으로. 마지막 점은 첫 점과 같다
    static func parkLoop(center: GeoPoint, radiusNorthM: Double, radiusEastM: Double, shape: [Double], spacingM: Double) -> [GeoPoint] {
        guard shape.count >= 3 else { return [] }
        let perLng = metersPerDegreeLng(center.lat)
        let n = shape.count
        var anchors: [GeoPoint] = []
        for (index, scale) in shape.enumerated() {
            let angle = 2 * Double.pi * Double(index) / Double(n)
            let lat = center.lat + radiusNorthM * scale * cos(angle) / metersPerDegreeLat
            let lng = center.lng + radiusEastM * scale * sin(angle) / perLng
            anchors.append(GeoPoint(lat: lat, lng: lng))
        }
        var out: [GeoPoint] = []
        for i in 0..<n {
            let p0 = anchors[(i - 1 + n) % n]
            let p1 = anchors[i]
            let p2 = anchors[(i + 1) % n]
            let p3 = anchors[(i + 2) % n]
            let steps = max(Int((haversineMeters(p1, p2) / spacingM).rounded(.up)), 1)
            for s in 0..<steps {
                out.append(catmullRom(p0, p1, p2, p3, Double(s) / Double(steps)))
            }
        }
        if let first = out.first { out.append(first) }
        return out
    }

    private static func catmullRom(_ p0: GeoPoint, _ p1: GeoPoint, _ p2: GeoPoint, _ p3: GeoPoint, _ t: Double) -> GeoPoint {
        let t2 = t * t
        let t3 = t2 * t
        func axis(_ a0: Double, _ a1: Double, _ a2: Double, _ a3: Double) -> Double {
            let linear: Double = 2 * a1 + (-a0 + a2) * t
            let square: Double = (2 * a0 - 5 * a1 + 4 * a2 - a3) * t2
            let cube: Double = (-a0 + 3 * a1 - 3 * a2 + a3) * t3
            return 0.5 * (linear + square + cube)
        }
        return GeoPoint(lat: axis(p0.lat, p1.lat, p2.lat, p3.lat), lng: axis(p0.lng, p1.lng, p2.lng, p3.lng))
    }
}
