import Foundation

/// 장소 이름 검색 · 좌표로 이름 찾기 — MapTiler Geocoding(안드로이드 `PlaceSearchApi` · `PlaceSearch` 와 같은 주소 · 같은 종류 · 같은 규칙).
/// 지도 타일과 같은 키(`MapTiles.key`). 연결이 안 되면 nil.
enum PlaceSearch {
    /// 글에 붙일 장소 — 시설 · 길 이름 · 동네
    static let placeTypes = "poi,address,place,neighbourhood,locality,municipality,major_landform"
    static let regionTypes = "place,municipality,municipal_district,locality,neighbourhood,county"
    static let areaTypes = ["place", "neighbourhood", "municipality", "locality", "municipal_district", "county"]
    static let nameableTypes: Set<String> = ["poi", "address", "place", "neighbourhood", "locality", "municipality", "major_landform"]
    static let poiReachMeters = 120.0

    /// 앱 언어(ko · en · ja · zh, 그 밖은 ko)
    static var language: String {
        let code = Locale.preferredLanguages.first.map { String($0.prefix(2)) } ?? "ko"
        return ["ko", "en", "ja", "zh"].contains(code) ? code : "ko"
    }

    private static func coordinate(_ value: Double) -> String { String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), value) }

    private static func encode(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? text
    }

    struct Feature: Decodable {
        let id: String?
        let text: String?
        let placeType: [String]?
        let center: [Double]?
        let context: [Context]?

        struct Context: Decodable {
            let id: String?
            let text: String?
        }

        enum CodingKeys: String, CodingKey {
            case id, text, center, context
            case placeType = "place_type"
        }

        var kind: String { placeType?.first ?? String((id ?? "").split(separator: ".").first ?? "") }

        var point: GeoPoint? {
            guard let center, center.count >= 2, (-90...90).contains(center[1]), (-180...180).contains(center[0]) else { return nil }
            return GeoPoint(lat: center[1], lng: center[0])
        }

        /// "서울특별시 영등포구 여의공원로" — 시도 · 구 · 길(없으면 동) 이름, 이 장소 이름과 같은 것은 뺀다
        var address: String {
            func level(_ name: String) -> String {
                (context ?? []).first { ($0.id ?? "").split(separator: ".").first.map(String.init) == name }?.text?
                    .trimmingCharacters(in: .whitespaces) ?? ""
            }
            var street = level("address")
            if street.isEmpty { street = level("place") }
            if street.isEmpty { street = level("municipality") }
            let own = (text ?? "").trimmingCharacters(in: .whitespaces)
            var seen: [String] = []
            for part in [level("region"), level("county"), level("municipal_district"), street] where !part.isEmpty && part != own && !seen.contains(part) {
                seen.append(part)
            }
            return seen.joined(separator: " ")
        }

        var place: StoryPlace? {
            guard let point, let name = text?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return nil }
            return StoryPlace(name: String(name.prefix(80)), address: String(address.prefix(120)), lat: point.lat, lng: point.lng)
        }
    }

    private struct Response: Decodable { let features: [Feature]? }

    private static func fetch(_ url: String) async -> [Feature]? {
        guard let address = URL(string: url) else { return nil }
        var request = URLRequest(url: address, timeoutInterval: 6)
        request.setValue(MapTiles.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return (try? JSONDecoder().decode(Response.self, from: data))?.features ?? []
    }

    private static func query(_ text: String, types: String, near: GeoPoint?, limit: Int) -> String {
        var url = "https://api.maptiler.com/geocoding/\(encode(text.trimmingCharacters(in: .whitespaces))).json?key=\(MapTiles.key)"
        url += "&language=\(language)&limit=\(limit)&types=\(types)"
        if let near { url += "&proximity=\(coordinate(near.lng)),\(coordinate(near.lat))" }
        return url
    }

    /// 장소 이름으로 찾는다 — [near] 가까이를 앞에. 이름이 같고 100m 안이면 하나로
    static func search(_ text: String, near: GeoPoint?) async -> [StoryPlace]? {
        guard MapTiles.configured, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return await fetch(query(text, types: placeTypes, near: near, limit: 8)).map { distinct($0.compactMap(\.place)) }
    }

    /// 지역(동 · 구) 이름으로 찾는다 — 위치 없이 "선택한 지역에서" 볼 때
    static func regions(_ text: String, near: GeoPoint?) async -> [StoryPlace]? {
        guard MapTiles.configured, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return await fetch(query(text, types: regionTypes, near: near, limit: 8)).map { distinct($0.compactMap(\.place)) }
    }

    private static func reverse(_ point: GeoPoint, types: String? = nil) -> String {
        var url = "https://api.maptiler.com/geocoding/\(coordinate(point.lng)),\(coordinate(point.lat)).json?key=\(MapTiles.key)&language=\(language)"
        if let types { url += "&types=\(types)" }
        return url
    }

    /// 지도에서 누른 자리의 이름 — 곁(120m) 시설이 있으면 그 이름, 없으면 길 · 동네. 좌표는 누른 자리 그대로
    static func nameAt(_ point: GeoPoint) async -> StoryPlace? {
        guard MapTiles.configured else { return nil }
        let poi = await fetch(reverse(point, types: "poi"))?
            .first { feature in feature.point.map { haversineMeters($0, point) <= poiReachMeters } ?? false }
        var feature = poi
        if feature == nil { feature = await fetch(reverse(point))?.first { nameableTypes.contains($0.kind) } }
        guard let feature, let name = feature.text?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return nil }
        return StoryPlace(name: String(name.prefix(80)), address: String(feature.address.prefix(120)), lat: point.lat, lng: point.lng)
    }

    /// 이 좌표의 동네 이름 — 목록 위 "여의도동"
    static func areaName(_ point: GeoPoint) async -> String? {
        guard MapTiles.configured, let features = await fetch(reverse(point)) else { return nil }
        for type in areaTypes {
            if let hit = features.first(where: { $0.kind == type }), let name = hit.text?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
                return name
            }
        }
        return nil
    }

    private static func distinct(_ places: [StoryPlace]) -> [StoryPlace] {
        var kept: [StoryPlace] = []
        for place in places where !kept.contains(where: { $0.name == place.name && haversineMeters($0.point, place.point) < 100 }) {
            kept.append(place)
        }
        return kept
    }
}
