import Foundation
import Observation

/// 함께 뛰기 탭이 읽는 목록 — 글(`post_feed`) · 크루(`crew_feed`). 화면이 보일 때 · 돌아올 때 다시 받는다(안드로이드 `CommunityViewModel` 의 목록 부분).
@MainActor
@Observable
final class TogetherFeed {
    enum Load: Equatable { case idle, loading, loaded, failed }

    private(set) var posts: [PostRow] = []
    private(set) var crews: [CrewRow] = []
    private(set) var postsLoad: Load = .idle
    private(set) var crewsLoad: Load = .idle
    /// 한 줄 알림(안드로이드 문자열 키)
    var noticeKey: String?

    @ObservationIgnored let server: TogetherServer
    @ObservationIgnored private var lastLoad: Int64 = 0

    init(server: TogetherServer) {
        self.server = server
    }

    var myCrews: [CrewRow] { crews.filter(\.isJoined) }
    var otherCrews: [CrewRow] { crews.filter { !$0.isJoined } }

    func crew(_ id: String) -> CrewRow? { crews.first { $0.id == id } }
    func post(_ id: Int64) -> PostRow? { posts.first { $0.id == id } }

    /// 30초가 지났을 때만(탭을 오갈 때)
    func refreshIfStale() async {
        guard RunController.nowMs() - lastLoad > 30_000 else { return }
        await refresh()
    }

    func refresh() async {
        lastLoad = RunController.nowMs()
        await refreshPosts()
        await refreshCrews()
    }

    func refreshPosts() async {
        if posts.isEmpty { postsLoad = .loading }
        do {
            posts = try await server.posts()
            postsLoad = .loaded
        } catch {
            if posts.isEmpty { postsLoad = .failed }
        }
    }

    func refreshCrews() async {
        if crews.isEmpty { crewsLoad = .loading }
        do {
            let next = try await server.crews()
            // 기다리던 가입 신청이 승인됐다 — "신청함"이던 크루가 "가입함"이 됐다(안드로이드 announceApprovals)
            let waiting = Set(crews.filter(\.isRequested).map(\.id))
            for crew in next where crew.isJoined && waiting.contains(crew.id) {
                InboxStore.shared.add(type: InboxType.crewJoined, argText: crew.name, argExtra: crew.id)
            }
            crews = next
            crewsLoad = .loaded
        } catch {
            if crews.isEmpty { crewsLoad = .failed }
        }
    }

    /// 크루 가입 — 자유 가입이면 바로, 승인제면 신청
    func join(_ crew: CrewRow) async {
        do {
            let result = try await server.crewJoin(crew.id)
            noticeKey = result == "JOINED" ? "crew_notice_joined" : "crew_notice_requested"
            await refreshCrews()
            if result == "JOINED" {
                InboxStore.shared.add(type: InboxType.crewJoined, argText: self.crew(crew.id)?.name ?? crew.name, argExtra: crew.id)
            }
        } catch {
            noticeKey = "crew_join_now_failed"
        }
    }

    func leave(_ crew: CrewRow) async -> Bool {
        do {
            try await server.crewLeave(crew.id)
            noticeKey = "crew_notice_left"
            await refreshCrews()
            return true
        } catch {
            noticeKey = "crew_notice_failed"
            return false
        }
    }

    /// 좋아요를 바라는 상태로 — 화면은 서버 답이 오면 다시 받는다
    func setLike(_ post: PostRow, liked: Bool) async {
        do {
            _ = try await server.postSetLike(post.id, liked: liked)
            await refreshPosts()
        } catch {
            noticeKey = "crew_notice_failed"
        }
    }
}
