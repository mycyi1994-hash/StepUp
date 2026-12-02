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
}
