import SwiftUI
import XCTest
@testable import StepUp

/// 러닝 코스 · 걸음 통계 — 안드로이드 캡처가 없는 화면이라 이름은 iOS 가 정한다(시안 번호 K09 · K10 · K11 · 통계).
/// 숫자는 화면 확인용 견본이다(앱은 이 폰 · 서버 값만 쓴다).
final class RunCourseShotsTests: ShotTestCase {
    @MainActor private var demo: [RunCourse] {
        DemoCourses.parks.enumerated().map { pair in
            let points = pair.element.track()
            return RunCourse(id: Int64(pair.offset + 1), name: pair.element.name, area: pair.element.area,
                             distanceKm: RunCourseGeo.trackDistanceKm(points), elevationM: 0, points: points, author: DemoCourses.author,
                             mine: false, shared: true, likes: 0, liked: false, runCount: 0, createdAt: 0)
        }
    }

    @MainActor private func hub(tab: Int, selected: Int64 = 1, board: [RunCourse]? = nil, sync: CourseBoardSync = .ready) -> some View {
        let courses = demo
        return RunCourseHubContent(
            tab: .constant(tab), query: .constant(""), sort: .constant(0),
            courses: courses, board: board ?? courses, boardSync: sync, selectedId: selected, recording: false,
            lastTrack: [], isSelected: { $0.id == selected }, canRun: true, actions: RunCourseHubActions()
        )
    }

    @MainActor func testCourseHub() {
        shotBoth("K09_courses_select") { self.hub(tab: 0) }
        shotBoth("K10_courses_make") { self.hub(tab: 1) }
        shotBoth("K11_courses_board") { self.hub(tab: 2) }
        shotBoth("K17_courses_board_empty") { self.hub(tab: 2, board: []) }
        shotBoth("K18_courses_board_failed") { self.hub(tab: 2, board: [], sync: .failed("x")) }
    }

    @MainActor func testCourseSheets() {
        let course = demo[0]
        shotBoth("K13_course_apply") {
            CourseConfirmSheet(course: course, clearing: false, onConfirm: {}, onCancel: {}, onLike: {}, onRanking: {},
                               onShareToggle: nil, onDelete: nil)
        }
        shotBoth("K12_course_ranking") {
            CourseRankingSheet(state: .ready(course.name, [CourseRankRowDTO(rank: 1, displayName: "러너", durationSec: 1_085),
                                                           CourseRankRowDTO(rank: 2, displayName: "나", durationSec: 1_240, isMe: true)]),
                               course: course, onDismiss: {}, onRun: {})
        }
    }

    @MainActor func testCourseLive() {
        let course = demo[0]
        let ui = RunClassicLiveUi.of(mode: .course(course), km: 1.24, seconds: 512, paused: false, gps: .connected, pace: "6'53\"")
        shotBoth("K04_course_running") {
            RunClassicLiveContent(ui: ui, onBack: {}, onDetails: {}, onPrimary: {}, onFinish: {}, onExpandMap: {},
                                  notices: { EmptyView() }, map: { Color.gray.opacity(0.2) })
        }
    }

    @MainActor func testStepStats() {
        let today = RunDailyStepsPlan.epochDay(Date())
        let rows = (0..<60).map { back in
            DailyStepRow(epochDay: today - Int64(back), steps: [4_200, 7_800, 6_100, 0, 9_400, 5_300, 8_800][back % 7], goal: 6_000)
        }
        shotBoth("ANALYTICS_week") {
            RunAnalyticsContent(rows: rows, goal: 6_000, runs: [], today: today, onBack: {}, onOpenHistoryMap: {})
        }
        shotBoth("ANALYTICS_quarter") {
            RunAnalyticsContent(rows: rows, goal: 6_000, runs: [], today: today, onBack: {}, onOpenHistoryMap: {}, initialTab: 1)
        }
    }

    /// 개인 순위(리더보드) — 안드로이드 캡처가 없어 이름은 iOS 가 정한다
    @MainActor func testLeaderboard() {
        let json = #"{"week_start":"2026-11-30","week_end":"2026-12-06","total":128,"my_name":"나","my_km":12.4,"my_runs":3,"me":{"user_id":"me","name":"나","rank":14,"previous_rank":18,"meters":12400,"is_me":true},"ahead":{"user_id":"a","name":"바람","rank":13,"meters":13100},"nearby":[{"user_id":"a","name":"바람","rank":13,"meters":13100},{"user_id":"me","name":"나","rank":14,"meters":12400,"is_me":true},{"user_id":"b","name":"달리미","rank":15,"meters":11800}],"top":[{"user_id":"t1","name":"한강러너","rank":1,"meters":84200},{"user_id":"t2","name":"새벽런","rank":2,"meters":71000},{"user_id":"t3","name":"여의도","rank":3,"meters":66300}],"my_run_list":[]}"#
        let board = LbRunnerBoard.parse(Data(json.utf8))
        shotBoth("LB_personal-01") {
            LeaderboardContent(board: .personal, crew: .loading, runners: board.map { .ready($0) } ?? .unavailable)
        }
    }
}
