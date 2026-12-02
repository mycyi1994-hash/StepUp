import SwiftUI
import XCTest
@testable import StepUp

/// 함께 뛰기 — 안드로이드 `TogetherV3ShotsTest` 와 같은 장면 이름 · 같은 견본 값(서버 없이 그림만)
final class TogetherShotsTests: ShotTestCase {
    /// 내일 hh:mm(한국 시간 — ShotKit 이 캡처의 시간대를 Asia/Seoul 로 둔다)
    private func tomorrow(_ hour: Int, _ minute: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let day = calendar.date(byAdding: .day, value: 1, to: Date())!
        let at = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
        return ISO8601DateFormatter().string(from: at)
    }

    private func post(_ id: Int64, _ title: String, _ author: String, meetAt: String, joined: Int, capacity: Int) -> PostRow {
        let object: [String: Any] = [
            "id": id, "category": "FLASH", "title": title, "author": author, "created_at": "2026-12-02T00:00:00Z",
            "meet_at": meetAt, "joined_count": joined, "capacity": capacity, "run_mode": "REMOTE",
        ]
        return try! JSONDecoder().decode(PostRow.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @MainActor func testFlashTab() {
        let flashes = [
            post(502, "내일 아침 각자 동네에서 3km", "현수", meetAt: tomorrow(6, 30), joined: 6, capacity: 10),
            post(503, "망원 한강공원 7km 천천히", "예린", meetAt: tomorrow(19, 0), joined: 2, capacity: 6),
        ]
        shotBoth("T01_모집중") {
            VStack(spacing: 0) {
                TogetherHeaderV3(searching: false, query: .constant(""), onSearch: {}, onCloseSearch: {})
                TogetherTabsV3(selected: TogetherTabsV3.flash, onSelect: { _ in }, chatUnread: 3).padding(.top, 6)
                FlashRunsBody(flashes: flashes, now: RunController.nowMs(), failed: false, loaded: true, onRetry: {},
                              onEnter: { _ in }, entering: nil, onAllFlashes: {}, opening: false, onOpen: {},
                              fullOf: .constant(nil))
            }
            .background(StepUpColors.background)
        }
    }
}
