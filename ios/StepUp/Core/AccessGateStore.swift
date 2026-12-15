import Foundation
import Observation

/// 접속 코드 문(서버 0079) — 앱이 지금 막혀 있는가를 한곳에서 안다(안드로이드 `core/AccessGate.kt`).
///
/// 서버가 정본이다. 앱은 막힌 사람에게 코드 입력 화면을 보일 뿐이고, 권한 없는 요청은 서버가 403 으로 막는다.
/// 마지막으로 받은 상태를 폰에 적어 둔다 — 연결 없이 켜도 이미 들어온 사람을 다시 막지 않게.
/// 한 번도 받은 적이 없고 연결도 안 되면 막지 않는다(막혀 있어도 서버가 막는다).
@MainActor
@Observable
final class AccessGateStore {
    /// 마지막으로 안 상태 — nil 이면 아직 모른다
    private(set) var state: AccessStatus?
    /// 지금 계정의 상태를 서버에서 받았는가
    private(set) var checked = false
    /// 로그인한 채로 마지막에 물었을 때 답을 못 받았는가 — 코드 창의 "다시 확인"
    private(set) var failed = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastServerAsk: Date = .distantPast

    private enum Key {
        static let mode = "access.mode"
        static let granted = "access.granted"
        static let checked = "access.checked"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let mode = defaults.string(forKey: Key.mode) {
            state = AccessStatus(mode: mode, granted: defaults.object(forKey: Key.granted) as? Bool ?? true)
            checked = defaults.bool(forKey: Key.checked)
        }
    }

    /// 다시 묻는다 — 로그인했으면 내 상태, 아니면 문만. 못 받으면 아는 값을 그대로 둔다
    func refresh(service: SupabaseService, signedIn: Bool) async {
        guard service.client != nil else {
            // 서버 없는 빌드 — 기다릴 답이 없다
            checked = true
            return
        }
        let fresh: AccessStatus?
        if signedIn {
            fresh = try? await service.accessStatus()
        } else {
            fresh = (try? await service.accessMode()).map { AccessStatus(mode: $0, granted: $0 == "OPEN") }
        }
        if signedIn { failed = fresh == nil }
        guard let fresh else { return }
        state = fresh
        // 로그인 안 한 답(문만)은 계정의 답이 아니다 — 로그인하면 다시 기다린다
        checked = signedIn
        defaults.set(fresh.mode, forKey: Key.mode)
        defaults.set(fresh.granted, forKey: Key.granted)
        defaults.set(signedIn, forKey: Key.checked)
    }

    /// 서버가 요청을 403 access_required 로 막았다 — 30초에 한 번만 다시 묻는다
    func serverBlocked(service: SupabaseService, signedIn: Bool) {
        guard Date().timeIntervalSince(lastServerAsk) >= 30 else { return }
        lastServerAsk = Date()
        Task { await refresh(service: service, signedIn: signedIn) }
    }

    /// 로그아웃 · 다른 계정 — 앞 계정의 권한을 들고 있지 않게
    func forget() {
        state = state.map { AccessStatus(mode: $0.mode, granted: $0.mode == "OPEN") }
        checked = false
        failed = false
        defaults.removeObject(forKey: Key.granted)
        defaults.removeObject(forKey: Key.checked)
    }
}
