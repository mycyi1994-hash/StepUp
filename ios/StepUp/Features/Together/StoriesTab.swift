import CoreLocation
import MapKit
import Observation
import SwiftUI

// 동네 이야기(함께 뛰기의 커뮤니티 칸) — 안드로이드 `stories/StoriesTab.kt` · `StoryFeedCard.kt` · `StoriesViewModel.kt` 를 옮겼다.
// 글 = post_feed 의 번개 아닌 · 크루 밖 글. 거리는 보는 사람의 위치에서 글 장소까지(모르면 거리를 만들지 않는다).

/// 글에 붙인 공개 장소(안드로이드 `StoryPlace`)
struct StoryPlace: Equatable, Codable {
    let name: String
    let address: String
    let lat: Double
    let lng: Double

    var point: GeoPoint { GeoPoint(lat: lat, lng: lng) }
    /// 같은 장소로 묶는 열쇠 — 이름이 같고 좌표가 약 10m 안
    var key: String { "\(name)@\(String(format: "%.4f", lat)),\(String(format: "%.4f", lng))" }
}

extension PostRow {
    /// 이 글에 붙은 공개 장소 — 이름이나 좌표가 없으면 nil
    var storyPlace: StoryPlace? {
        guard let lat, let lng, let place, !place.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return StoryPlace(name: place, address: placeAddress ?? "", lat: lat, lng: lng)
    }

    /// 동네 이야기에 들어가는 글 — 번개가 아닌 · 크루 밖 글
    var isStory: Bool { !isFlash && crew.isEmpty }
}

/// 주변 범위 — 기본 1km
enum StoryRange: String, CaseIterable {
    case m500 = "M500", km1 = "KM1", km3 = "KM3"

    var meters: Double {
        switch self {
        case .m500: return 500
        case .km1: return 1_000
        case .km3: return 3_000
        }
    }

    var labelKey: String {
        switch self {
        case .m500: return "story_range_500"
        case .km1: return "story_range_1k"
        case .km3: return "story_range_3k"
        }
    }

    var hintKey: String {
        switch self {
        case .m500: return "story_blue_range_500_hint"
        case .km1: return "story_blue_range_1k_hint"
        case .km3: return "story_blue_range_3k_hint"
        }
    }

    var next: StoryRange? {
        switch self {
        case .m500: return .km1
        case .km1: return .km3
        case .km3: return nil
        }
    }
}

struct StoryItem: Identifiable {
    let post: PostRow
    let place: StoryPlace?
    let meters: Double?
    var id: Int64 { post.id }
}

/// 목록 · 핀 · 예전 글 한 벌
struct StoryListState {
    var nearby: [StoryItem] = []
    var pins: [StoryPin] = []
    var legacy: [StoryItem] = []
    var filterKey: String?
}

/// 목록 · 장소 없는 예전 글(안드로이드 `buildStoryList`)
enum StoryList {
    static func build(_ posts: [PostRow], from: GeoPoint?, range: StoryRange) -> (nearby: [StoryItem], legacy: [StoryItem]) {
        let visible = posts.filter(\.isStory)
        let withPlace = visible.compactMap { post -> StoryItem? in
            guard let place = post.storyPlace else { return nil }
            return StoryItem(post: post, place: place, meters: from.map { haversineMeters($0, place.point) })
        }
        let inRange = from == nil ? [] : withPlace.filter { ($0.meters ?? .greatestFiniteMagnitude) <= range.meters }
        let nearby = inRange.sorted { $0.post.createdAtMs > $1.post.createdAtMs }
        let legacy = visible.filter { $0.storyPlace == nil }.sorted { $0.createdAtMs > $1.createdAtMs }
            .map { StoryItem(post: $0, place: nil, meters: nil) }
        return (nearby, legacy)
    }

