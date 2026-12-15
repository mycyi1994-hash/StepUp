import SwiftUI

/// 주변 지도(안드로이드 `StoryMapScreen`) — 위 실제 지도(높이 196 이하), 아래 목록과 같은 글 행.
/// 핀(또는 글의 장소 썸네일)을 누르면 그 장소의 글로 바로 걸러지고 "전체 장소"가 그 필터만 푼다.
struct StoryMapView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let onOpenPost: (Int64) -> Void

    @State private var locator = StoryLocator()
    @State private var selected: StoryPlace?
    @State private var seeded = false

    var body: some View {
        let store = StoriesStore.shared
        let owner = app.together.server.currentUserID ?? ""
        let origin = currentOrigin
        let hidden = store.hidden(owner)
        let area = StoryList.state(feed.posts, hidden: hidden, from: origin?.point, range: store.range, filter: nil)
        StoryMapContent(origin: origin, area: area, range: store.range, selected: selected,
                        placeItems: selected.map { placeItems($0, hidden: hidden, origin: origin) } ?? [],
                        onBack: { dismiss() }, onSelect: { selected = $0 }, onOpenPost: onOpenPost,
                        onLike: { post in Task { await feed.setLike(post, liked: !post.isLiked) } })
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                locator.start()
                if !seeded { seeded = true; selected = StoryMapSeed.take() }
            }
    }

    private var currentOrigin: StoryOrigin? {
        if let region = StoryRegionStore.load() { return StoryOrigin(point: region.point, label: region.name, manual: true) }
        if locator.allowed, let here = locator.here { return StoryOrigin(point: here, label: "", manual: false) }
        return nil
    }

    /// 한 장소의 글 — 범위 밖 장소여도(안드로이드 `postsAt`)
    private func placeItems(_ place: StoryPlace, hidden: Set<Int64>, origin: StoryOrigin?) -> [StoryItem] {
        feed.posts.filter { $0.isStory && !hidden.contains($0.id) && $0.storyPlace?.key == place.key }
            .sorted { $0.createdAtMs > $1.createdAtMs }
            .map { StoryItem(post: $0, place: $0.storyPlace, meters: origin.map { haversineMeters($0.point, place.point) }) }
    }
}

/// 지도 화면 그림(서버 없이)
struct StoryMapContent: View {
    let origin: StoryOrigin?
    let area: StoryListState
    let range: StoryRange
    let selected: StoryPlace?
    let placeItems: [StoryItem]
    var onBack: () -> Void = {}
    var onSelect: (StoryPlace?) -> Void = { _ in }
    var onOpenPost: (Int64) -> Void = { _ in }
    var onLike: (PostRow) -> Void = { _ in }
    @State private var zoom = 0
    @State private var recenter = 0
    @State private var moved = false

    var body: some View {
        let items = selected != nil ? placeItems : area.nearby
        var pins = area.pins
        if let selected, !pins.contains(where: { $0.place.key == selected.key }) {
            pins.append(StoryPin(place: selected, count: placeItems.count, meters: nil))
        }
        return GeometryReader { proxy in
            VStack(spacing: 0) {
                StoryHeader(title: L("story_blue_map_title"), onBack: onBack)
                StoryPinsMap(pins: pins, origin: origin?.point,
                             originLabel: L(origin?.manual == true ? "story_origin_region" : "story_origin_me"),
                             selectedKey: selected?.key, interactive: true, rangeMeters: range.meters,
                             onPin: { onSelect($0.place) }, zoom: zoom, recenter: recenter, onMoved: { moved = true })
                    .overlay(alignment: .topTrailing) {
                        VStack(spacing: 6) {
                            StoryZoomButton(systemImage: "plus", label: L("rec_zoom_in")) { zoom += 1; moved = true }
                            StoryZoomButton(systemImage: "minus", label: L("rec_zoom_out")) { zoom -= 1; moved = true }
                        }
                        .padding(10)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        // 지도를 옮겨 놓은 뒤에만 — 처음 맞춘 자리로
                        if moved {
                            StoryZoomButton(systemImage: "location", label: L("rec_map_recenter")) { recenter += 1; zoom = 0; moved = false }
                                .padding(10)
                        }
                    }
                    .frame(height: min(196, proxy.size.height * 0.26))
                    .background(RunTone.inset)
                    .overlay(alignment: .bottom) { StoryDivider() }
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            title.id("title")
                            if items.isEmpty {
                                Text(L(selected != nil ? "story_place_no_posts" : "story_map_empty")).runText(16, .medium)
                                    .foregroundStyle(RunTone.label).padding(.vertical, 24)
                            }
                            ForEach(items) { item in
                                StoryRow(item: item, onOpen: { onOpenPost(item.post.id) },
                                         onOpenPlace: item.place.map { place in { onSelect(place) } },
                                         onLike: { onLike(item.post) })
                                StoryDivider()
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 18)
                        .padding(.bottom, 24)
                    }
                    .onChange(of: selected?.key) { _, _ in reader.scrollTo("title", anchor: .top) }
                }
            }
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("story-map")
    }

    @ViewBuilder private var title: some View {
        HStack {
            if let selected {
                Text(L("story_blue_place_posts", selected.name, placeItems.count)).runText(23, .extraBold).foregroundStyle(RunTone.text)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                StoryLink(title: L("story_all_places"), chevron: false) { onSelect(nil) }
            } else {
                Text(L("story_blue_nearby_title")).runText(23, .extraBold).foregroundStyle(RunTone.text)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            }
        }
        .frame(minHeight: 48)
        let sub = subtitle
        if !sub.isEmpty { Text(sub).runText(16, .medium).foregroundStyle(RunTone.label) }
        Spacer().frame(height: 6)
    }

    private var subtitle: String {
        if let selected { return storyDistanceFrom(origin, selected.point) }
        guard let origin else { return "" }
        let area = origin.label.isEmpty ? L("story_area_unknown") : L("story_area_around", origin.label)
        let basis = L(origin.manual ? "story_range_from_region" : "story_range_from_me", L(range.labelKey))
        return [area, basis].joined(separator: ", ")
    }
}

