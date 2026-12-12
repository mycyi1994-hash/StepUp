import SwiftUI

/// 함께 뛰기 길 — 크루 홈 · 크루 게시판 · 글 상세
enum TogetherRoute: Hashable {
    case crew(String)
    case board(String)
    case post(Int64)
    case manage(String)
    case chat(String)
    /// 모든 번개러닝(지난 · 찬 번개까지)
    case allFlashes
    /// 크루 만들기(CrewMakeV3)
    case makeCrew
    /// 동네 이야기 — 상세 · 쓰기(고치기 · 이어 쓰기) · 지도(먼저 고를 장소는 `StoryMapSeed`)
    case story(Int64)
    case storyCompose(edit: Int64, resume: Bool)
    case storyMap
    /// 크루 보기(명함 — 가입 전 크루 · 크루 소개)
    case crewInfo(String)
    /// 크루 달리기 목록 · 크루원(예전 크루 홈)
    case crewRooms(String)
    /// 들어가기 전 만나서 방(meet-08)
    case roomPreview(String, Int64)
    /// 크루 관리 V3(U3_크루_관리)
    case manageV3(String)
    /// 번개러닝 상세(사진 포스터)
    case flashDetail(Int64)
    /// 크루 소개 · 모임 정보 고치기 · 가입 신청 · 크루원 · 명함 · 주간 · 모임 · 참석자 · 레벨(CrewPeopleV3)
    case crewEditProfile(String)
    case crewEditRunning(String)
    case crewRequestsV3(String)
    case crewMembers(String)
    case crewPerson(String, String)
    case crewWeek(String)
    case crewMeeting(Int64)
    case crewAttendees(Int64)
    case crewLevel(String)
}