    /// 목록 · 지도 핀 · 예전 글을 한 번에(안드로이드 `buildStoryList`) — 같은 범위 · 장소 필터 · 숨김 기준
    static func state(_ posts: [PostRow], hidden: Set<Int64>, from: GeoPoint?, range: StoryRange, filter: StoryPlace?) -> StoryListState {
        let visible = posts.filter { $0.isStory && !hidden.contains($0.id) }
        let withPlace: [StoryItem] = visible.compactMap { post in
            guard let place = post.storyPlace else { return nil }
            return StoryItem(post: post, place: place, meters: from.map { haversineMeters($0, place.point) })
        }
        let inRange = from == nil ? [] : withPlace.filter { ($0.meters ?? .greatestFiniteMagnitude) <= range.meters }
        let shown = (filter.map { f in withPlace.filter { $0.place?.key == f.key } } ?? inRange)
            .sorted { $0.post.createdAtMs > $1.post.createdAtMs }
        var pinSource = inRange
        if filter != nil {
            var ids = Set(inRange.map(\.post.id))
            for item in shown where ids.insert(item.post.id).inserted { pinSource.append(item) }
        }
        var order: [String] = []
        var groups: [String: [StoryItem]] = [:]
        for item in pinSource {
            guard let key = item.place?.key else { continue }
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(item)
        }
        let pins: [StoryPin] = order.compactMap { key in
            guard let items = groups[key], let first = items.first, let place = first.place else { return nil }
            return StoryPin(place: place, count: items.count, meters: first.meters)
        }.sorted { ($0.meters ?? .greatestFiniteMagnitude) < ($1.meters ?? .greatestFiniteMagnitude) }
        let legacy = filter == nil
            ? visible.filter { $0.storyPlace == nil }.sorted { $0.createdAtMs > $1.createdAtMs }.map { StoryItem(post: $0, place: nil, meters: nil) }
            : []
        return StoryListState(nearby: shown, pins: pins, legacy: legacy, filterKey: filter?.key)
    }

    /// 찾기 칸의 글로 거른다 — 제목 · 글 · 글쓴이 · 장소
    static func matches(_ item: StoryItem, _ query: String) -> Bool {
        guard !query.isEmpty else { return true }
        return item.post.title.localizedCaseInsensitiveContains(query) || item.post.bodyText.localizedCaseInsensitiveContains(query)
            || item.post.authorName.localizedCaseInsensitiveContains(query) || (item.place?.name.localizedCaseInsensitiveContains(query) ?? false)
    }
}

/// 지금 위치 · 권한(안드로이드 `rememberCurrentLocation` · `StepPermissions.hasLocation`)
@MainActor
@Observable
final class StoryLocator: NSObject, CLLocationManagerDelegate {
    private(set) var here: GeoPoint?
    private(set) var status: CLAuthorizationStatus
    @ObservationIgnored private let manager = CLLocationManager()

    override init() {
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var allowed: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }
    var denied: Bool { status == .denied || status == .restricted }

    func start() {
        if allowed { manager.requestLocation() }
    }

