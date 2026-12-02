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

    // MARK: 크루 보기 · 크루 홈

    func card(_ extra: [String: Any] = [:]) -> CrewCardV3Row {
        var object: [String: Any] = [
            "id": "afterwork", "name": "퇴근런 크루", "tagline": "퇴근하고 공덕역에서 같이 달려요.",
            "leader_note": "처음이어도 괜찮아요. 6분대 페이스로 천천히 갑니다.", "leader_name": "준호", "image_bg": 0, "area": "마포구",
            "lat": gongdeok.lat, "lng": gongdeok.lng, "meet_days": 0b1010, "meet_time": 20 * 60, "run_distance": "D3_5",
            "moods": ["EASY", "BEGINNER"], "member_count": 25, "capacity": 30, "level": 3, "week_km": 142.0, "week_runners": 9,
            "weekly_goal_km": 160, "recruiting": true, "join_policy": "APPROVAL",
        ]
        for (k, v) in extra { object[k] = v }
        return try! JSONDecoder().decode(CrewCardV3Row.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @MainActor func detail(_ card: CrewCardV3Row) -> some View {
        CrewDetailV3Content(card: card, onBack: {}, onMore: {}, onMembers: {}) {
            CrewDetailFooterV3(card: card, busy: false, onApply: {}, onJoinNow: {}, onPending: {}, onMembers: {}, onManage: {})
        }
    }

    @MainActor func testCrewDetail() {
        useMap()
        shotBoth("C_crew-02_view") { self.detail(self.card()) }
        shot("C_crew-03_join_request", dark: false) {
            ZStack(alignment: .bottom) {
                self.detail(self.card())
                Color.black.opacity(0.32)
                CrewJoinSheetV3(crewName: "퇴근런 크루", message: .constant("회사가 공덕이라 퇴근하고 같이 뛰고 싶어요! 5km 정도 달려요"),
                                busy: false, failed: false, onSend: {})
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: RunTone.sheetRadius, topTrailingRadius: RunTone.sheetRadius))
            }
        }
        shotBoth("C_crew-04_join_waiting") { self.detail(self.card(["requested": true, "my_application_id": 905])) }
    }

    @MainActor func testCrewHome() {
        useMap()
        let home = try! JSONDecoder().decode(CrewHomeV3Row.self, from: JSONSerialization.data(withJSONObject: [
            "role": "MEMBER", "owner_id": "u-junho", "member_count": 25, "unread": 3,
            "meeting": ["id": 77, "title": "퇴근 후, 가볍게 3km"], "notice": ["id": 61, "title": "오늘도 천천히 3km 함께 달려요"],
            "week": ["km": 126.0, "runners": 9, "goal_km": 160],
        ] as [String: Any]))
        let members: [CrewWeekMemberV3Row] = [("u-jiyeon", "지연", 18.6), ("u-junho", "준호", 16.2), ("u-minsu", "민수", 14.0), ("u-11", "현우", 12.0)]
            .map { CrewWeekMemberV3Row(userId: $0.0, name: $0.1, km: $0.2) }
        let crew = card(["name": "퇴근런", "area": "공덕", "level": 7, "image_bg": 1])
        shot("T07_크루홈", dark: false) {
            CrewHomeV3Content(card: crew, home: home, members: members, stale: false, actions: CrewHomeV3Actions())
        }
    }
}
