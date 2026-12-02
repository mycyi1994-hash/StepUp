import SwiftUI
import XCTest
@testable import StepUp

/// 함께 뛰기 크루 · 대기실 · 결과 — 안드로이드 `CrewV3ShotsTest` · `TogetherShotsTest` · `TogetherMoreShotsTest` 와 같은 장면 이름 · 같은 견본 값
final class TogetherCrewShotsTests: ShotTestCase {
    let gongdeok = GeoPoint(lat: 37.5436, lng: 126.9516)
    let track: [GeoPoint] = [
        (37.5446, 126.9515), (37.5458, 126.9540), (37.5475, 126.9556), (37.5490, 126.9541), (37.5487, 126.9510),
        (37.5470, 126.9490), (37.5452, 126.9495), (37.5446, 126.9515),
    ].map { GeoPoint(lat: $0.0, lng: $0.1) }
    var course: RoomCourse { RoomCourse(name: "공덕 한 바퀴", km: 3.2, points: track) }
    let now = RunController.nowMs()

    /// 크루 지도는 타일을 그 자리에서 받아 한 장으로(안드로이드 캡처의 지도와 같은 출처)
    @MainActor func useMap() {
        CrewMapShot.provider = { focus, route, size in
            TogetherCrewShotsTests.mapImage(focus: focus, route: route, size: size)
        }
    }

    /// [focus] 가 다 들어오는 가장 큰 줌(가장자리 40pt — 앱 `StepUpTileMap` 과 같게)으로 가운데를 맞춘 그림
    static func mapImage(focus: [GeoPoint], route: [GeoPoint], size: CGSize) -> UIImage? {
        guard !focus.isEmpty, size.width > 80, size.height > 80 else { return nil }
        func world(_ p: GeoPoint, _ z: Int) -> CGPoint {
            let n = pow(2.0, Double(z)) * 256
            let s = sin(p.lat * .pi / 180)
            return CGPoint(x: (p.lng + 180) / 360 * n, y: (0.5 - log((1 + s) / (1 - s)) / (4 * .pi)) * n)
        }
        var zoom = 17
        while zoom > 3 {
            let ws = focus.map { world($0, zoom) }
            let w = (ws.map(\.x).max() ?? 0) - (ws.map(\.x).min() ?? 0)
            let h = (ws.map(\.y).max() ?? 0) - (ws.map(\.y).min() ?? 0)
            if w <= size.width - 80 && h <= size.height - 80 { break }
            zoom -= 1
        }
        let lat = (focus.map(\.lat).max()! + focus.map(\.lat).min()!) / 2
        let lng = (focus.map(\.lng).max()! + focus.map(\.lng).min()!) / 2
        return ShotTiles.image(track: route, center: GeoPoint(lat: lat, lng: lng), zoom: zoom, size: size,
                               route: UIColor(CrewV3.violet), pins: false)
    }

    // MARK: 견본

    func crewRow(_ id: String, _ name: String, bg: Int, area: String = "마포구", members: Int, weekKm: Double, recruiting: Bool = true,
                 joined: Bool = false) -> CrewRow {
        let object: [String: Any] = [
            "id": id, "name": name, "area": area, "member_count": members, "week_km": weekKm, "recruiting": recruiting,
            "image_bg": bg, "joined": joined, "lat": gongdeok.lat, "lng": gongdeok.lng, "capacity": 30, "level": 3,
            "tagline": "퇴근하고 공덕역에서 같이 달려요.", "join_policy": "APPROVAL",
        ]
        return try! JSONDecoder().decode(CrewRow.self, from: JSONSerialization.data(withJSONObject: object))
    }

    var rooms: [CrewRoomCardV3] {
        [
            CrewRoomCardV3(id: 8801, name: "공덕 한 바퀴", status: "LOBBY", members: 4, capacity: 10, mine: false, kicked: false, remote: false,
                           meetPlace: "공덕역 2번 출구", meetPoint: gongdeok, course: course, planAtMs: now + 100 * 60_000,
                           memberNames: ["준호", "소라", "현우", "지연"]),
            CrewRoomCardV3(id: 8802, name: "준호님의 크루 달리기", status: "LOBBY", members: 2, capacity: 20, mine: false, kicked: false,
                           remote: true, meetPlace: nil, meetPoint: nil, course: nil, planAtMs: now + 9 * 60_000, memberNames: ["지연", "민수"]),
            CrewRoomCardV3(id: 8803, name: "경의선숲길 왕복", status: "LOBBY", members: 6, capacity: 20, mine: false, kicked: false,
                           remote: false, meetPlace: "공덕역 5번 출구", meetPoint: nil,
                           course: RoomCourse(name: "경의선숲길 왕복", km: 5.0, points: track), planAtMs: now + 4 * 86_400_000,
                           memberNames: ["소라", "하나", "유진"]),
        ]
    }

    // MARK: 크루 탭

    @MainActor func testCrewTab() {
        useMap()
        let rooms = self.rooms
        shotBoth("C_crew-07_tab") {
            CrewTabMineV3(crewName: "퇴근런 크루", crewBg: 0, members: 25, multi: true, rooms: rooms, roomsFailed: false, doneToday: false,
                          crewPoint: self.gongdeok, onHome: {}, onChoose: {}, onFind: {}, onOpenRun: {}, onOpenRoom: { _ in })
        }
        let finds = [
            crewRow("afterwork", "퇴근런 크루", bg: 0, members: 25, weekKm: 142),
            crewRow("dawn", "한강 새벽런", bg: 1, members: 48, weekKm: 210, recruiting: false),
            crewRow("forest", "경의선숲길 러너스", bg: 2, area: "용산구", members: 12, weekKm: 38),
            crewRow("lunch", "공덕 점심런", bg: 3, members: 8, weekKm: 21.5),
        ].map(CrewFindItemV3.of)
        shotBoth("C_crew-01_find") {
            CrewTabFindV3(crews: finds, loading: false, failed: false, area: "마포구", near: true, recruitingOnly: false,
                          onNear: {}, onNationwide: {}, onRecruiting: {}, onOpen: { _ in }, onCreate: {}, onMine: nil, onRetry: {})
        }
    }
}