    func ask() { manager.requestWhenInUseAuthorization() }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let next = manager.authorizationStatus
        Task { @MainActor in
            self.status = next
            self.start()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let point = GeoPoint(lat: last.coordinate.latitude, lng: last.coordinate.longitude)
        Task { @MainActor in self.here = point }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

/// 동네 이야기 칸(안드로이드 `StoriesTab`) — 위치를 알면 목록, 모르면 위치 안내. 아래 주 버튼 "이야기 쓰기" 하나
struct StoriesTab: View {
    @Environment(AppModel.self) private var model
    let feed: TogetherFeed
    let query: String
    let onOpenPost: (Int64) -> Void
    var onOpenMap: (StoryPlace?) -> Void = { _ in }
    var onWrite: (Bool) -> Void = { _ in }

    @State private var locator = StoryLocator()
    /// 직접 고른 지역(안드로이드 `UserPrefs.storyRegion` — 폰에)
    @State private var region: StoryPlace? = StoryRegionStore.load()
    @State private var areaName = ""
    @State private var areaAt: GeoPoint?
    @State private var choosingRegion = false
    @State private var showRange = false
    @State private var showResume = false
    @State private var askClosed = false
    @State private var waitedTooLong = false

    private var store: StoriesStore { StoriesStore.shared }
    private var owner: String { model.together.server.currentUserID ?? "" }
    private var range: StoryRange { store.range }

    var body: some View {
        Group {
            if let origin {
                listBody(origin.point)
            } else {
                locationBody
            }
        }
        .onAppear {
            locator.start()
            region = StoryRegionStore.load()
        }
        .task(id: locator.here) { await lookUpArea() }
        .sheet(isPresented: $showRange) {
            StoryRangeSheet(current: range, areaLabel: origin?.label ?? "", onChangeRegion: {
                showRange = false
                choosingRegion = true
            }) { picked in
                store.range = picked
                showRange = false
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showResume) { resumeSheet }
        .navigationDestination(isPresented: $choosingRegion) {
            StoryRegionScreen(locator: locator) { place in
                StoryRegionStore.save(place)
                region = place
                choosingRegion = false
            }
        }
    }

    /// 기준점 — 고른 지역이 있으면 그 지역, 없으면 폰 위치(안드로이드 `origin`)
    private var origin: (point: GeoPoint, label: String, manual: Bool)? {
        if let region { return (region.point, region.name, true) }
        if let here = locator.allowed ? locator.here : nil { return (here, areaName, false) }
        return nil
    }

    /// 동네 이름 — 300m 넘게 옮겼을 때만 다시 묻는다
    private func lookUpArea() async {
        guard let here = locator.here else { return }
        if let last = areaAt, haversineMeters(last, here) < 300 { return }
        areaAt = here
        areaName = await PlaceSearch.areaName(here) ?? ""
    }

    /// 새 글은 지금 보는 장소(목록에서 고른 장소)를 먼저 넣어 둔다
    private func writeNew() {
        StoryComposeSeed.place = store.placeFilter
        onWrite(false)
    }

    /// 아래 "이야기 쓰기" — 쓰다 만 글이 있으면 이어 쓰기부터 묻는다
    private func startWriting() {
        if store.draft(owner) != nil { showResume = true } else { writeNew() }
    }

    @ViewBuilder private var resumeSheet: some View {
        if let draft = store.draft(owner) {
            StorySheet(title: L("story_resume_title"), onDismiss: { showResume = false }) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(draft.preview).runText(17, .semibold).foregroundStyle(RunTone.text).lineLimit(2)
                    Text([draft.place?.name, L("story_blue_draft_saved_tag")].compactMap { $0 }.joined(separator: ", "))
                        .runText(14, .medium).foregroundStyle(RunTone.label).lineLimit(1)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14).fill(RunTone.inset))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(RunTone.panelEdge, lineWidth: 1))
                .padding(.top, 8)
                StoryButton(title: L("story_resume_continue")) {
                    showResume = false
                    onWrite(true)
                }
                .padding(.top, 18)
                StoryTextButton(title: L("story_blue_resume_new")) {
                    showResume = false
                    store.saveDraft(owner, nil)
                    writeNew()
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            }
        }
    }

    // MARK: - 목록

    @ViewBuilder private func listBody(_ here: GeoPoint) -> some View {
        let filter = store.placeFilter
        let built = StoryList.state(feed.posts, hidden: store.hidden(owner), from: here, range: range, filter: filter)
        let nearby = built.nearby.filter { StoryList.matches($0, query) }
        let legacy = built.legacy.filter { StoryList.matches($0, query) }
        StoriesListContent(
            label: origin?.label ?? "", manual: origin?.manual ?? false, range: range, filter: filter,
            nearby: nearby, legacy: legacy, load: feed.postsLoad, notice: store.notice,
            onOpenRange: { showRange = true },
            onOpenMap: onOpenMap,
            onClearFilter: { store.placeFilter = nil },
            onWiden: { if let next = range.next { store.range = next } },
            onRetry: { Task { await feed.refreshPosts() } },
            onRefresh: { await feed.refreshPosts() },
            onWrite: { startWriting() },
            onOpenPost: onOpenPost,
            onLike: { post in Task { await feed.setLike(post, liked: !post.isLiked) } },
            onNoticeDone: { shown in store.consume(shown) },
            onUndo: { id in store.undoHide(owner, id) })
    }

