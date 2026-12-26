import Foundation

/// 앱 첫 화면 갈래 — 안드로이드 `StepUpRoot` 의 stage 와 같은 차례(스토어 판이라 라이트 셸 · 첫 설정 안내는 아직 없다).
enum RootStage: Equatable {
    /// 저장된 로그인을 아직 확인하지 않음(안드로이드 0 — 시작 화면)
    case launching
    /// 서버가 이 판을 더는 받지 않음(6) — 달리는 중에는 러닝을 가리지 않는다
    case updateRequired
    /// 로그인 전(1)
    case login
    /// 로그인 직후 이 계정의 첫 접속 답을 기다림(5) — 코드 창이 번쩍 떴다 사라지지 않게
    case accessWaiting
    /// 접속 코드가 필요함(4)
    case accessCode
    /// 아래 탭 다섯(2)
    case main

    struct Inputs: Equatable {
        var sessionChecked = false
        var updateRequired = false
        var runBusy = false
        var signedIn = false
        var access: AccessStatus?
        var accessChecked = false
        var accessFailed = false
        /// 첫 답을 8초 넘게 못 받음 — 더 기다리지 않는다
        var accessWaitOver = false
    }

    static func resolve(_ s: Inputs) -> RootStage {
        if !s.sessionChecked { return .launching }
        if s.updateRequired && !s.runBusy { return .updateRequired }
        if !s.signedIn { return .login }
        let waiting = !s.accessChecked && !s.accessFailed && !s.accessWaitOver && s.access?.mode != "OPEN"
        if waiting { return .accessWaiting }
        if s.access?.blocked == true { return .accessCode }
        return .main
    }
}
