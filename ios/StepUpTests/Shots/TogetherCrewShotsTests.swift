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

    /// 앱 지도와 같은 투영(`CrewMapProjection` — 가장자리 40pt 안에 맞춘 연속 배율)으로 그린 그림. 정수 줌 타일을 크게 받아 줄인다
    static func mapImage(focus: [GeoPoint], route: [GeoPoint], size: CGSize) -> UIImage? {
        guard !focus.isEmpty, size.width > 20, size.height > 20 else { return nil }
        let projection = CrewMapProjection(focus: focus, size: size)
        let zoom = max(3, min(18, Int(ceil(log2(projection.scale)))))
        let perPt = pow(2.0, Double(zoom)) / projection.scale
        let big = CGSize(width: size.width * perPt, height: size.height * perPt)
        let n = 256 * pow(2.0, Double(zoom))
        let lng = Double(projection.mid.x) / 256 * 360 - 180
        let lat = atan(sinh(.pi * (1 - 2 * Double(projection.mid.y) * pow(2.0, Double(zoom)) / n))) * 180 / .pi
        guard let image = ShotTiles.image(track: route, center: GeoPoint(lat: lat, lng: lng), zoom: zoom, size: big,
                                          route: UIColor(CrewV3.violet), pins: false) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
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

    // MARK: 번개 대기실(안드로이드 TogetherV3ShotsTest V3_02 · 02b · 03)

    func flashPeople(meReady: Bool = false) -> [FlashLobbyPersonV3] {
        [
            FlashLobbyPersonV3(id: "u-sora", name: "소라", ready: true, me: false, goalKm: 5, point: GeoPoint(lat: 37.55, lng: 126.90)),
            FlashLobbyPersonV3(id: "u-me", name: "도윤", ready: meReady, me: true, goalKm: 5, point: GeoPoint(lat: 37.95, lng: 127.05)),
            FlashLobbyPersonV3(id: "u-jy", name: "지연", ready: true, me: false, goalKm: 10, point: GeoPoint(lat: 36.35, lng: 127.35)),
            FlashLobbyPersonV3(id: "u-hw", name: "현우", ready: false, me: false, goalKm: 5, point: GeoPoint(lat: 35.85, lng: 128.65)),
            FlashLobbyPersonV3(id: "u-ms", name: "민수", ready: true, me: false, goalKm: 7, point: GeoPoint(lat: 35.15, lng: 129.10)),
            FlashLobbyPersonV3(id: "u-yj", name: "유진", ready: false, me: false, goalKm: nil, point: GeoPoint(lat: 35.10, lng: 126.88)),
        ]
    }

    @MainActor func flashLobby(meReady: Bool = false, kicked: Bool = false) -> some View {
        let left: Int64 = 7 * 60_000 + 42_000
        let people = kicked ? [] : flashPeople(meReady: meReady)
        return FlashLobbyV3Content(
            hostName: "소라", people: people, leftMs: kicked ? nil : left, planMs: now + left,
            fraction: Double(9 * 60_000) / Double(9 * 60_000 + left), readyCount: people.filter(\.ready).count, partySize: max(1, people.count),
            myGoal: kicked ? nil : 5, canAct: !kicked, earlySolo: nil, deadline: nil,
            button: kicked ? .none : (meReady ? .readyDone : .ready), problem: nil, kicked: kicked, onShare: {})
    }

    @MainActor func testFlashLobby() {
        useMap()
        shotBoth("V3_02_번개대기실") { self.flashLobby() }
        shot("V3_02b_번개대기실_준비함", dark: false) { self.flashLobby(meReady: true) }
        shot("V3_03_방에서나옴", dark: false) { self.flashLobby(kicked: true) }
    }

    // MARK: 크루 랜선 대기실(안드로이드 CrewV3ShotsTest C_crewopen-02)

    @MainActor func remoteLobby() -> some View {
        let people = [
            FlashLobbyPersonV3(id: "u-junho", name: "준호", ready: true, me: false, goalKm: 5, point: nil),
            FlashLobbyPersonV3(id: "u-me", name: "도윤", ready: false, me: true, goalKm: 5, point: nil),
            FlashLobbyPersonV3(id: "u-sora", name: "소라", ready: true, me: false, goalKm: 10, point: nil),
            FlashLobbyPersonV3(id: "u-hyun", name: "현우", ready: false, me: false, goalKm: 3, point: nil),
            FlashLobbyPersonV3(id: "u-ji", name: "지연", ready: true, me: false, goalKm: 7, point: nil),
        ]
        return CrewRemoteLobbyV3Content(
            crewName: "퇴근런 크루", roomName: "준호님의 크루 달리기", people: people, here: nil, leftMs: 134_000,
            fraction: Double(466_000) / Double(466_000 + 134_000), myGoal: 5, readyState: 0, deadline: nil, notice: nil)
    }

    @MainActor func testRemoteLobby() {
        useMap()
        shotBoth("C_crewopen-02_remote") { self.remoteLobby() }
    }

    // MARK: 크루 · 번개 결과(안드로이드 AfterRunShotsTest 07 · 07b · 13)

    @MainActor func crewResult(settle: RunV3Reward.Settle) -> some View {
        let done = settle == .done
        let rows: [CrewRewardLineV3] = [
            CrewRewardLineV3(label: L("crew_reward_row_shoe"), value: "38.40"),
            CrewRewardLineV3(label: L("crew_reward_row_together", 4), value: "+11.52"),
            CrewRewardLineV3(label: L("crew_reward_row_level", 3), value: "+4.61"),
        ]
        return TogetherResultV3Content(
            ui: TogetherResultUiV3(kind: .crew, title: L("rv3_result_crew"), crewLine: L("run_crew_started_room_n", "퇴근런 크루", 4),
                                   pill: L("rv3_meet"), distance: "3.20", time: "21:05", pace: RunV3ResultUi.pacePrime(395), steps: "3,488",
                                   notes: [L("crew_result_level_up", 4)]),
            reward: RunV3Reward(label: L(done ? "result_reward" : "result_estimated_reward"), amount: done ? "+54.53" : "+40.20", settle: settle),
            rows: rows, sentence: done ? L("crew_reward_more_coming") : nil, shareLabel: L("run_crew_share"), sharePrimary: true,
            map: { AnyView(ShotTileMapView(track: RunShotsTests.resultTrack)) })
    }

    @MainActor func testCrewResult() {
        shotBoth("07_크루러닝결과") { self.crewResult(settle: .done) }
        shot("07b_크루러닝결과_정산전", dark: false) { self.crewResult(settle: .pending) }
        shotBoth("13_번개러닝결과") {
            TogetherResultV3Content(
                ui: TogetherResultUiV3(kind: .flash, title: L("rv3_result_flash"), crewLine: nil, pill: L("post_cat_flash"), distance: "5.00",
                                       time: "31:40", pace: RunV3ResultUi.pacePrime(380), steps: "5,412", together: [
                                           TogetherRanV3(id: "me", name: "도윤", me: true, km: 5.0, goalKm: 5.0, live: false),
                                           TogetherRanV3(id: "u-junho", name: "준호", me: false, km: 3.0, goalKm: 3.0, live: true),
                                           TogetherRanV3(id: "u-sora", name: "소라", me: false, km: 4.8, goalKm: 7.0, live: true),
                                           TogetherRanV3(id: "u-jiyeon", name: "지연", me: false, km: 8.4, goalKm: 10.0, live: true),
                                       ]),
                reward: RunV3Reward(label: L("result_reward"), amount: "+54.53", settle: .done),
                rows: [], sentence: nil, shareLabel: L("run_share_record"), sharePrimary: false,
                map: { AnyView(ShotTileMapView(track: RunShotsTests.resultTrack)) })
        }
    }

    // MARK: 크루 달리기 열기(안드로이드 CrewV3ShotsTest C_crewopen-01)

    @MainActor func testCrewOpenPick() {
        useMap()
        shotBoth("C_crewopen-01_pick") {
            CrewOpenPickV3Content(crewName: "퇴근런 크루", crewBg: 0, members: 25, busy: false, problem: nil, meetCenter: self.gongdeok)
        }
    }

    // MARK: 만나서(안드로이드 CrewV3ShotsTest crewopen-03 · meet-07 ~ 18)

    func meetPeople(host: Bool = false, readyAll: Bool = false, ready: Bool = true) -> [MeetPersonV3] {
        [
            MeetPersonV3(id: "u-junho", name: "준호", ready: ready, me: false, host: !host),
            MeetPersonV3(id: "u-sora", name: "소라", ready: ready, me: false, host: false),
            MeetPersonV3(id: "u-hyun", name: "현우", ready: ready, me: false, host: false),
            MeetPersonV3(id: "u-ji", name: "지연", ready: ready, me: false, host: false),
            MeetPersonV3(id: "u-minsu", name: "민수", ready: readyAll, me: false, host: false),
            MeetPersonV3(id: "u-me", name: "도윤", ready: host, me: true, host: host),
        ]
    }

    @MainActor func meetRoom(host: Bool) -> some View {
        let people = meetPeople(host: host, ready: false)
        let others = people.filter { !$0.me }
        return CrewMeetRoomFrameV3(
            title: "퇴근런 크루", capacity: 10, memberKeys: others.map(\.id) + ["u-me"], memberNames: others.sorted { $0.host && !$1.host }.map(\.name),
            memberCount: people.count, hostName: host ? "도윤" : "준호", hostIsMe: host, meIn: true, center: gongdeok, meetPlace: "공덕역 2번 출구",
            courseLine: L("crew3_course_value", "공덕 한 바퀴", "3.2"), planAt: now + 100 * 60_000, now: now,
            action: { CrewV3IconButtonV3(systemImage: host ? "ellipsis" : "square.and.arrow.up", label: "", filled: false) {} },
            primary: {
                PrimaryButton(title: L("crew3_directions")) {}
                CrewV3TextButtonV3(text: L("crew3_leave"), muted: true) {}
            })
    }

    @MainActor func site(host: Bool) -> some View {
        CrewSiteLobbyV3Content(title: "퇴근런 크루", people: meetPeople(host: host), center: gongdeok, meetPlace: "공덕역 2번 출구", leftMs: 462_000,
                               isHost: host, myReady: host, canAct: true)
    }

    @MainActor func testMeet() {
        useMap()
        let today = Calendar.current.startOfDay(for: Date())
        shotBoth("C_crewopen-03_meet") {
            CrewMeetSetupV3Content(placeName: "공덕역 2번 출구", courseLine: L("crew3_course_value", "공덕 한 바퀴", "3.2"), day: today,
                                   minuteOfDay: 20 * 60 + 30, capacity: 10, center: self.gongdeok, busy: false, problem: nil, today: today)
        }
        shot("C_meet-07_opened", dark: false) {
            CrewOpenedV3Content(crewName: "퇴근런 크루", placeName: "공덕역 2번 출구", courseLine: L("crew3_course_value", "공덕 한 바퀴", "3.2"),
                                planAt: self.now + 3_600_000, capacity: 10, shareText: "")
        }
        let room = rooms[0]
        shotBoth("C_meet-08_room_before_join") {
            CrewRoomPreviewV3Content(room: room, crewName: "퇴근런 크루", crewPoint: self.gongdeok, now: self.now, doneToday: false)
        }
        shot("C_meet-09_room_joined", dark: false) { self.meetRoom(host: false) }
        let full = CrewRoomCardV3(id: room.id, name: room.name, status: "LOBBY", members: 10, capacity: 10, mine: false, kicked: false, remote: false,
                                  meetPlace: room.meetPlace, meetPoint: room.meetPoint, course: room.course, planAtMs: room.planAtMs,
                                  memberNames: room.memberNames)
        shot("C_meet-10_room_full", dark: false) {
            CrewRoomPreviewV3Content(room: full, crewName: "퇴근런 크루", crewPoint: self.gongdeok, now: self.now, doneToday: false)
        }
        shot("C_meet-11_host_menu", dark: false) {
            ZStack(alignment: .bottom) {
                self.meetRoom(host: true)
                Color.black.opacity(0.32)
                CrewRoomMenuSheetV3(host: true, hasCourse: true, canNotify: true, canShoe: true) { _ in }
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: RunTone.sheetRadius, topTrailingRadius: RunTone.sheetRadius))
            }
        }
        shotBoth("C_meet-13_site_lobby") { self.site(host: false) }
        shot("C_meet-14_site_lobby_host", dark: false) { self.site(host: true) }
        shot("C_meet-16_missed", dark: false) {
            CrewMissedV3Content(title: "퇴근런 크루", center: self.gongdeok, minutesAgo: 7, hostName: "준호",
                                others: self.meetPeople().filter { !$0.me }, onSolo: {})
        }
        shot("C_meet-17_cancelled", dark: false) {
            ZStack {
                self.meetRoom(host: false)
                CrewCancelledDialogV3(hostName: "준호", detail: joinShownV3([crewMeetWhenText(self.now + 100 * 60_000), "공덕역 2번 출구"])) {}
            }
        }
        shot("C_meet-18_host_left", dark: false) {
            ZStack(alignment: .top) {
                self.meetRoom(host: false)
                HostHandoverBannerV3(oldName: "준호", newName: "지연")
            }
        }
    }

    @MainActor func testManage() {
        let crew = card(["name": "퇴근런", "area": "공덕", "leader_name": "도윤", "image_bg": 1, "owned": true])
        shot("U3_크루_관리", dark: false) { CrewManageV3Content(card: crew, requests: 2) }
    }

    @MainActor func testFlashDetail() {
        let meet = ISO8601DateFormatter().string(from: Date().addingTimeInterval(7 * 60 + 42))
        let object: [String: Any] = [
            "id": 1, "category": "FLASH", "title": "망원 한강공원 7km 천천히", "author": "소라", "created_at": "2026-12-02T00:00:00Z",
            "meet_at": meet, "joined_count": 4, "capacity": 10, "place": "망원한강공원", "lat": 37.5550, "lng": 126.8960, "distance_km": 7.0,
            "body": "천천히 같이 달려요.", "comment_count": 3,
        ]
        let post = try! JSONDecoder().decode(PostRow.self, from: JSONSerialization.data(withJSONObject: object))
        shot("T09_번개러닝상세", dark: false) { FlashDetailV3Content(post: post, now: self.now, here: nil) }
    }
}