    // MARK: - 위치를 모를 때

    private var locationBody: some View {
        let locating = locator.allowed
        let searching = locating && !waitedTooLong
        let askOpen = !locator.allowed && !askClosed
        return ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("story_blue_area_unknown_title")).stepUpText(StepUpType.largeTitle.copy(size: 30))
                                .foregroundStyle(StepUpColors.label).accessibilityAddTraits(.isHeader)
                            Text(L("story_blue_need_area")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(spacing: 10) {
                            if searching { ProgressView().controlSize(.large) } else {
                                Image(systemName: "mappin.and.ellipse").font(.system(size: 34)).foregroundStyle(StepUpColors.accentText)
                            }
                            Text(L(searching ? "story_blue_locating_short" : "story_blue_need_location"))
                                .stepUpText(StepUpType.rowSubtitle.copy(size: 14, weight: .semibold)).foregroundStyle(StepUpColors.label)
                        }
                        .frame(maxWidth: .infinity, minHeight: 150)
                        .background(RoundedRectangle(cornerRadius: 18).fill(StepUpColors.fill))
                    }
                    .padding(.top, 14)
                    Text(L("story_blue_nearby_title")).stepUpText(StepUpType.section.copy(size: 21, weight: .extraBold))
                        .foregroundStyle(StepUpColors.label).padding(.top, 18).frame(minHeight: 48)
                    Rectangle().fill(StepUpColors.separator).frame(height: 1)
                    if !askOpen {
                        Group {
                            if searching {
                                VStack(spacing: 6) {
                                    ProgressView().controlSize(.large).padding(.bottom, 12)
                                    Text(L("story_blue_locating_title")).stepUpText(StepUpType.section.copy(size: 21, weight: .extraBold))
                                    Text(L("story_blue_locating_body")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
                                }
                            } else if locating {
                                StoryStateBlock(systemImage: "location.slash", titleKey: "story_blue_location_failed_title",
                                                bodyKey: "story_blue_location_failed_body")
                            } else {
                                StoryStateBlock(systemImage: "mappin.and.ellipse", titleKey: "story_blue_ask_closed_title",
                                                bodyKey: "story_blue_ask_closed_body")
                            }
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                if !askOpen {
                    PrimaryButton(title: L("story_location_region"), arrow: false) { choosingRegion = true }
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                }
                if !askOpen, !searching {
                    Button(L(locator.denied ? "cd_open_settings" : (locating ? "story_blue_locate_again" : "story_location_use"))) {
                        if locator.denied { openSettings() } else if locating { waitedTooLong = false; locator.start() } else { locator.ask() }
                    }
                    .stepUpText(StepUpType.smallButton)
                    .foregroundStyle(StepUpColors.accentText)
                    .frame(minHeight: 48)
                    .padding(.bottom, 12)
                }
            }
            if askOpen {
                StepUpColors.sheetScrim.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        Text(L(locator.denied ? "story_blue_denied_title" : "story_blue_ask_title"))
                            .stepUpText(StepUpTextStyle.kr(28, .extraBold, -0.02, 1.3)).foregroundStyle(StepUpColors.label)
                        Spacer()
                        Button { askClosed = true } label: {
                            Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(StepUpColors.label)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(L("common_close"))
                    }
                    Text(L(locator.denied ? "story_blue_denied_body" : "story_blue_ask_body"))
                        .stepUpText(StepUpTextStyle.kr(16, .medium, -0.02, 1.55)).foregroundStyle(StepUpColors.label)
                        .padding(.top, 12)
                    PrimaryButton(title: L(locator.denied ? "cd_open_settings" : "story_location_use"), arrow: false) {
                        if locator.denied { openSettings() } else { locator.ask() }
                    }
                    .padding(.top, 22)
                    Button { choosingRegion = true } label: {
                        Text(L("story_location_region")).stepUpText(StepUpType.button).foregroundStyle(StepUpColors.label)
                            .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                            .background(Capsule().fill(StepUpColors.fill))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 10)
                }
                .padding(24)
                .background(UnevenRoundedRectangle(topLeadingRadius: StepUpMetrics.sheetRadius, topTrailingRadius: StepUpMetrics.sheetRadius)
                    .fill(StepUpColors.elevated).ignoresSafeArea(edges: .bottom))
            }
        }
        .task(id: locating) {
            waitedTooLong = false
            if locating {
                try? await Task.sleep(for: .seconds(10))
                waitedTooLong = true
            }
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}

/// 커뮤니티 위 한 줄(안드로이드 `StoryFeedHead`) — 왼쪽 위치 · 범위(누르면 범위 시트), 오른쪽 "최신"
struct StoryFeedHead: View {
    let label: String
    var manual = false
    let range: StoryRange
    let onOpenRange: () -> Void
    var onOpenMap: (() -> Void)?

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onOpenRange) {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 20)).foregroundStyle(CrewV3.violet)
                    Text(label.isEmpty ? L(manual ? "story_range_from_region" : "story_range_from_me", L(range.labelKey)) : label)
                        .stepUpText(StepUpType.rowTitle.copy(size: 18, weight: .extraBold))
                        .foregroundStyle(StepUpColors.label)
                        .lineLimit(1)
                    if !label.isEmpty {
                        Text(L(range.labelKey)).stepUpText(StepUpType.rowSubtitle.copy(size: 15)).foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(StepUpColors.secondaryLabel)
                }
                .padding(.horizontal, 4)
                .frame(minHeight: 48)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            // 이야기 지도 — 예전 머리의 지도 원 버튼
            if let onOpenMap {
                Button(action: onOpenMap) {
                    Image(systemName: "map").font(.system(size: 19, weight: .medium)).foregroundStyle(StepUpColors.label)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(StepUpColors.fill))
                        .tvRim(Circle(), .control)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("community_map_title"))
                .accessibilityIdentifier("community-map")
                Spacer().frame(width: 4)
            }
            Text(L("tv3_latest"))
                .stepUpText(StepUpType.smallButton.copy(size: 15))
                .foregroundStyle(StepUpColors.segmentOn)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(Capsule().fill(StepUpColors.segmentThumb))
        }
        .padding(.top, 10)
        .padding(.bottom, 2)
    }
}

