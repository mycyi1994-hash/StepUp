import ActivityKit
import AppIntents
import Foundation

/// 잠금화면 · 다이내믹 아일랜드의 러닝 현황(안드로이드 `RunNotification` 의 실시간 알림 · `LockRunPanel` 몫).
/// 앱과 위젯 확장이 함께 쓴다 — 확장에는 문자열 파일이 없어 글은 앱이 안드로이드 문자열로 채워 넘긴다.
struct RunActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// 일시정지를 뺀 달린 초
        var elapsedSec: Int
        /// 달리는 중이면 "지금 − 달린 시간" — 시계가 스스로 흐른다. 멈춘 동안은 nil
        var runningSince: Date?
        var distanceText: String
        var paceText: String
        var paused: Bool
    }

    var title: String
    var timeLabel: String
    var distanceLabel: String
    var paceLabel: String
    var pausedLabel: String
    var pauseLabel: String
    var resumeLabel: String
}

/// 잠금화면 현황의 일시정지 · 다시 달리기 — 버튼은 확장이 그리고, 누르면 앱 안에서 돈다(LiveActivityIntent).
/// 앱이 [RunActivityActions.handle] 를 붙인다(확장에서는 비어 있다).
@MainActor
enum RunActivityActions {
    static var handle: ((Bool) -> Void)?
}

struct RunPauseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause run"
    static let isDiscoverable = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        RunActivityActions.handle?(true)
        return .result()
    }
}

struct RunResumeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Resume run"
    static let isDiscoverable = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        RunActivityActions.handle?(false)
        return .result()
    }
}

enum RunActivityClock {
    /// 1:02:03 · 12:34
    static func text(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600
        let m = (s % 3600) / 60
        let sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }
}
