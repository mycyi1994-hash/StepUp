import Foundation
import Observation
import UIKit

/// 내 정보 첫 화면의 값 — 이름(이 폰 + 서버), 사진(이 폰에만), 잔고 · 러너 레벨(서버), 누적 · 최근 러닝(이 폰의 기록).
/// 읽는 중 · 못 읽음을 0 으로 보이지 않는다(안드로이드 `ProfileHome` 과 같다).
@MainActor
@Observable
final class ProfileModel {
    private(set) var nickname = AccountPrefs.nickname
    private(set) var avatar: UIImage? = AccountPrefs.loadAvatar()
    /// nil = 아직 못 읽음
    private(set) var balance: Double?
    private(set) var balanceFailed = false
    private(set) var runnerLevel: RunnerLevel?
    private(set) var totals: ProfileRunTotals?
    private(set) var recent: [SavedRun] = []

    @ObservationIgnored private let store = RunStore.standard()

    func reload(service: SupabaseService) async {
        let api = AccountAPI(service: service)
        loadLocal(owner: api.owner)
        async let balance = api.balance()
        async let level = api.runnerLevel()
        let (b, l) = await (balance, level)
        self.balance = b
        balanceFailed = b == nil
        runnerLevel = l
        await syncName(api: api)
    }

    /// 이 폰의 기록 · 사진 · 이름
    func loadLocal(owner: String?) {
        nickname = AccountPrefs.nickname
        avatar = AccountPrefs.loadAvatar()
        let runs = store.runs()
        totals = ProfileRunTotals.of(runs, owner: owner)
        recent = Array(runs.filter { $0.owner == (owner ?? "") }.sorted { $0.startedAt > $1.startedAt }.prefix(3))
    }

    /// 이름: 폰에 없으면 서버 이름을 받아 오고(안드로이드 `pullNickname`), 서버에 못 보낸 이름은 다시 보낸다(`pushNickname`)
    func syncName(api: AccountAPI) async {
        guard let owner = api.owner else { return }
        let local = AccountPrefs.nickname
        if local.isEmpty {
            if let server = await api.serverName(), !server.isEmpty {
                AccountPrefs.nickname = server
                AccountPrefs.markNicknameSynced(owner: owner, name: server)
                nickname = server
            }
        } else if !AccountPrefs.nicknameSynced(owner: owner, name: local), await api.setName(local) {
            AccountPrefs.markNicknameSynced(owner: owner, name: local)
        }
    }

    /// 프로필 수정에서 저장한 뒤
    func nameSaved(_ name: String) {
        nickname = name
    }

    func avatarChanged() {
        avatar = AccountPrefs.loadAvatar()
    }
}