/// 이야기 카드(안드로이드 `StoryFeedCard`) — 글쓴이 줄 · 장소 지도(붙인 러닝이면 거리 · 시간 · 페이스 칩) · 글 · 반응
struct StoryFeedCard: View {
    let item: StoryItem
    let onOpen: () -> Void
    let onLike: () -> Void
    var onOpenPlace: (() -> Void)?

    var body: some View {
        let post = item.post
        let shape = RoundedRectangle(cornerRadius: 26)
        let name = post.isMine ? L("story_me") : (post.authorName.isEmpty ? L("story_runner") : post.authorName)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Circle().fill(faceColor((post.authorId ?? "").isEmpty ? name : post.authorId!))
                    .frame(width: 46, height: 46)
                    .overlay(Image(systemName: "person.fill").font(.system(size: 22)).foregroundStyle(.white))
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).stepUpText(StepUpType.rowTitle.copy(size: 17)).foregroundStyle(StepUpColors.label).lineLimit(1)
                    Text([item.place?.name, relativeTime(post.createdAtMs), post.isMine ? L("story_mine_tag") : nil]
                        .compactMap { $0 }.joined(separator: ", "))
                        .stepUpText(StepUpType.rowSubtitle.copy(size: 13.5)).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 14)
            let route = CourseRules.decode(post.runRoute ?? "")
            if route.count >= 2 || item.place != nil {
                ZStack(alignment: .bottomLeading) {
                    StoryMapThumb(place: item.place, route: route)
                    StoryRunChips(post: post).padding(.leading, 14).padding(.bottom, 24)
                }
                .frame(height: 204)
                .background(StepUpColors.mapBackground)
                .contentShape(Rectangle())
                .onTapGesture { (onOpenPlace ?? onOpen)() }
                .accessibilityLabel(L("story_blue_course_label"))
            } else {
                StoryRunChips(post: post, onCard: true).padding(.leading, 18).padding(.bottom, 4)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(post.title).stepUpText(StepUpType.body.copy(size: 17, weight: .semibold)).foregroundStyle(StepUpColors.label).lineLimit(2)
                let body = post.bodyText.hasPrefix("\n") ? String(post.bodyText.dropFirst()) : post.bodyText
                if let first = body.split(separator: "\n").first, !first.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(String(first)).stepUpText(StepUpType.body.copy(size: 15)).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(2)
                }
                StoryReactions(likes: post.likeCount, liked: post.isLiked, comments: post.comments, size: 16, onLike: onLike)
                    .padding(.bottom, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StepUpColors.card)
        .clipShape(shape)
        .tvRim(shape, .surface)
        .contentShape(shape)
        .onTapGesture(perform: onOpen)
        .accessibilityAddTraits(.isButton)
    }
}

