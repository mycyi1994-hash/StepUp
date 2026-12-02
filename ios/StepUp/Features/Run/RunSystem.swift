import ActivityKit
import AudioToolbox
import BackgroundTasks
import Foundation
import UIKit
import UserNotifications

/// 러닝 중 소리 · 진동 — 안드로이드 `RunSounds`(1km · 과속 · 오래 멈춤 · 신발 다 씀)의 iOS 판.
/// 소리는 안드로이드와 같은 파일(`FeedbackCue.lap` = sfx_run_km · `.runWarning` = sfx_run_warning — Core/Sound). 설정 "효과음"을 따르고,
/// 무음 스위치를 켜면 소리는 나지 않고 진동만 남는다. 신발 20% · 10% 는 진동만(안드로이드는 알림 소리).
@MainActor
enum RunFeedback {
    enum Cue {
        case lap
        case warning
        case still
        case shoeLow
        case shoeWorn
    }

    /// 이 러닝 신호의 효과음(없으면 진동만)
    static func sound(_ cue: Cue) -> FeedbackCue? {
        switch cue {
        case .lap: return .lap
        case .warning, .still, .shoeWorn: return .runWarning
        case .shoeLow: return nil
        }
    }

    static func play(_ cue: Cue) {
        if let sound = sound(cue) { SoundPlayer.shared.run(sound) }
        guard SoundPlayer.shared.hapticsEnabled else { return }
        let active = UIApplication.shared.applicationState == .active
        switch cue {
        case .lap:
            if active { UINotificationFeedbackGenerator().notificationOccurred(.success) } else { vibrate() }
        case .warning, .shoeWorn:
            if active { UINotificationFeedbackGenerator().notificationOccurred(.warning) } else { vibrate() }
        case .still, .shoeLow:
            if active { UIImpactFeedbackGenerator(style: .medium).impactOccurred() } else { vibrate() }
        }
    }

    /// 화면이 꺼져 있으면 햅틱 엔진이 돌지 않는다 — 진동만
    private static func vibrate() {
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }
}

/// 잠금화면 현황(Live Activity) — 러닝을 시작하면 띄우고, 일시정지 · 다시 달리기 · 15초마다 고치고, 끝나면 내린다
@MainActor
final class RunLiveActivity {
    private var activity: Activity<RunActivityAttributes>?
    private var lastSent: RunActivityAttributes.ContentState?
    private var lastSentAt: Int64 = 0

    static let updateEveryMs: Int64 = 15_000

    func start(engine: RunEngine, now: Int64) {
        guard activity == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = RunActivityAttributes(
            title: L("hv3_solo"),
            timeLabel: L("lite_run_time"),
            distanceLabel: L("lite_run_km"),
            paceLabel: L("lite_run_pace"),
            pausedLabel: L("run_status_paused"),
            pauseLabel: L("run_notif_pause"),
            resumeLabel: L("run_notif_resume")
        )
        let state = Self.state(engine, now: now)
        do {
            activity = try Activity.request(attributes: attributes, content: ActivityContent(state: state, staleDate: nil), pushType: nil)
            lastSent = state
            lastSentAt = now
        } catch {
            // 사용자가 끈 경우 등 — 러닝은 그대로
            activity = nil
        }
    }

    /// [force] — 일시정지 · 다시 달리기처럼 바로 보여야 할 때
    func update(engine: RunEngine, now: Int64, force: Bool = false) {
        guard let activity else { return }
        let state = Self.state(engine, now: now)
        let changed = state.distanceText != lastSent?.distanceText || state.paused != lastSent?.paused
        guard force || (changed && now - lastSentAt >= Self.updateEveryMs) else { return }
        lastSent = state
        lastSentAt = now
        Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        lastSent = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    /// 앱이 죽어 남은 현황(되살리기 전) — 모두 내린다
    static func endStale() {
        for activity in Activity<RunActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    static func state(_ engine: RunEngine, now: Int64) -> RunActivityAttributes.ContentState {
        let elapsed = engine.elapsedSec(now: now)
        let since = engine.paused ? nil : Date(timeIntervalSince1970: TimeInterval(now - elapsed * 1000) / 1000)
        return RunActivityAttributes.ContentState(
            elapsedSec: Int(elapsed),
            runningSince: since,
            distanceText: String(format: "%.2f", engine.liveKm),
            paceText: RunPace.text(secPerKm: engine.paceSecPerKm(now: now)),
            paused: engine.paused
        )
    }
}

/// 업로드 보조 — 앱이 뒤에 있는 동안 쌓인 러닝 · 하루 걸음을 올린다(안드로이드 `SessionUploadWorker` · `DailyStepsWorker`).
/// 식별자는 Info.plist 의 BGTaskSchedulerPermittedIdentifiers 와 같아야 한다(번들 ID + ".upload").
@MainActor
enum RunBackgroundTasks {
    private static var registered = false
    private static weak var controller: RunController?

    static var identifier: String { (Bundle.main.bundleIdentifier ?? "com.stepup.ios") + ".upload" }

    /// 앱이 뜰 때 한 번 — 단위 검사에서는 등록하지 않는다
    static func register(_ owner: RunController) {
        controller = owner
        guard !registered, ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        registered = true
        _ = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            Task { @MainActor in handle(task) }
        }
    }

    /// 앱이 뒤로 갈 때 — 인터넷이 될 때 한 번 깨워 달라고 한다(언제 깰지는 시스템이 정한다)
    static func schedule() {
        guard registered else { return }
        let request = BGProcessingTaskRequest(identifier: identifier)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGTask) {
        guard let controller else {
            task.setTaskCompleted(success: false)
            return
        }
        let work = Task { @MainActor in
            await controller.backgroundPass()
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = {
            work.cancel()
        }
    }
}

/// 이 폰 알림(로컬) — 걸음 상자 도착(안드로이드 `StepBoxNotifier`). 알림을 허용한 사람에게만(권한은 푸시 묶음이 묻는다)
@MainActor
enum RunLocalNotice {
    static func stepBox(need: Int) {
        Task {
            let center = UNUserNotificationCenter.current()
            let status = await center.notificationSettings().authorizationStatus
            guard status == .authorized || status == .provisional || status == .ephemeral else { return }
            let content = UNMutableNotificationContent()
            content.title = L("step_box_notice_title")
            content.body = L("step_box_notice_body", need)
            content.sound = .default
            // 하루 하나 — 같은 날 다시 와도 하나로
            let id = "step_box_" + RunGameDay.of(RunController.nowMs())
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        }
    }
}
