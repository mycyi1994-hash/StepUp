import Foundation
import Observation

/// 링크 · 푸시로 들어온 자리를 앱 화면에 넘긴다(안드로이드 `InviteLinks.pendingPush` · `pendingCrew` · `pendingChat`).
///
/// - 아래 탭은 [requestedTab] 으로 바로 고른다(`MainTabView` 가 본다).
/// - 그 탭 안의 화면(글 · 번개 · 대기실 · 크루 …)은 [pending] 으로 들고 있다가, 그 화면을 만든 탭이 열고 나서 [consume] 한다.
///   아직 그 화면이 없는 탭이면 탭만 고른 채로 남는다.
/// - 로그인 전에 들어왔으면 그대로 들고 있다가 아래 탭이 처음 뜰 때 연다(아래 탭은 로그인 · 접속 코드 뒤에만 보인다).
@MainActor
@Observable
final class LinkRouter {
    static let shared = LinkRouter()

    /// 열어야 할 자리 — 그 자리를 그리는 화면이 열고 나서 [consume]
    private(set) var pending: AppLink?
    /// 고를 아래 탭 — 바뀔 때마다 새 값(같은 탭을 두 번 골라도 알 수 있게 번호를 붙인다)
    private(set) var requestedTab: TabRequest?

    struct TabRequest: Equatable {
        let tab: MainTabView.Tab
        let serial: Int
    }

    @ObservationIgnored private var serial = 0

    /// 푸시 알림의 link 칸
    func openPush(_ link: String?) {
        guard let target = AppLink.ofPush(link) else { return }
        open(target)
    }

    /// 앱을 연 주소(Universal Links) — 우리 주소가 아니면 false
    @discardableResult
    func open(url: URL) -> Bool {
        guard let target = AppLink.ofURL(url) else { return false }
        open(target)
        return true
    }

    func open(_ target: AppLink) {
        pending = target
        serial += 1
        requestedTab = TabRequest(tab: target.tab, serial: serial)
    }

    /// 화면이 자리를 연 뒤
    func consume() {
        pending = nil
    }

    /// 로그아웃 — 앞 계정이 눌러 둔 자리를 다음 계정이 열지 않게
    func forget() {
        pending = nil
        requestedTab = nil
    }
}