/// 카드 안 지도 — 붙인 러닝의 경로, 없으면 장소 핀(MapTiler 밝은 타일)
private struct StoryMapThumb: View {
    let place: StoryPlace?
    let route: [GeoPoint]

    var body: some View {
        StepUpTileMap(
            focus: route.count >= 2 ? route : (place.map { [$0.point] } ?? []),
            content: TileMapContent(route: route.count >= 2 ? route : []),
            interactive: false
        )
        .overlay {
            // 장소 핀 — 지도 가운데(안드로이드 LocationOn 40, 파랑)
            if route.count < 2, place != nil {
                Image(systemName: "mappin.circle.fill").font(.system(size: 36)).foregroundStyle(StepUpColors.primary)
            }
        }
        .allowsHitTesting(false)
    }
}

/// 거리 · 시간 · 페이스 칩 — 서버 기록의 값 그대로
private struct StoryRunChips: View {
    let post: PostRow
    var onCard: Bool = false

    var body: some View {
        let meters = post.runDistanceM ?? 0
        let secs = post.runDurationS ?? 0
        let values: [String] = [
            meters > 0 ? String(format: "%.2fkm", Double(meters) / 1000) : nil,
            secs > 0 ? (secs >= 3600 ? String(format: "%d:%02d:%02d", secs / 3600, secs / 60 % 60, secs % 60)
                        : String(format: "%d:%02d", secs / 60, secs % 60)) : nil,
            meters > 0 && secs > 0 ? { let p = Int(Double(secs) / (Double(meters) / 1000)); return String(format: "%d'%02d\"", p / 60, p % 60) }() : nil,
        ].compactMap { $0 }
        if !values.isEmpty {
            HStack(spacing: 8) {
                ForEach(values, id: \.self) { value in
                    Text(value)
                        .stepUpText(StepUpType.numberRow.copy(size: 19))
                        .foregroundStyle(onCard ? StepUpColors.label : .white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(minHeight: 38)
                        .background(RoundedRectangle(cornerRadius: 12).fill(onCard ? StepUpColors.fill : tvHex(0xD91B2333)))
                }
            }
        }
    }
}

/// 좋아요 · 댓글 수(안드로이드 `StoryReactions`)
struct StoryReactions: View {
    let likes: Int
    let liked: Bool
    let comments: Int
    var size: CGFloat = 15
    var onLike: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            Button { onLike?() } label: {
                HStack(spacing: 6) {
                    Image(systemName: liked ? "heart.fill" : "heart").font(.system(size: size + 2))
                        .foregroundStyle(liked ? StepUpColors.live : StepUpColors.secondaryLabel)
                    Text("\(likes)").stepUpText(StepUpTextStyle.kr(size, .medium, -0.02)).foregroundStyle(StepUpColors.secondaryLabel)
                }
                .padding(.trailing, 10)
                .frame(minHeight: 48)
            }
            .buttonStyle(.plain)
            .disabled(onLike == nil)
            .accessibilityLabel(L(liked ? "story_unlike" : "story_like"))
            Spacer().frame(width: 14)
            Image(systemName: "bubble.left").font(.system(size: size + 2)).foregroundStyle(StepUpColors.secondaryLabel)
                .accessibilityLabel(L("story_comments_label"))
            Text("\(comments)").stepUpText(StepUpTextStyle.kr(size, .medium, -0.02)).foregroundStyle(StepUpColors.secondaryLabel)
                .padding(.leading, 6)
        }
    }
}

