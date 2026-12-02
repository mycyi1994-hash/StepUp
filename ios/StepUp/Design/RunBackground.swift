import SwiftUI
import UIKit

/// 장소 · 시간대에 따라 바뀌는 배경 사진(안드로이드 `ui/background/RunBackground.kt` — 규칙 그대로).
/// 고르는 순서: ① 장소 + 시간대 사진 → ② 장소 기본 1장 + 색보정 → ③ 같은 종류 대표 사진 → ④ 기본 = 망원 한강공원 저녁.
/// 사진 · 장소 목록은 `Resources/Backgrounds/`(ios/tools/import_backgrounds.py 가 안드로이드 assets/backgrounds 에서 옮긴다).
enum TimeOfDay: String, CaseIterable, Sendable { case dawn, day, dusk, night }

enum SpotKind: String, CaseIterable, Codable, Sendable {
    case hangang = "HANGANG", river = "RIVER", stream = "STREAM", lake = "LAKE", park = "PARK"
    case mountain = "MOUNTAIN", trail = "TRAIL", track = "TRACK", city = "CITY", beach = "BEACH"
}

struct Spot: Codable, Equatable, Hashable, Sendable {
    let id: String
    let name: String
    let kind: SpotKind
    let lat: Double
    let lng: Double
    var radiusM: Int = 800
    var region: String = ""
    var district: String = ""

    enum CodingKeys: String, CodingKey { case id, name, kind, lat, lng, radiusM, region, district }

    init(id: String, name: String, kind: SpotKind, lat: Double, lng: Double, radiusM: Int = 800, region: String = "", district: String = "") {
        self.id = id
        self.name = name
        self.kind = kind
        self.lat = lat
        self.lng = lng
        self.radiusM = radiusM
        self.region = region
        self.district = district
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = (try? c.decode(SpotKind.self, forKey: .kind)) ?? .park
        lat = try c.decode(Double.self, forKey: .lat)
        lng = try c.decode(Double.self, forKey: .lng)
        radiusM = try c.decodeIfPresent(Int.self, forKey: .radiusM) ?? 800
        region = try c.decodeIfPresent(String.self, forKey: .region) ?? ""
        district = try c.decodeIfPresent(String.self, forKey: .district) ?? ""
    }
}

/// 장소 목록(spots.json)
enum Spots {
    private struct File: Decodable { let spots: [Spot] }

    nonisolated(unsafe) private static var loaded: [Spot]?
    private static let lock = NSLock()

    static var all: [Spot] {
        lock.lock()
        defer { lock.unlock() }
        if let loaded { return loaded }
        let list: [Spot] = Bundle.main.url(forResource: "spots", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(File.self, from: $0).spots } ?? []
        loaded = list
        return list
    }

    static func byId(_ id: String?) -> Spot? { id.flatMap { key in all.first { $0.id == key } } }

    /// 글 속 장소 이름(크루 활동 지역 · 모이는 곳 · 코스 동네)으로 — 가장 긴 낱말이 맞는 장소
    static func match(_ text: String?) -> Spot? { matchIn(all, text) }

    static func matchIn(_ spots: [Spot], _ text: String?) -> Spot? {
        guard let text, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let t = text.replacingOccurrences(of: " ", with: "")
        var best: (Spot, Int)?
        for spot in spots {
            let hit = keywords(spot).filter { $0.count >= 2 && t.contains($0) }.map(\.count).max()
            if let hit, hit > (best?.1 ?? 0) { best = (spot, hit) }
        }
        return best?.0
    }

    private static let generic = ["한강공원", "국가정원", "호수공원", "공원", "해변", "해안산책로", "산책로", "수변길", "성곽길", "숲길", "호수", "습지",
                                  "해안", "구름산책로", "서우봉", "둘레길"]

    private static func keywords(_ spot: Spot) -> [String] {
        let name = spot.name.replacingOccurrences(of: " ", with: "")
        var stripped = name
        for suffix in generic where stripped.hasSuffix(suffix) { stripped.removeLast(suffix.count) }
        let parts = spot.name.split(whereSeparator: { $0 == " " || $0 == "·" }).map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !generic.contains($0) }
        var out: [String] = []
        for k in [name, stripped] + parts where !out.contains(k) { out.append(k) }
        return out
    }

    static func nearest(lat: Double, lng: Double) -> Spot? { RunBackground.nearest(all, lat: lat, lng: lng) }
}

enum RunBackground {
    static let defaultKey = "bg_mangwon_dusk"

    static func timeOf(hour: Int) -> TimeOfDay {
        switch hour {
        case 5...7: return .dawn
        case 8...16: return .day
        case 17...19: return .dusk
        default: return .night
        }
    }

    static func now() -> TimeOfDay { timeOf(hour: Calendar.current.component(.hour, from: Date())) }

    /// 좌표에서 가장 가까운 장소(그 장소 반경 안)
    static func nearest(_ spots: [Spot], lat: Double, lng: Double) -> Spot? {
        var best: (Spot, Double)?
        for spot in spots {
            let d = haversineMeters(GeoPoint(lat: lat, lng: lng), GeoPoint(lat: spot.lat, lng: spot.lng))
            if d <= Double(spot.radiusM), d < (best?.1 ?? .infinity) { best = (spot, d) }
        }
        return best?.0
    }

    /// "자주 달리는 곳" — 시작 자리마다 반경 안 장소를 세어 가장 많은 곳(같으면 최근 — [starts] 는 최근부터)
    static func frequent(_ spots: [Spot], starts: [GeoPoint]) -> Spot? {
        var order: [Spot] = []
        var counts: [Spot: Int] = [:]
        for start in starts {
            guard let spot = nearest(spots, lat: start.lat, lng: start.lng) else { continue }
            if counts[spot] == nil { order.append(spot) }
            counts[spot, default: 0] += 1
        }
        var best: Spot?
        for spot in order where (counts[spot] ?? 0) > (best.flatMap { counts[$0] } ?? 0) { best = spot }
        return best
    }

