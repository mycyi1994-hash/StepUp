import AudioToolbox
import AVFoundation
import UIKit

/// 효과음 · 배경음(안드로이드 `ExperienceFeedback` · `RunSounds` 의 iOS 판).
///
/// 규칙(배치표 2026-11-26): 효과음 기본 켬 · 버튼 누름 소리(Tap · Back · PupTap) 기본 끔(설정 › 소리와 진동 — `AccountPrefs.Key.sounds` · `tapSounds`) ·
/// 무음 스위치를 따른다(오디오 세션 `.ambient`) · 다른 앱 음악은 끄지 않고 잠깐 줄인다(`.duckOthers` — 소리가 끝나면 돌려준다) · 동시에 4개 · 음량은 그대로.
/// 화면 소리는 앱이 앞에 있을 때만. 러닝 소리(1km · 경고)는 [run] — 화면이 꺼져 있으면 시스템 소리로 같은 파일을 낸다.
@MainActor
final class SoundPlayer {
    static let shared = SoundPlayer()

    private var data: [String: Data] = [:]
    private var playing: [(cue: FeedbackCue, player: AVAudioPlayer)] = []
    private var gate = SoundGate()
    private var sessionReady = false
    private var sessionActive = false
    private var releaseTask: Task<Void, Never>?
    private var systemSounds: [String: SystemSoundID] = [:]
    private var ambient: AVAudioPlayer?
    private var ambientScene: AmbientScene?

    var soundsEnabled: Bool { AccountPrefs.bool(AccountPrefs.Key.sounds, default: true) }
    var tapSoundsEnabled: Bool { AccountPrefs.bool(AccountPrefs.Key.tapSounds, default: false) }
    var hapticsEnabled: Bool { AccountPrefs.bool(AccountPrefs.Key.haptics, default: true) }

    /// 단위 검사 · 미리보기에서는 소리를 내지 않는다
    private let silent = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    private var foreground: Bool { UIApplication.shared.applicationState == .active }

    // MARK: - 화면 소리

    /// 소리 하나 — 진동은 설정 "진동"이 켜져 있으면 함께(안드로이드와 같은 갈래)
    func play(_ cue: FeedbackCue) {
        guard foreground, gate.admit(cue, nowMs: EconomyTime.nowMillis()) else { return }
        if hapticsEnabled { haptic(cue) }
        guard !silent, SoundGate.audible(cue, sounds: soundsEnabled, tapSounds: tapSoundsEnabled) else { return }
        start(cue)
    }

    /// 반복 소리 · 길게 누름 소리를 멈춘다
    func stop(_ cue: FeedbackCue) {
        playing.removeAll { entry in
            guard entry.cue == cue else { return false }
            entry.player.stop()
            return true
        }
        scheduleRelease()
    }

    func stopAll() {
        playing.forEach { $0.player.stop() }
        playing.removeAll()
        setAmbient(nil)
        scheduleRelease()
    }

    // MARK: - 러닝 소리

    /// 러닝 소리(1km · 경고) — 설정 "효과음"을 따른다. 앱이 앞이면 효과음 갈래(다른 음악 줄임), 뒤 · 화면 꺼짐이면 시스템 소리(무음 스위치를 따른다)
    func run(_ cue: FeedbackCue) {
        guard !silent, soundsEnabled else { return }
        if foreground {
            start(cue)
        } else if let id = systemSound(cue.file) {
            AudioServicesPlaySystemSound(id)
        }
    }

    // MARK: - 배경음

    /// 스댕이 방 배경음 — nil 이면 0.5초 동안 줄이며 멈춘다
    func setAmbient(_ scene: AmbientScene?) {
        let wanted = soundsEnabled && !silent ? scene : nil
        guard wanted != ambientScene else { return }
        if let old = ambient {
            old.setVolume(0, fadeDuration: 0.5)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(550))
                old.stop()
                self.scheduleRelease()
            }
        }
        ambient = nil
        ambientScene = wanted
        guard let wanted, !AVAudioSession.sharedInstance().isOtherAudioPlaying,
              let url = Bundle.main.url(forResource: wanted.rawValue, withExtension: "m4a"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return }
        activate()
        player.numberOfLoops = -1
        player.play()
        ambient = player
    }

    // MARK: - 안

    private func start(_ cue: FeedbackCue) {
        guard let player = makePlayer(cue.file) else { return }
        stop(cue)
        playing.removeAll { !$0.player.isPlaying }
        while playing.count >= SoundGate.maxStreams {
            playing.removeFirst().player.stop()
        }
        activate()
        player.volume = cue.gain
        player.numberOfLoops = cue.loops ? -1 : 0
        guard player.play() else { return }
        playing.append((cue, player))
        scheduleRelease(after: cue.loops ? nil : player.duration)
    }

    private func makePlayer(_ file: String) -> AVAudioPlayer? {
        if data[file] == nil, let url = Bundle.main.url(forResource: file, withExtension: "caf") {
            data[file] = try? Data(contentsOf: url)
        }
        guard let bytes = data[file], let player = try? AVAudioPlayer(data: bytes) else { return nil }
        player.prepareToPlay()
        return player
    }

    private func systemSound(_ file: String) -> SystemSoundID? {
        if let id = systemSounds[file] { return id }
        guard let url = Bundle.main.url(forResource: file, withExtension: "caf") else { return nil }
        var id: SystemSoundID = 0
        guard AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError else { return nil }
        systemSounds[file] = id
        return id
    }

    /// 무음 스위치를 따르는 갈래 + 다른 앱 음악 줄이기. 줄이기를 받지 않는 기기면 섞어서만
    private func activate() {
        let session = AVAudioSession.sharedInstance()
        if !sessionReady {
            do {
                try session.setCategory(.ambient, mode: .default, options: [.duckOthers])
            } catch {
                try? session.setCategory(.ambient)
            }
            sessionReady = true
        }
        releaseTask?.cancel()
        releaseTask = nil
        if !sessionActive {
            sessionActive = (try? session.setActive(true)) != nil
        }
    }

    /// 소리가 다 끝나면 세션을 내려 다른 앱 음악을 원래 크기로
    private func scheduleRelease(after seconds: TimeInterval? = 0) {
        guard let seconds else { return }
        releaseTask?.cancel()
        releaseTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(max(0.15, seconds + 0.15)))
            guard !Task.isCancelled else { return }
            self.playing.removeAll { !$0.player.isPlaying }
            guard self.playing.isEmpty, self.ambient == nil, self.sessionActive else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            self.sessionActive = false
        }
    }

    private func haptic(_ cue: FeedbackCue) {
        switch cue {
        case .tap, .back, .pupTap, .select, .toggle, .stepper, .shoeSwipe:
            UISelectionFeedbackGenerator().selectionChanged()
        case .error, .delete, .upgradeFail:
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .lap, .runWarning:
            break
        default:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}

extension FeedbackCue {
    /// 화면에서 소리 하나 — `FeedbackCue.drawFlip.play()`
    @MainActor func play() { SoundPlayer.shared.play(self) }
}