/// 빈 · 실패 안내(안드로이드 `StoryStateBlock`)
struct StoryStateBlock<Extra: View>: View {
    let systemImage: String
    let titleKey: String
    let bodyKey: String
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage).font(.system(size: 34)).foregroundStyle(StepUpColors.secondaryLabel).padding(.bottom, 6)
            Text(L(titleKey)).stepUpText(StepUpType.section.copy(size: 21, weight: .extraBold)).foregroundStyle(StepUpColors.label)
            Text(L(bodyKey)).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
            extra
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

extension StoryStateBlock where Extra == EmptyView {
    init(systemImage: String, titleKey: String, bodyKey: String) {
        self.init(systemImage: systemImage, titleKey: titleKey, bodyKey: bodyKey) { EmptyView() }
    }
}

/// 범위 변경 — 고르는 동안은 임시, "이 범위로 보기"를 눌러야 바뀐다(안드로이드 `StoryRangeSheet`)
struct StoryRangeSheet: View {
    let current: StoryRange
    var areaLabel = ""
    var onChangeRegion: () -> Void = {}
    let onApply: (StoryRange) -> Void
    @State private var picked: StoryRange?

    var body: some View {
        let chosen = picked ?? current
        VStack(alignment: .leading, spacing: 0) {
            Text(L("story_blue_range_title")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("story_blue_current_area")).stepUpText(StepUpTextStyle.kr(14, .medium, -0.02)).foregroundStyle(StepUpColors.secondaryLabel)
                    Text(areaLabel.isEmpty ? L("story_area_unknown") : areaLabel)
                        .stepUpText(StepUpTextStyle.kr(24, .extraBold, -0.02)).foregroundStyle(StepUpColors.label).lineLimit(1)
                }
                Spacer()
                Button(action: onChangeRegion) {
                    HStack(spacing: 2) {
                        Text(L("story_blue_change_area")).stepUpText(StepUpType.smallButton)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(StepUpColors.accentText)
                    .frame(minHeight: 48)
                }
            }
            .padding(.top, 10)
            .padding(.bottom, 10)
            Rectangle().fill(StepUpColors.separator).frame(height: 1)
            ForEach(StoryRange.allCases, id: \.self) { option in
                Button { picked = option } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L(option.labelKey)).stepUpText(StepUpTextStyle.kr(22, .extraBold, -0.02)).foregroundStyle(StepUpColors.label)
                            Text(L(option == current ? "story_blue_range_current" : option.hintKey))
                                .stepUpText(StepUpTextStyle.kr(15, .medium, -0.02)).foregroundStyle(StepUpColors.secondaryLabel)
                        }
                        Spacer()
                        Circle()
                            .fill(chosen == option ? StepUpColors.primary : .clear)
                            .overlay(Circle().stroke(chosen == option ? .clear : StepUpColors.secondaryLabel.opacity(0.8), lineWidth: 2))
                            .overlay(Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                                .opacity(chosen == option ? 1 : 0))
                            .frame(width: 28, height: 28)
                    }
                    .padding(.vertical, 8)
                    .frame(minHeight: 72)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen == option ? [.isSelected, .isButton] : .isButton)
                if option != StoryRange.allCases.last { Rectangle().fill(StepUpColors.separator).frame(height: 1) }
            }
            PrimaryButton(title: L("story_range_apply"), arrow: false) { onApply(chosen) }
                .padding(.top, 16)
        }
        .padding(24)
    }
}