    struct Pick: Equatable {
        let key: String
        /// 장소 기본 1장을 시간대로 색보정
        let grade: TimeOfDay?
    }

    /// 있는 사진 이름에서 가장 잘 맞는 것
    static func resolve(have: Set<String>, spot: Spot?, time: TimeOfDay, kind: SpotKind?) -> Pick {
        let t = time.rawValue
        var candidates: [(String, Bool)] = []
        if let spot {
            candidates.append(("bg_\(spot.id)_\(t)", false))
            candidates.append(("bg_\(spot.id)", true))
        }
        if let kind {
            let k = kind.rawValue.lowercased()
            candidates.append(("bg_kind_\(k)_\(t)", false))
            candidates.append(("bg_kind_\(k)", true))
        }
        candidates.append((defaultKey, false))
        let hit = candidates.first { have.contains($0.0) } ?? (defaultKey, false)
        return Pick(key: hit.0, grade: hit.1 ? time : nil)
    }

    /// 장소를 모를 때의 종류 — 같은 글은 늘 같은 종류(자바 hashCode — 안드로이드와 같은 사진)
    static func kindFor(_ seed: String) -> SpotKind {
        let kinds: [SpotKind] = [.hangang, .city, .river, .park, .lake, .stream]
        let h = Int(javaHash(seed))
        return kinds[abs(h % kinds.count)]
    }

    /// 앱에 넣은 사진 이름(장소 × 시간대 넉 장 + 종류 대표 × 넉 장) — 묶음에 실제로 있는 것만
    static let have: Set<String> = {
        var out = Set<String>()
        let times = TimeOfDay.allCases.map(\.rawValue)
        let keys = Spots.all.flatMap { s in times.map { "bg_\(s.id)_\($0)" } } +
            SpotKind.allCases.flatMap { k in times.map { "bg_kind_\(k.rawValue.lowercased())_\($0)" } } + [defaultKey]
        for key in keys where Bundle.main.url(forResource: key, withExtension: "webp") != nil { out.insert(key) }
        return out
    }()

    /// 시간대 색보정 [밝기, 채도, 파랑 치우침](안드로이드 `gradeFor`)
    static func grade(_ time: TimeOfDay) -> (brightness: Double, saturation: Double, blue: Double) {
        switch time {
        case .dawn: return (0.92, 0.85, 0.06)
        case .day: return (1.05, 0.95, 0.02)
        case .dusk: return (0.85, 0.9, 0.08)
        case .night: return (0.55, 0.75, 0.14)
        }
    }

    // MARK: 사진 풀기

    nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 48 * 1024 * 1024
        return c
    }()

    /// 사진 하나 — [maxWidthPx] 에 맞춰 줄여 푼다(원본 폭 1080 기준 반 · 4분의 1)
    static func image(_ key: String, maxWidthPx: CGFloat) -> UIImage? {
        let sample: CGFloat = maxWidthPx <= 0 ? 1 : (maxWidthPx * 4 <= 1080 ? 4 : (maxWidthPx * 2 <= 1080 ? 2 : 1))
        let cacheKey = "\(key)@\(Int(sample))" as NSString
        if let hit = cache.object(forKey: cacheKey) { return hit }
        guard let url = Bundle.main.url(forResource: key, withExtension: "webp"),
              let full = UIImage(contentsOfFile: url.path) else { return nil }
        let image: UIImage
        if sample > 1 {
            let size = CGSize(width: full.size.width / sample, height: full.size.height / sample)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            image = UIGraphicsImageRenderer(size: size, format: format).image { _ in full.draw(in: CGRect(origin: .zero, size: size)) }
        } else {
            image = full
        }
        cache.setObject(image, forKey: cacheKey, cost: Int(image.size.width * image.size.height * 4))
        return image
    }
}

/// 장소 사진(안드로이드 `rememberPlacePhoto`) — 이름이 맞는 장소 → 좌표 반경 안 장소 → 씨앗의 종류 대표. 다 풀릴 때까지는 빈 면
struct PlacePhoto: View {
    let place: String?
    var lat: Double?
    var lng: Double?
    var seed: String?
    var widthPt: CGFloat = 393
    var time: TimeOfDay = RunBackground.now()

    @State private var image: UIImage?

    var body: some View {
        let pick = Self.pick(place: place, lat: lat, lng: lng, seed: seed ?? place ?? "", time: time)
        ZStack {
            if let image {
                let g = pick.grade.map(RunBackground.grade)
                Image(uiImage: image).resizable().scaledToFill()
                    .saturation(g?.saturation ?? 1)
                    .brightness(g.map { $0.brightness - 1 } ?? 0)
                    .overlay(g.map { Color.blue.opacity($0.blue) })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .task(id: pick.key) {
            let key = pick.key
            let px = widthPt * UIScreen.main.scale
            image = await Task.detached(priority: .utility) { RunBackground.image(key, maxWidthPx: px) }.value
        }
    }

    static func pick(place: String?, lat: Double?, lng: Double?, seed: String, time: TimeOfDay) -> RunBackground.Pick {
        let spot = Spots.match(place) ?? {
            guard let lat, let lng else { return nil }
            return Spots.nearest(lat: lat, lng: lng)
        }()
        return RunBackground.resolve(have: RunBackground.have, spot: spot, time: time, kind: spot?.kind ?? RunBackground.kindFor(seed))
    }
}
