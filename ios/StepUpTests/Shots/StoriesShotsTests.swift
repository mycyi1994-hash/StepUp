import SwiftUI
import XCTest
@testable import StepUp

/// 동네 이야기 — 안드로이드 `TogetherShotsTest` · `TogetherMoreShotsTest` 의 T03 · T04 · T05 · T12 · U2_이야기_* 와 같은 장면 이름 · 같은 견본 값
final class StoriesShotsTests: ShotTestCase {
    private let region = StoryPlace(name: "여의도동", address: "서울특별시 영등포구", lat: 37.5267, lng: 126.9238)

    private func ago(_ minutes: Int) -> String {
        ISO8601DateFormatter().string(from: Date().addingTimeInterval(TimeInterval(-minutes * 60)))
    }

    private func story(_ id: Int64, _ author: String, _ title: String, _ body: String, _ place: String, _ address: String,
                       _ lat: Double, _ lng: Double, _ minutes: Int, _ likes: Int, _ comments: Int,
                       liked: Bool = false, mine: Bool = false) -> PostRow {
        let object: [String: Any] = [
            "id": id, "category": "FREE", "author_id": mine ? "u-doyun" : "u-\(id)", "author": author, "title": title, "body": body,
            "place": place, "place_address": address, "lat": lat, "lng": lng, "created_at": ago(minutes),
            "likes": likes, "comment_count": comments, "liked": liked, "mine": mine,
        ]
        return try! JSONDecoder().decode(PostRow.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private var posts: [PostRow] {
        [
            story(301, "민수", "여의도공원 한 바퀴, 오늘 바람이 좋아요", "\n걷다가 천천히 한 바퀴 달렸어요.",
                  "여의도공원", "서울특별시 영등포구 여의공원로", 37.5261, 126.9225, 12, 8, 1),
            story(302, "수진", "처음으로 5km 완주했어요!", "\n느리게 뛰어도 끝까지 가니까 좋네요.\n다음 주에는 6km 도전!",
                  "여의나루", "서울특별시 영등포구 여의동로", 37.5269, 126.9325, 25, 24, 3, liked: true),
            story(303, "하준", "여의도 한강공원에서 마포대교까지 왕복 코스 공유해요", "\n물 챙기세요. 편의점은 반환점 근처에 있어요.",
                  "여의도한강공원", "서울특별시 영등포구 여의동로", 37.5284, 126.9340, 60, 5, 0),
            story(304, "도윤", "비 오는 날 러닝화 추천해 주세요", "", "여의도공원", "서울특별시 영등포구 여의공원로",
                  37.5261, 126.9225, 120, 2, 0, mine: true),
            story(305, "지우", "IFC 앞 계단, 인터벌 하기 좋아요", "\n열 번 오르내리면 다리가 풀려요.",
                  "IFC몰", "서울특별시 영등포구 국제금융로", 37.5251, 126.9255, 200, 11, 0),
        ]
    }

    private var origin: StoryOrigin { StoryOrigin(point: region.point, label: region.name, manual: true) }

    private func list(_ rows: [PostRow]) -> some View {
        let state = StoryList.state(rows, hidden: [], from: region.point, range: .km1, filter: nil)
        return VStack(spacing: 0) {
            TogetherHeaderV3(searching: false, query: .constant(""), onSearch: {}, onCloseSearch: {})
            TogetherTabsV3(selected: TogetherTabsV3.community, onSelect: { _ in }, chatUnread: 3).padding(.top, 6)
            StoriesListContent(label: region.name, manual: true, range: .km1, filter: nil, nearby: state.nearby,
                               legacy: state.legacy, load: .loaded, notice: nil)
        }
        .background(StepUpColors.background)
    }

    @MainActor func testStoriesList() {
        shotBoth("T03_이야기") { self.list(self.posts) }
        shot("U2_이야기_빈상태", dark: false) { self.list([]) }
    }

    @MainActor func testStoryDetail() {
        let comments: [CommentRow] = [
            comment(4001, 0, "아라", "첫 완주 축하해요!", 20),
            comment(4002, 0, "보현", "저도 다음 주에 같이 뛰어요.", 15),
            comment(4004, 4001, "수진", "고마워요! 다음엔 같이 달려요.", 10),
        ]
        let post = posts[1]
        shotBoth("T04_이야기상세") {
            StoryDetailContent(post: post, comments: storyCommentThreads(comments), origin: self.origin, draft: .constant(""))
        }
    }

    private var runs: [StoryRun] {
        let route = StoryRunRules.decodeRoute("37.5261,126.9225;37.5270,126.9260;37.5284,126.9300;37.5269,126.9325")
        let today = StoryRunRules.today()
        func at(_ day: StoryDay, _ hour: Int, _ minute: Int) -> Int64 { day.startMillis + Int64((hour * 60 + minute) * 60_000) }
        let r1: StoryRun = makeRun(9001, today, at(today, 7, 32), 5230, 1840, route)
        let r2: StoryRun = makeRun(9002, today.plus(-1), at(today.plus(-1), 20, 10), 3120, 1190, route)
        let r3: StoryRun = makeRun(9003, today.plus(-3), at(today.plus(-3), 6, 50), 7040, 2610, route)
        return [r1, r2, r3]
    }

    private func makeRun(_ id: Int64, _ day: StoryDay, _ end: Int64, _ meters: Int, _ secs: Int, _ route: [GeoPoint]) -> StoryRun {
        StoryRun(id: id, startedAt: end - Int64(secs) * 1000, endedAt: end, distanceMeters: meters, durationSec: secs, day: day, route: route)
    }

    private func comment(_ id: Int64, _ parent: Int64, _ author: String, _ body: String, _ minutes: Int) -> CommentRow {
        let object: [String: Any] = ["id": id, "post_id": 302, "parent_id": parent, "author": author, "body": body, "created_at": ago(minutes)]
        return try! JSONDecoder().decode(CommentRow.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @MainActor func testStoryCompose() {
        let active = StoryComposeModel.preview(records: .ready(StoryRunOptions(today: StoryRunRules.today(), total: 0, voided: 0,
                                                                                lastEndedAt: nil, runs: []), .init()), activeRun: true)
        shotBoth("T05_이야기쓰기") {
            StoryComposeWriteContent(model: active, sources: [.nearby, .recent, .search], onBack: {}, onOpenPicker: {}, onSource: { _ in },
                                     actions: StoryRecordActions(), onDone: {})
        }
        let withRuns = StoryComposeModel.preview(records: .ready(StoryRunOptions(today: StoryRunRules.today(), total: 12, voided: 0,
                                                                                  lastEndedAt: runs[0].endedAt, runs: runs), .init()))
        withRuns.attach(runs[0])
        shot("U2_이야기_쓰기_기록있음", dark: false) {
            StoryComposeWriteContent(model: withRuns, sources: StoryComposeRules.placeSources(withRuns.card, hasRecent: false),
                                     onBack: {}, onOpenPicker: {}, onSource: { _ in }, actions: StoryRecordActions(), onDone: {})
        }
        shot("U2_이야기_기록첨부", dark: false) {
            ZStack(alignment: .bottom) {
                StepUpColors.sheetScrim
                StoryRunsSheet(records: withRuns.records, attachedId: 9001, onPick: { _ in }, onRetry: {}, onDismiss: {})
            }
        }
    }

    @MainActor func testPlacePicker() {
        shot("U2_이야기_장소고르기", dark: false) {
            StoryPlacePicker(origin: self.origin, posts: self.posts, mode: .standard, onBack: {}, onPick: { _ in }, onPickOnMap: {},
                             onQuick: { _ in })
        }
        shot("U2_이야기_범위시트", dark: false) {
            ZStack(alignment: .bottom) {
                StepUpColors.sheetScrim
                StoryRangeSheet(current: .km1, areaLabel: self.region.name) { _ in }
                    .background(StepUpColors.elevated)
            }
        }
    }

    @MainActor func testStoryMap() {
        let area = StoryList.state(posts, hidden: [], from: region.point, range: .km1, filter: nil)
        shotBoth("T12_이야기지도") {
            StoryMapContent(origin: self.origin, area: area, range: .km1, selected: nil, placeItems: [])
        }
    }
}

/// 크루 채팅 — 안드로이드 `TogetherShotsTest.t08_crewChat` 과 같은 장면 이름 · 같은 견본 값
final class ChatRoomShotsTests: ShotTestCase {
    private func at(_ hour: Int, _ minute: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: Date())!
        return ISO8601DateFormatter().string(from: date)
    }

    private func message(_ id: Int64, _ author: String, _ name: String, _ body: String, _ hour: Int, _ minute: Int) -> ChatMessageRow {
        let object: [String: Any] = ["id": id, "seq": id, "author_id": author, "author_name": name, "kind": "TEXT", "state": "VISIBLE",
                                     "body": body, "created_at": at(hour, minute)]
        return try! JSONDecoder().decode(ChatMessageRow.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @MainActor func testCrewChat() {
        let meta = try! JSONDecoder().decode(ChatMetaRow.self, from: JSONSerialization.data(withJSONObject: [
            "crew_id": "afterwork", "name": "퇴근런", "owner_id": "u-junho", "role": "MEMBER", "member_count": 25, "notify": true,
            "notice_count": 2, "pinned": ["id": 61, "title": "오늘도 천천히 3km 함께 달려요", "pinned": true],
        ] as [String: Any]))
        let messages = [
            message(1, "u-minsu", "민수", "오늘 7시 30분에 출발해요.", 18, 40),
            message(2, "u-jiyeon", "지연", "저도 오늘 함께할게요!", 18, 43),
            message(3, "u-minsu", "민수", "회사에서 조금 늦게 나와서 7시 35분쯤 도착할 것 같아요", 18, 46),
            message(4, "u-junho", "준호", "천천히 오세요. 출구 앞에서 몸 풀고 있을게요.", 18, 49),
            message(5, "u-doyun", "도윤", "저는 바로 앞이라 먼저 가 있을게요", 18, 52),
            message(6, "u-jiyeon", "지연", "오늘 바람 많이 분대요. 바람막이 챙기세요", 18, 55),
        ]
        shotBoth("T08_크루채팅") {
            CrewChatRoomContent(crewName: "퇴근런", crewBg: 1, memberCount: 25, meta: meta, messages: messages, me: "u-doyun",
                                loaded: true, failed: false, draft: .constant(""))
        }
    }
}