/// "방금 · 5분 전 · 3시간 전 · 2일 전"(안드로이드 `relativeTime`)
func relativeTime(_ ms: Int64, now: Int64 = RunController.nowMs()) -> String {
    let diff = max(0, now - ms)
    let minutes = diff / 60_000, hours = minutes / 60, days = hours / 24
    if minutes < 1 { return L("time_just_now") }
    if hours < 1 { return L("time_minutes_ago", Int(minutes)) }
    if days < 1 { return L("time_hours_ago", Int(hours)) }
    return L("time_days_ago", Int(days))
}

/// 고른 지역 저장(안드로이드 `UserPrefs.storyRegion` — 이 폰에만)
enum StoryRegionStore {
    private static let key = "story_region"

    static func load() -> StoryPlace? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(StoryPlace.self, from: data)
    }

    static func save(_ place: StoryPlace?) {
        if let place, let data = try? JSONEncoder().encode(place) {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

/// 지역 직접 선택(안드로이드 `StoryRegionScreen`) — 동 · 구 이름으로 찾아 그 한가운데를 기준점으로. "내 위치로 보기"는 고른 지역을 푼다
struct StoryRegionScreen: View {
    let locator: StoryLocator
    let onChosen: (StoryPlace?) -> Void

    @State private var query = ""
    @State private var found: [StoryPlace]?
    @State private var offline = false
    @State private var searching = false
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(StepUpColors.secondaryLabel)
                TextField(L("story_region_hint"), text: $query).stepUpText(StepUpType.body)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.fill))
            .padding(.horizontal, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        if locator.allowed { onChosen(nil) } else { locator.ask() }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "location.fill").font(.system(size: 20))
                            Text(L("story_region_my_location")).stepUpText(StepUpTextStyle.kr(17, .bold, -0.02))
                        }
                        .foregroundStyle(StepUpColors.accentText)
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.card))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(StepUpColors.accentText, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 18)
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        EmptyView()
                    } else if searching || (found == nil && !offline) {
                        Text(L("story_place_searching")).stepUpText(StepUpTextStyle.kr(15, .medium, -0.02))
                            .foregroundStyle(StepUpColors.secondaryLabel).padding(.vertical, 12)
                    } else if offline {
                        StoryStateBlock(systemImage: "arrow.clockwise", titleKey: "story_place_offline_title", bodyKey: "story_error_body") {
                            PrimaryButton(title: L("story_retry"), arrow: false) { attempt += 1 }
                        }
                    } else if let found, found.isEmpty {
                        StoryStateBlock(systemImage: "magnifyingglass", titleKey: "story_region_empty_title", bodyKey: "story_blue_region_empty_body") {
                            Button(L("story_place_clear")) { query = "" }.foregroundStyle(StepUpColors.accentText).frame(minHeight: 48)
                        }
                    } else if let found {
                        Text(L("story_region_results")).stepUpText(StepUpTextStyle.kr(15, .medium, -0.02))
                            .foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 6).padding(.bottom, 4)
                        ForEach(found, id: \.key) { place in
                            Button { onChosen(place) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.name).stepUpText(StepUpTextStyle.kr(17, .semibold, -0.02)).foregroundStyle(StepUpColors.label)
                                    if !place.address.isEmpty {
                                        Text(place.address).stepUpText(StepUpTextStyle.kr(14, .medium, -0.02)).foregroundStyle(StepUpColors.secondaryLabel)
                                    }
                                }
                                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Rectangle().fill(StepUpColors.separator).frame(height: 1)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(L("story_region_title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onChange(of: locator.status) { _, _ in if locator.allowed { onChosen(nil) } }
        .task(id: "\(query)#\(attempt)") {
            found = nil
            offline = false
            guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            searching = true
            try? await Task.sleep(for: .milliseconds(350))
            if Task.isCancelled { return }
            let result = await PlaceSearch.regions(query, near: nil)
            searching = false
            if let result { found = result } else { offline = true }
        }
    }
}
