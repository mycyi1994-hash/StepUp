import SwiftUI

/// 함께 뛰기 길 — 크루 홈 · 크루 게시판 · 글 상세
enum TogetherRoute: Hashable {
    case crew(String)
    case board(String)
    case post(Int64)
    case manage(String)
    case chat(String)
}

/// 함께 뛰기 탭 — 위 탭 번개러닝 / 크루 / 커뮤니티(안드로이드 `TogetherV3` 2026-12-01). 대기실에 들어가 있으면 탭 자리를 대기실이 채운다
/// (러닝 탭의 러닝 화면과 겹쳐 띄우지 않으려고 모달이 아니다).
struct TogetherTabView: View {
    enum Segment: String, CaseIterable, Identifiable {
        case flash, crew, community
        var id: String { rawValue }
        var titleKey: String {
            switch self {
            case .flash: return "tv3_tab_flash"
            case .crew: return "tv3_tab_crew"
            case .community: return "tv3_tab_community"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var segment: Segment = .flash
    @State private var feed: TogetherFeed?
    @State private var path: [TogetherRoute] = []

    private var party: PartyStore { model.together }

    var body: some View {
        Group {
            if party.phase == .lobby {
                LobbyView()
            } else if let feed {
                NavigationStack(path: $path) {
                    VStack(spacing: 12) {
                        Picker("", selection: $segment) {
                            ForEach(Segment.allCases) { Text(L($0.titleKey)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, StepUpMetrics.gutter)
                        if party.phase == .finished, party.kind == .crew {
                            CrewRunResultCard()
                                .padding(.horizontal, StepUpMetrics.gutter)
                        }
                        switch segment {
                        case .flash: FlashListView(feed: feed)
                        case .crew: CrewTabList(feed: feed) { path.append(.crew($0)) }
                        case .community: CommunityListView(feed: feed)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(StepUpColors.background.ignoresSafeArea())
                    .navigationTitle(L("tab_community"))
                    .navigationDestination(for: TogetherRoute.self) { route in
                        switch route {
                        case .crew(let id): CrewHomeView(feed: feed, crewId: id)
                        case .board(let id): CrewBoardView(feed: feed, crewId: id)
                        case .post(let id): PostDetailView(feed: feed, postId: id)
                        case .manage(let id): CrewManageView(feed: feed, crewId: id)
                        case .chat(let id): CrewChatView(feed: feed, crewId: id)
                        }
                    }
                }
                .task { await feed.refreshIfStale() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await feed.refreshIfStale() } }
                }
                .noticeBanner(Binding(get: { feed.noticeKey }, set: { feed.noticeKey = $0 }))
            } else {
                Color.clear
            }
        }
        .noticeBanner(Binding(get: { party.noticeKey }, set: { party.noticeKey = $0 }))
        .onAppear {
            if feed == nil { feed = TogetherFeed(server: party.server) }
        }
    }
}

// MARK: - 번개러닝

/// 번개러닝 칸 — 앞으로 열릴 번개(가까운 시각 먼저) · 누르면 참가하고 대기실로 · 아래 "번개러닝 열기"
struct FlashListView: View {
    @Environment(AppModel.self) private var model
    let feed: TogetherFeed
    @State private var composing = false

    var body: some View {
        let flashes = TogetherRules.flashes(feed.posts, now: model.together.now)
        VStack(spacing: 12) {
            List {
                if feed.postsLoad == .failed {
                    RetryRow(titleKey: "board_load_failed") { Task { await feed.refreshPosts() } }
                } else if flashes.isEmpty, feed.postsLoad != .loading {
                    Text(L("tv3_flash_none"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                ForEach(flashes) { post in
                    FlashRow(post: post, now: model.together.now) {
                        Task { await model.together.openFlash(post) }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable { await feed.refreshPosts() }
            PrimaryButton(title: L("tv3_open_flash"), state: model.together.busy ? .loading : .idle, arrow: false, systemImage: "bolt.fill") {
                Task { await model.together.openFlashQuick() }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.bottom, 12)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { composing = true } label: { Image(systemName: "square.and.pencil") }
                    .accessibilityLabel(L("d26_flash_header"))
            }
        }
        .sheet(isPresented: $composing) {
            PostComposeView(feed: feed, crewId: "", flash: true)
        }
    }
}

private struct FlashRow: View {
    let post: PostRow
    let now: Int64
    let onEnter: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(post.title)
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                    .lineLimit(2)
                Text(subtitle)
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(L("tv3_people", post.joinedN, max(post.cap, post.joinedN)))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                Button(L("tv3_enter"), action: onEnter)
                    .stepUpText(StepUpType.smallButton)
                    .buttonStyle(.borderedProminent)
                    .tint(StepUpColors.primary)
            }
        }
        .padding(.vertical, 6)
        .listRowBackground(Color.clear)
    }

    private var subtitle: String {
        var parts: [String] = []
        if !post.authorName.isEmpty { parts.append(post.authorName) }
        parts.append(TogetherTime.startLine(meetAt: post.meetAtMs, now: now))
        if post.isRemote { parts.append(L("d26_mode_remote")) } else if let place = post.place, !place.isEmpty { parts.append(place) }
        return parts.joined(separator: ", ")
    }
}

// MARK: - 커뮤니티

/// 커뮤니티 칸 — 크루 밖 글(읽기 · 좋아요 · 댓글). 글쓰기는 크루 게시판에서(안드로이드와 같다)
struct CommunityListView: View {
    let feed: TogetherFeed

    var body: some View {
        let posts = TogetherRules.communityPosts(feed.posts)
        List {
            if feed.postsLoad == .failed {
                RetryRow(titleKey: "board_load_failed") { Task { await feed.refreshPosts() } }
            } else if posts.isEmpty, feed.postsLoad != .loading {
                Text(L("community_board_empty"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            ForEach(posts) { post in
                NavigationLink(value: TogetherRoute.post(post.id)) { PostRowView(post: post) }
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { await feed.refreshPosts() }
    }
}

// MARK: - 작은 부품

/// 다시 불러오기 한 줄
struct RetryRow: View {
    let titleKey: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L(titleKey)).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                Text(L("crew_retry")).stepUpText(StepUpType.smallButton).foregroundStyle(StepUpColors.accentText)
            }
        }
        .listRowBackground(Color.clear)
    }
}

/// 카드 바탕
struct TogetherCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).stroke(StepUpColors.rim, lineWidth: StepUpMetrics.rimWidth))
    }
}

/// 한 줄 알림 — 3초 뒤 저절로 사라진다
private struct NoticeBanner: ViewModifier {
    @Binding var key: String?

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let key {
                Text(L(key))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.onPrimary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.black.opacity(0.82)))
                    .padding(.horizontal, StepUpMetrics.gutter)
                    .padding(.bottom, 90)
                    .onTapGesture { self.key = nil }
                    .task(id: key) {
                        try? await Task.sleep(for: .seconds(3))
                        if self.key == key { self.key = nil }
                    }
            }
        }
    }
}

extension View {
    func noticeBanner(_ key: Binding<String?>) -> some View { modifier(NoticeBanner(key: key)) }
}

/// 시각 글 — 폰의 시간대로
enum TogetherTime {
    static func clock(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("HH:mm")
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
    }

    /// "오늘 19:00" · "내일 07:30" · 지났으면 "달리는 중"
    static func startLine(meetAt: Int64, now: Int64) -> String {
        guard meetAt > 0 else { return L("tv3_soon") }
        if meetAt <= now { return L("tv3_started") }
        let calendar = Calendar.current
        let date = Date(timeIntervalSince1970: TimeInterval(meetAt) / 1000)
        if calendar.isDateInToday(date) { return L("crew3_when_today", clock(meetAt)) }
        if calendar.isDateInTomorrow(date) { return L("crew3_when_tomorrow", clock(meetAt)) }
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("MMMd HH:mm")
        return formatter.string(from: date)
    }

    /// 날짜와 시각 — 폰 언어의 모양
    static func dateTime(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("yMMMd HH:mm")
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
    }

    /// 남은 시간 "3:05"
    static func countdown(_ ms: Int64) -> String {
        let total = max(0, Int((ms + 999) / 1000))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
