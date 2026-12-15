import Foundation
import Observation

/// 동네 이야기의 이 폰 상태 — 숨긴 글 · 쓰다 만 글 · 최근 장소(계정마다 따로, 이 폰에만) · 목록에 띄울 확인 한 줄.
/// 안드로이드 `CommunityRepository` 의 hiddenStories · storyDraft · recentStoryPlaces · storyNotice 와 같은 규칙.
@MainActor
@Observable
final class StoriesStore {
    static let shared = StoriesStore()

    /// 목록에 잠깐 띄울 확인
    var notice: StoryNotice?
    /// 주변 범위 · 고른 장소 — 목록과 지도가 함께 쓴다(탭을 오가도 그대로)
    var range: StoryRange = .km1
    var placeFilter: StoryPlace?
    /// 바뀔 때마다 1 — 화면이 숨김 · 쓰다 만 글을 다시 읽게
    private(set) var revision = 0

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    static let recentLimit = 5

    private func key(_ name: String, _ owner: String) -> String { "\(name).\(owner.isEmpty ? "_" : owner)" }

    // MARK: - 숨김

    func hidden(_ owner: String) -> Set<Int64> {
        _ = revision
        let list = defaults.array(forKey: key("story_hidden", owner)) as? [NSNumber] ?? []
        return Set(list.map(\.int64Value))
    }

    func setHidden(_ owner: String, _ id: Int64, _ hidden: Bool) {
        var set = self.hidden(owner)
        if hidden { set.insert(id) } else { set.remove(id) }
        defaults.set(set.map { NSNumber(value: $0) }, forKey: key("story_hidden", owner))
        revision += 1
    }

    /// 이 글 숨기기 — 이 폰 · 이 계정의 목록에서만(글쓴이 차단과 다르다)
    func hide(_ owner: String, _ id: Int64) {
        setHidden(owner, id, true)
        notice = .hidden(id)
    }

    func undoHide(_ owner: String, _ id: Int64) {
        if notice == .hidden(id) { notice = nil }
        setHidden(owner, id, false)
    }

    // MARK: - 쓰다 만 글

    func draft(_ owner: String) -> StoryDraft? {
        _ = revision
        guard let data = defaults.data(forKey: key("story_draft", owner)) else { return nil }
        return try? JSONDecoder().decode(StoryDraft.self, from: data)
    }

    func saveDraft(_ owner: String, _ draft: StoryDraft?) {
        if let draft, let data = try? JSONEncoder().encode(draft) {
            defaults.set(data, forKey: key("story_draft", owner))
        } else {
            defaults.removeObject(forKey: key("story_draft", owner))
        }
        revision += 1
    }

    // MARK: - 최근 장소

    /// 이 계정으로 글에 붙였던 공개 장소(이 폰에 남긴 것 + 목록의 내 글) — 최근 것부터 다섯
    func recentPlaces(_ owner: String, posts: [PostRow]) -> [StoryPlace] {
        _ = revision
        var saved: [StoryPlace] = []
        if let data = defaults.data(forKey: key("story_recent_places", owner)),
           let list = try? JSONDecoder().decode([StoryPlace].self, from: data) { saved = list }
        let mine = posts.filter { $0.isMine && $0.isStory }.sorted { $0.createdAtMs > $1.createdAtMs }.compactMap(\.storyPlace)
        var seen = Set<String>()
        var out: [StoryPlace] = []
        for place in saved + mine where seen.insert(place.key).inserted {
            out.append(place)
            if out.count == Self.recentLimit { break }
        }
        return out
    }

    func rememberPlace(_ owner: String, _ place: StoryPlace) {
        var list: [StoryPlace] = []
        if let data = defaults.data(forKey: key("story_recent_places", owner)),
           let saved = try? JSONDecoder().decode([StoryPlace].self, from: data) { list = saved }
        list.removeAll { $0.key == place.key }
        list.insert(place, at: 0)
        if let data = try? JSONEncoder().encode(Array(list.prefix(Self.recentLimit))) {
            defaults.set(data, forKey: key("story_recent_places", owner))
        }
        revision += 1
    }

    // MARK: - 확인 한 줄

    func consume(_ shown: StoryNotice) {
        if notice == shown { notice = nil }
    }
}

/// 이 폰에 남은 이 계정의 러닝(안드로이드 `StoryLocalRuns` — 개수 · 3일 안의 올라가지 않은 러닝)
enum StoryLocalRunsReader {
    static func read(_ runs: [SavedRun], owner: String, since: Int64) -> StoryLocalRuns {
        let mine = runs.filter { $0.owner == owner || $0.owner.isEmpty }
        let pending = mine.contains { ($0.upload == .pending || $0.upload == .failed) && $0.endedAt >= since }
        return StoryLocalRuns(count: mine.count, pendingRecent: pending)
    }
}
