import Foundation
import UIKit

/// 이 폰에 두는 계정 · 설정 값(안드로이드 `UserPrefs` 의 같은 이름 키). 서버 값은 여기 두지 않는다 — 이름 사본 · 고른 설정 · 리뷰 날짜뿐
enum AccountPrefs {
    private static var defaults: UserDefaults { .standard }

    enum Key {
        static let nickname = "nickname"
        /// 고른 기본 이미지 번호(AvatarEmojis) · 내 사진(avatarCustom) — 없으면 신은 신발
        static let avatarId = "avatar_id"
        /// "계정:이름" — 이 이름을 그 계정의 서버에 보냈는가
        static let nicknameSynced = "nickname_synced"
        static let themeMode = "theme_mode"
        static let sounds = "experience_sounds"
        static let tapSounds = "experience_tap_sounds"
        static let ambience = "experience_ambience"
        static let haptics = "experience_haptics"
        static let reducedMotion = "experience_reduced_motion"
        /// 날씨에 맞춰 풍경 바꾸기(안드로이드 `weather_background`, 기본 끔) — 켠 사람만 대략적인 위치를 Open-Meteo 에 보낸다
        static let weatherBackground = "weather_background"
        static let notifyPush = "notify_push"
        static let notifyGoal = "notify_goal_reminder"
        static let notifyInvite = "notify_party_invite"
        static let notifyEvent = "notify_event_news"
        /// 서버에 아직 못 보낸 알림 설정이 있다
        static let notifyUnsent = "notify_unsent"
        static let reviewShownDay = "review_shown_day"
        static let reviewFirstDay = "review_first_day"
        static let reviewOpenDays = "review_open_days"
        static let reviewLastOpenDay = "review_last_open_day"
        static let pushToken = "push_token"
        /// 이 토큰을 어느 계정에 올렸나("계정:토큰")
        static let pushRegistered = "push_registered"
    }

    static func bool(_ key: String, default value: Bool) -> Bool {
        defaults.object(forKey: key) == nil ? value : defaults.bool(forKey: key)
    }

    static func set(_ value: Bool, _ key: String) { defaults.set(value, forKey: key) }

    static func string(_ key: String) -> String? { defaults.string(forKey: key) }

    static func set(_ value: String?, _ key: String) {
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
    }

    static func int64(_ key: String) -> Int64? {
        defaults.object(forKey: key) == nil ? nil : Int64(defaults.integer(forKey: key))
    }

    static func set(_ value: Int64, _ key: String) { defaults.set(Int(value), forKey: key) }

    // MARK: - 이름

    static var nickname: String {
        get { string(Key.nickname) ?? "" }
        set { set(newValue, Key.nickname) }
    }

    static func nicknameSynced(owner: String, name: String) -> Bool {
        string(Key.nicknameSynced) == "\(owner):\(name)"
    }

    static func markNicknameSynced(owner: String?, name: String?) {
        guard let owner, let name else { return set(nil as String?, Key.nicknameSynced) }
        set("\(owner):\(name)", Key.nicknameSynced)
    }

    // MARK: - 설정(소리 · 진동 — 기본은 안드로이드와 같다: 효과음 켬 · 버튼 누름 소리 끔 · 진동 켬 · 동작 줄이기 끔)

    static var themeMode: ThemeMode {
        get { ThemeMode.of(string(Key.themeMode)) }
        set { set(newValue.rawValue, Key.themeMode) }
    }

    static var sounds: Bool { bool(Key.sounds, default: true) }
    static var tapSounds: Bool { bool(Key.tapSounds, default: false) }
    static var haptics: Bool { bool(Key.haptics, default: true) }
    static var reducedMotion: Bool { bool(Key.reducedMotion, default: false) }

    // MARK: - 리뷰 요청 날(기기의 날)

    static func epochDay(_ date: Date = Date(), calendar: Calendar = .current) -> Int64 {
        let start = calendar.startOfDay(for: date)
        let comps = calendar.dateComponents([.year, .month, .day], from: start)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        let day = utc.date(from: comps) ?? start
        return Int64((day.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    /// 앱을 연 날을 센다(홈 리뷰 규칙 — 처음 연 날 · 서로 다른 날 수)
    static func noteAppOpen(today: Int64 = epochDay()) {
        if int64(Key.reviewFirstDay) == nil { set(today, Key.reviewFirstDay) }
        if int64(Key.reviewLastOpenDay) != today {
            set(today, Key.reviewLastOpenDay)
            set((int64(Key.reviewOpenDays) ?? 0) + 1, Key.reviewOpenDays)
        }
    }

    // MARK: - 프로필 사진(이 폰에만)

    /// 내 사진을 골랐다(안드로이드 `UserPrefs.AVATAR_CUSTOM`)
    static let avatarCustom = 100

    static var avatarId: Int? {
        get { UserDefaults.standard.object(forKey: Key.avatarId) as? Int }
        set {
            if let newValue { UserDefaults.standard.set(newValue, forKey: Key.avatarId) } else { UserDefaults.standard.removeObject(forKey: Key.avatarId) }
        }
    }

    static var avatarURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("profile", isDirectory: true)
            .appendingPathComponent("avatar.jpg")
    }

    static func loadAvatar() -> UIImage? {
        guard let url = avatarURL, let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    /// 긴 변 512 로 줄여 JPEG 로 — 실패하면 false(예전 사진은 그대로)
    @discardableResult
    static func saveAvatar(_ image: UIImage) -> Bool {
        guard let url = avatarURL else { return false }
        let side: CGFloat = 512
        let scale = min(1, side / max(image.size.width, image.size.height, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let data = resized.jpegData(compressionQuality: 0.85) else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            return true
        } catch {
            return false
        }
    }

    static func deleteAvatar() {
        if let url = avatarURL { try? FileManager.default.removeItem(at: url) }
    }

    /// 로그아웃 · 계정 삭제 — 앞 계정의 이름 · 사진이 다음 계정에 남지 않게(서버 기록 · 고른 설정은 그대로)
    static func forgetAccount() {
        nickname = ""
        markNicknameSynced(owner: nil, name: nil)
        deleteAvatar()
        avatarId = nil
        set(nil as String?, Key.pushRegistered)
    }
}