/// 함께 뛰기 탭(안드로이드 `CommunityScreen` 의 2026-12-01 머리) — 큰 제목 · 찾기 원 · 위 탭 넷(번개러닝 · 크루 · 커뮤니티 · 채팅).
/// 대기실(번개 · 크루)은 안드로이드처럼 화면을 덮어 연다(그 번개 · 방의 길로 넘어가는 것과 같다).
struct TogetherTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var segment = TogetherTabsV3.flash
    @State private var searching = false
    @State private var query = ""
    @State private var feed: TogetherFeed?
    @State private var path: [TogetherRoute] = []
    @State private var chatRooms: [ChatRoomRow]?
    @State private var chatFailed = false
    @State private var fullOf: String?
    @State private var entering: Int64?
    /// 크루 달리기 열기(크루 탭의 주 버튼)
    @State private var crewOpening: CrewRow?
    /// 크루 달리기 열기 시트가 다 닫혔다(대기실 덮기는 그 뒤)
    @State private var sheetGone = true

    private var party: PartyStore { model.together }

    var body: some View {
        Group {
            if let feed {
                NavigationStack(path: $path) {
                    VStack(spacing: 0) {
                        TogetherHeaderV3(searching: searching, query: $query, onSearch: { searching = true },
                                         onCloseSearch: { searching = false; query = "" })
                        TogetherTabsV3(selected: segment, onSelect: { segment = $0 }, chatUnread: chatUnread)
                            .padding(.top, 6)
                        content(feed)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(StepUpColors.background.ignoresSafeArea())
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: TogetherRoute.self) { route in
                        switch route {
                        case .crew(let id):
                            CrewHomeV3Screen(feed: feed, crewId: id, onRoute: { path.append($0) }, onOpenRun: { sheetGone = false; crewOpening = $0 })
                        case .crewInfo(let id):
                            CrewDetailV3Screen(feed: feed, crewId: id,
                                               onOpenHome: { path.append(.crew($0)) }, onManage: { path.append(.manageV3($0)) })
                        case .crewRooms(let id): CrewHomeView(feed: feed, crewId: id)
                        case .flashDetail(let pid): FlashDetailV3Screen(feed: feed, postId: pid) { path.append(.post($0)) }
                        case .manageV3(let id): CrewManageV3Screen(feed: feed, crewId: id, onRoute: { path.append($0) })
                        case .crewEditProfile(let id): CrewEditProfileV3(feed: feed, crewId: id)
                        case .crewEditRunning(let id): CrewEditRunningV3(crewId: id)
                        case .crewRequestsV3(let id): CrewRequestsV3(feed: feed, crewId: id)
                        case .crewMembers(let id): CrewMembersV3(crewId: id) { path.append(.crewPerson(id, $0)) }
                        case .crewPerson(let id, let user): CrewPersonV3(feed: feed, crewId: id, userId: user)
                        case .crewWeek(let id): CrewWeekV3(crewId: id) { path.append(.crewPerson(id, $0)) }
                        case .crewMeeting(let mid): CrewMeetingV3(meetingId: mid) { path.append(.crewAttendees(mid)) }
                        case .crewAttendees(let mid): CrewAttendeesV3(meetingId: mid)
                        case .crewLevel(let id): CrewLevelV3(crewId: id)
                        case .roomPreview(let id, let pid):
                            if let crew = feed.crew(id) { CrewRoomPreviewV3Screen(crew: crew, partyId: pid) }
                        case .board(let id): CrewBoardView(feed: feed, crewId: id)
                        case .post(let id): PostDetailView(feed: feed, postId: id)
                        case .manage(let id): CrewManageView(feed: feed, crewId: id)
                        case .chat(let id): CrewChatView(feed: feed, crewId: id)
                        case .allFlashes: FlashListView(feed: feed)
                        case .story(let id):
                            StoryDetailView(feed: feed, postId: id,
                                            onOpenPlace: { place in StoryMapSeed.place = place; path.append(.storyMap) },
                                            onEdit: { path.append(.storyCompose(edit: $0, resume: false)) })
                        case .storyCompose(let edit, let resume):
                            StoryComposeView(feed: feed, edit: edit, resume: resume) { path.removeLast() }
                        case .storyMap:
                            StoryMapView(feed: feed) { path.append(.story($0)) }
                        case .makeCrew:
                            CrewMakeView(feed: feed) { id in
                                // 만든 크루 홈으로 — 만들기 화면은 길에서 뺀다
                                path.removeLast()
                                path.append(.crew(id))
                            }
                        }
                    }
                }
                .task {
                    await feed.refreshIfStale()
                    await loadChatRooms()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await feed.refreshIfStale(); await loadChatRooms() } }
                }
                .noticeBanner(Binding(get: { feed.noticeKey }, set: { feed.noticeKey = $0 }))
            } else {
                Color.clear
            }
        }
        .noticeBanner(Binding(get: { party.noticeKey }, set: { party.noticeKey = $0 }))
        // 대기실은 화면을 덮는다 — 출발 연출 · 러닝이 켜질 때는 걷는다(러닝 화면은 러닝 탭이 덮는다)
        // 시트(크루 달리기 열기)가 떠 있는 동안은 덮지 않는다 — 시트가 다 닫힌 뒤(onDismiss) 연다(시트 위에서 덮으면 대기실이 열리지 않았다)
        .fullScreenCover(isPresented: Binding(get: { party.presentsLobby && crewOpening == nil && sheetGone }, set: { _ in })) {
            LobbyView().environment(model)
        }
        .fullScreenCover(item: Binding(get: { party.terminal?.kind == .missed ? party.terminal : nil }, set: { party.terminal = $0 })) { terminal in
            CrewTerminalV3View(terminal: terminal) { id in path.append(.crew(id)) }.environment(model)
        }
        .overlay {
            if let terminal = party.terminal, terminal.kind == .cancelled {
                CrewTerminalV3View(terminal: terminal) { _ in }.environment(model)
            }
        }
        .sheet(item: $crewOpening, onDismiss: { sheetGone = true }) { crew in
            CrewOpenV3Screen(crew: crew).environment(model)
        }
        .onAppear {
            if feed == nil { feed = TogetherFeed(server: party.server) }
        }
    }

    private var chatUnread: Int { (chatRooms ?? []).reduce(0) { $0 + max(0, $1.unread ?? 0) } }

    @ViewBuilder private func content(_ feed: TogetherFeed) -> some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        switch segment {
        case TogetherTabsV3.flash:
            let flashes = TogetherRules.flashes(feed.posts, now: party.now).filter { post in
                q.isEmpty || post.title.localizedCaseInsensitiveContains(q) || post.authorName.localizedCaseInsensitiveContains(q)
            }
            FlashRunsBody(
                flashes: flashes, now: party.now,
                failed: feed.postsLoad == .failed, loaded: feed.postsLoad == .loaded,
                onRetry: { Task { await feed.refreshPosts() } },
                onEnter: { post in enterFlash(post, feed) },
                entering: entering,
                onAllFlashes: { path.append(.allFlashes) },
                opening: party.busy,
                onOpen: { Task { await party.openFlashQuick() } },
                fullOf: $fullOf)
        case TogetherTabsV3.crew:
            CrewTabV3(feed: feed, query: q,
                      onOpenCrew: { id in path.append(feed.crew(id)?.isJoined == true ? .crew(id) : .crewInfo(id)) },
                      onOpenCrewHome: { path.append(.crew($0)) },
                      onCreate: { path.append(.makeCrew) },
                      onOpenRun: { sheetGone = false; crewOpening = $0 },
                      onOpenRoom: { crew, room in
                          // 만나서 방이고 아직 들어가지 않았으면 방 화면부터(안드로이드 needsPreview)
                          if room.needsPreview { path.append(.roomPreview(crew.id, room.id)) } else {
                              Task { await party.openCrewRoom(crewId: crew.id, crewName: crew.name, partyId: room.id) }
                          }
                      })
        case TogetherTabsV3.chat:
            ChatListBody(rooms: chatRooms, failed: chatFailed, query: q,
                         onOpenRoom: { path.append(.chat($0)) },
                         onFindCrews: { segment = TogetherTabsV3.crew },
                         onRetry: { Task { await loadChatRooms() } })
                .task { await loadChatRooms() }
        default:
            StoriesTab(feed: feed, query: q, onOpenPost: { path.append(.story($0)) },
                       onOpenMap: { place in StoryMapSeed.place = place; path.append(.storyMap) },
                       onWrite: { resume in path.append(.storyCompose(edit: 0, resume: resume)) })
        }
    }

    /// 방을 누르면(파란 카드의 "들어가기"도) 참가한 뒤 그 번개의 대기실로 — 찬 방이면 한 줄 알림만
    private func enterFlash(_ post: PostRow, _ feed: TogetherFeed) {
        guard entering == nil else { return }
        if TogetherRules.isFull(post), !post.isJoined, !post.isMine {
            withAnimation { fullOf = post.authorName }
            return
        }
        entering = post.id
        Task {
            await party.openFlash(post)
            entering = nil
        }
    }

    private func loadChatRooms() async {
        do {
            chatRooms = try await party.server.chatRooms()
            chatFailed = false
        } catch {
            if chatRooms == nil { chatFailed = true }
        }
    }
}

// MARK: - 번개러닝

/// 모든 번개러닝(안드로이드 `BoardTab(onlyFlash = true)`) — 번개 목록 · 오른쪽 위 모집 글쓰기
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
                    // 번개러닝이 하나도 없으면 빈 줄 대신 스댕이(안드로이드 2026-12-09 사용자)
                    FlashEmptyCard()
                        .padding(.top, 8)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: StepUpMetrics.gutter, bottom: 0, trailing: StepUpMetrics.gutter))
                }
                ForEach(flashes) { post in
                    // 번개를 누르면 상세(사진 포스터 — 안드로이드 FlashRunDetailScreen), 거기서 대기실로
                    NavigationLink(value: TogetherRoute.flashDetail(post.id)) {
                        FlashRow(post: post, now: model.together.now) {}.allowsHitTesting(false)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable { await feed.refreshPosts() }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(L("tv3_all_flashes"))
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
