import Foundation
import Observation
import UIKit

/// 내 정보 첫 화면의 값 — 안드로이드 `ProfileViewModel.UiState` · `RunRecordState` · 최근 러닝 셋의 iOS 판.
/// 이름 · 사진 · 기본 이미지(이 폰), 잔고 · 러너 레벨(서버), 누적 · 이번 주 · 최근 러닝(이 폰의 이 계정 러닝).
/// 읽는 중 · 못 읽음을 0 으로 보이지 않는다.
@MainActor
@Observable
final class ProfileModel {
    /// 누적 러닝 — 불러오는 중 · 값 · 실패(안드로이드 `RunRecordState`)
    enum Records: Equatable {
        case loading
        case ready(meters: Double, runs: Int)
        case failed
    }

    /// 최근 러닝 한 줄(안드로이드 `RunRecordRow` 의 보이는 칸)
    struct RecentRun: Identifiable, Equatable {
        enum Kind: Equatable { case solo, crew, flash }
        let id: Int64
        let kind: Kind
        /// 크루 러닝이면 크루 이름(모르면 nil — "크루 러닝")
        let crewName: String?
        let startedAt: Int64
        let distanceMeters: Double
        let durationSec: Int64
    }

    var nickname = AccountPrefs.nickname
    var avatar: UIImage? = AccountPrefs.loadAvatar()
    var avatarId: Int? = AccountPrefs.avatarId
    /// 고르지 않았을 때 머리에 그릴 신은 신발(서버 값)
    var equipped: ServerSneaker?
    /// nil = 아직 못 읽음
    var balance: Double?
    var loaded = false
    var runnerLevel: RunnerLevel?
    var records: Records = .loading
    var weekMeters: Double?
    /// 읽기 전 nil
    var recent: [RecentRun]?

    @ObservationIgnored private let store = RunStore.standard()

    init() {}

    /// 화면 캡처 · 미리보기 — 서버 없이 값만
    init(preview nickname: String, balance: Double?, runnerLevel: RunnerLevel?, records: Records, weekMeters: Double?,
         recent: [RecentRun]?, avatarId: Int? = nil, equipped: ServerSneaker? = nil) {
        self.nickname = nickname
        self.balance = balance
        loaded = balance != nil
        self.runnerLevel = runnerLevel
        self.records = records
        self.weekMeters = weekMeters
        self.recent = recent
        self.avatarId = avatarId
        self.equipped = equipped
        avatar = nil
    }

    func reload(service: SupabaseService, shoes: ShoesStore) async {
        let api = AccountAPI(service: service)
        loadLocal(owner: api.owner)
        if !shoes.loaded { await shoes.refresh() }
        equipped = shoes.equipped
        async let balance = api.balance()
        async let level = api.runnerLevel()
        let (b, l) = await (balance, level)
        self.balance = b
        loaded = b != nil
        runnerLevel = l
        await syncName(api: api)
    }

    /// 이 폰의 기록 · 사진 · 이름
    func loadLocal(owner: String?) {
        nickname = AccountPrefs.nickname
        avatar = AccountPrefs.loadAvatar()
        avatarId = AccountPrefs.avatarId
        let runs = store.runs()
        let totals = ProfileRunTotals.of(runs, owner: owner)
        records = .ready(meters: totals.meters, runs: totals.runs)
        weekMeters = totals.weekMeters
        recent = runs.filter { $0.owner == (owner ?? "") && $0.localVerdict != .void && $0.serverVerdict != "VOID" }
            .sorted { $0.startedAt > $1.startedAt }
            .prefix(3)
            .map { run in
                let kind: RecentRun.Kind = switch run.group?.kind {
                case .crew: .crew
                case .flash: .flash
                case nil: .solo
                }
                return RecentRun(id: run.startedAt, kind: kind, crewName: run.group?.kind == .crew ? run.group?.title : nil,
                                 startedAt: run.startedAt, distanceMeters: run.distanceMeters, durationSec: run.elapsedSec)
            }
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

    func nameSaved(_ name: String) { nickname = name }

    func avatarChanged() {
        avatar = AccountPrefs.loadAvatar()
        avatarId = AccountPrefs.avatarId
    }

    /// 머리에 무엇을 그릴까(안드로이드 `profileFace`) — 고른 것이 먼저: 내 사진 · 기본 이미지 · 신은 신발 · 빈 원
    var face: ProfileFace {
        if avatarId == AccountPrefs.avatarCustom, let avatar { return .photo(avatar) }
        if let id = avatarId, AvatarEmojis.all.indices.contains(id) { return .emoji(AvatarEmojis.all[id]) }
        if loaded, let equipped { return .shoe(equipped) }
        return .empty
    }
}

enum ProfileFace {
    case photo(UIImage)
    case emoji(String)
    case shoe(ServerSneaker)
    case empty
}

/// 기본 이미지(안드로이드 `AvatarEmojis` — 같은 차례 · 같은 번호)
enum AvatarEmojis {
    static let all = ["🏃", "🏃‍♀️", "⚡", "🔥", "💧", "🌪", "🐺", "🦅", "🐯", "🐉", "🦊", "🐢", "🚀", "🌙", "☀️", "💎"]
}