/// 목록 한 줄(안드로이드 `StoryRow`) — 글쓴이 · 시간 · 장소, 제목, 본문 한 줄, 반응, 오른쪽 장소 · 코스 썸네일(72)
struct StoryRow: View {
    let item: StoryItem
    let onOpen: () -> Void
    let onOpenPlace: (() -> Void)?
    var onLike: (() -> Void)?

    var body: some View {
        let post = item.post
        let body = StoryText.bodyForDisplay(post.bodyText)
        let run = post.storyRun
        let second: String = !body.isEmpty
            ? (body.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? "")
            : (run != nil ? (item.place?.name ?? "") : "")
        let meta = [relativeTime(post.createdAtMs), item.place?.name, post.isMine ? L("story_mine_tag") : nil].compactMap { $0 }.joined(separator: ", ")
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(storyAuthor(post)).runText(13, .bold).foregroundStyle(RunTone.text).lineLimit(1)
                    Text(meta).runText(13).foregroundStyle(RunTone.label).lineLimit(1)
                }
                Text(post.title).runText(18, .extraBold, height: 1.3).foregroundStyle(RunTone.text).lineLimit(2).padding(.top, 6)
                if !second.isEmpty { Text(second).runText(14.5).foregroundStyle(RunTone.label).lineLimit(1).padding(.top, 3) }
                StoryReactions(likes: post.likeCount, liked: post.isLiked, comments: post.comments, size: 14, onLike: onLike)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            if let run, run.hasRoute {
                StoryCourseThumb(route: run.route, km: StoryComposeRules.km(run.distanceMeters))
                    .frame(width: 72, height: 72)
                    .onTapGesture(perform: onOpen)
            } else if let place = item.place {
                StoryPlaceThumbLabeled(place: place, distance: storyDistance(item.meters))
                    .frame(width: 72, height: 72)
                    .onTapGesture { (onOpenPlace ?? onOpen)() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

/// 글의 코스 썸네일 — 경로 위 "달린 코스 · 2.10km"
private struct StoryCourseThumb: View {
    let route: [GeoPoint]
    let km: String

    var body: some View {
        StoryRouteThumb(route: route)
            .overlay {
                LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: RunTone.screen.opacity(0.85), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("story_blue_course_label")).runText(12, .semibold, height: 1.2).foregroundStyle(RunTone.text).lineLimit(1)
                    Text("\(km)km").runText(17, .extraBold, height: 1.2).foregroundStyle(RunTone.text).lineLimit(1)
                }
                .padding(.leading, 10).padding(.bottom, 13).padding(.trailing, 8)
            }
    }
}

/// 장소 썸네일 — 핀 · 이름 · 거리(안드로이드 `StoryPlaceThumb`)
private struct StoryPlaceThumbLabeled: View {
    let place: StoryPlace
    let distance: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        StoryPlaceThumb(place: place, showPin: false)
            .overlay { RunTone.screen.opacity(scheme == .dark ? 0.30 : 0.12).clipShape(RoundedRectangle(cornerRadius: 12)) }
            .overlay {
                VStack(spacing: 2) {
                    Image(systemName: "mappin.circle.fill").font(.system(size: 20)).foregroundStyle(RunTone.cobaltText)
                    Text(place.name).runText(11.5, .semibold, height: 1.15).foregroundStyle(RunTone.text).lineLimit(1)
                    if !distance.isEmpty { Text(distance).runText(16, .extraBold, height: 1.15).foregroundStyle(RunTone.text).lineLimit(1) }
                }
                .padding(.horizontal, 6).padding(.top, 3).padding(.bottom, 13)
            }
    }
}

/// 목록 → 지도로 넘어갈 때 먼저 고를 장소 — 한 번 읽으면 비운다(안드로이드 `StoryMapSeed`)
@MainActor
enum StoryMapSeed {
    static var place: StoryPlace?

    static func take() -> StoryPlace? {
        defer { place = nil }
        return place
    }
}

/// 지도 확대 · 축소 원 버튼(안드로이드 `StepUpMap` 의 확대 · 축소)
private struct StoryZoomButton: View {
    let systemImage: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage).font(.system(size: 20, weight: .semibold)).foregroundStyle(RunTone.cobalt)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Color.white.opacity(0.94)))
                .overlay(Circle().stroke(RunTone.cobalt.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
