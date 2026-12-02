import SwiftUI

// 장소 고르기 — 안드로이드 `StoryPlacePicker.kt`(장소 선택 · 장소 쉽게 고르기 시트 · 지도에서 고르기 · 확인).

/// 장소 선택을 어디서 열었는가
enum StoryPickMode: String {
    case standard = "DEFAULT", nearby = "NEARBY", course = "COURSE", recent = "RECENT", search = "SEARCH"

    var source: StoryPlaceSource? {
        switch self {
        case .standard: return nil
        case .nearby: return .nearby
        case .course: return .course
        case .recent: return .recent
        case .search: return .search
        }
    }
}

/// 장소와 기준점에서의 거리(목록 한 줄)
struct StoryPlaceAt {
    let place: StoryPlace
    let meters: Double?

    init(_ pair: (StoryPlace, Double?)) {
        place = pair.0
        meters = pair.1
    }
}

/// 기준점 · 핀 · 코스가 모두 없을 때 지도를 여는 자리(서울 시청) — 거리를 재는 데 쓰지 않는다
private let storyDefaultMapCenter = GeoPoint(lat: 37.5663, lng: 126.9779)

/// 다른 사람의 글에 붙은 장소 중 기준점 가까운 곳(3km 안 · 여덟) — 기준점을 모르면 최근 글의 장소 순
func storyNearbyPlaces(_ posts: [PostRow], origin: StoryOrigin?, limit: Int = 8) -> [(StoryPlace, Double?)] {
    var seen = Set<String>()
    let places = posts.filter(\.isStory).sorted { $0.createdAtMs > $1.createdAtMs }.compactMap(\.storyPlace)
        .filter { seen.insert($0.key).inserted }
    let withDistance: [(StoryPlace, Double?)] = places.map { place in (place, origin.map { haversineMeters($0.point, place.point) }) }
    guard origin != nil else { return Array(withDistance.prefix(limit)) }
    return Array(withDistance.filter { ($0.1 ?? 0) <= 3_000 }.sorted { ($0.1 ?? 0) < ($1.1 ?? 0) }.prefix(limit))
}

/// 붙인 코스 둘레의 장소 — 코스의 처음 · 가운데 · 끝 자리 이름 + 그 곁(400m)의 글 장소. 찾는 동안 nil
@MainActor
@Observable
final class StoryCoursePlaces {
    private(set) var found: [StoryPlace]?
    @ObservationIgnored private var routeKey = ""

    func load(_ course: [GeoPoint]) async {
        let key = course.map { "\($0.lat),\($0.lng)" }.joined(separator: ";")
        guard key != routeKey else { return }
        routeKey = key
        found = nil
        var probes: [GeoPoint] = []
        for point in [course.first, course.isEmpty ? nil : course[course.count / 2], course.last].compactMap({ $0 }) where !probes.contains(point) {
            probes.append(point)
        }
        var named: [StoryPlace] = []
        for probe in probes { if let place = await PlaceSearch.nameAt(probe) { named.append(place) } }
        found = named
    }

    func rows(_ course: [GeoPoint], posts: [PostRow]) -> [(StoryPlace, Double?)]? {
        guard let found else { return nil }
        let near = posts.filter(\.isStory).compactMap(\.storyPlace)
            .filter { place in course.contains { haversineMeters($0, place.point) <= 400 } }
        var names = Set<String>()
        return (found + near).filter { names.insert($0.name).inserted }.map { ($0, nil) }
    }
}

/// 장소 선택(안드로이드 `StoryPlacePicker`) — 이름 검색 · 가까운(코스 주변 · 최근) 장소 · 지도에서 고르기
struct StoryPlacePicker: View {
    let origin: StoryOrigin?
    let posts: [PostRow]
    let mode: StoryPickMode
    var course: [GeoPoint] = []
    var recent: [StoryPlace] = []
    let onBack: () -> Void
    let onPick: (StoryPlace) -> Void
    let onPickOnMap: () -> Void
    var onQuick: ((StoryPickMode) -> Void)?

    @State private var query = ""
    @State private var found: [StoryPlace]?
    @State private var offline = false
    @State private var searching = false
    @State private var attempt = 0
    @State private var coursePlaces = StoryCoursePlaces()

    var body: some View {
        VStack(spacing: 0) {
            StoryHeader(title: L("story_place_picker_title"), onBack: onBack)
            StorySearchField(text: $query, placeholder: L("story_place_search_hint"), autoFocus: mode == .search)
                .padding(.horizontal, storyComposeGutter)
            if let onQuick { quickRow(onQuick) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    results
                    Text(L("story_blue_place_pick_note")).runText(15, .medium).foregroundStyle(RunTone.label).padding(.top, 12)
                    Button(action: onPickOnMap) {
                        HStack(spacing: 10) {
                            Image(systemName: "map").font(.system(size: 19)).foregroundStyle(RunTone.cobaltText)
                            Text(L("story_blue_pick_on_map")).runText(16, .bold).foregroundStyle(RunTone.cobaltText)
                        }
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                    .accessibilityIdentifier("story-place-on-map")
                }
                .padding(.horizontal, storyComposeGutter)
                .padding(.top, 18)
                .padding(.bottom, 24)
            }
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("story-place-picker")
        .task(id: "\(query)#\(attempt)") { await search() }
        .task { if mode == .course { await coursePlaces.load(course) } }
    }

    private func quickRow(_ onQuick: @escaping (StoryPickMode) -> Void) -> some View {
        let sources: [StoryPlaceSource] = recent.isEmpty ? [.nearby] : [.nearby, .recent]
        return HStack(spacing: 10) {
            ForEach(sources, id: \.self) { source in
                let (label, icon) = storyPlaceSourceLabel(source)
                let shape = RoundedRectangle(cornerRadius: 14)
                Button { onQuick(source == .nearby ? .nearby : .recent) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: icon).font(.system(size: 20)).foregroundStyle(RunTone.cobaltText)
                        Text(label).runText(16, .bold).foregroundStyle(RunTone.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(RunTone.label)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 56)
                    .background(shape.fill(RunTone.panel))
                    .overlay(shape.stroke(RunTone.panelEdge, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, storyComposeGutter)
        .padding(.top, 12)
    }

    private var nearby: [(StoryPlace, Double?)] {
        switch mode {
        case .course: return coursePlaces.rows(course, posts: posts) ?? []
        case .recent: return recent.map { place in (place, origin.map { haversineMeters($0.point, place.point) }) }
        default: return storyNearbyPlaces(posts, origin: origin)
        }
    }

    @ViewBuilder private var results: some View {
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            let heading = mode == .course ? "story_place_course_heading" : (mode == .recent ? "story_place_recent_heading" : "story_place_nearby")
            Text(L(heading)).runText(15, .medium).foregroundStyle(RunTone.label).padding(.bottom, 4)
            if mode == .course && coursePlaces.found == nil {
                Text(L("story_place_course_finding")).runText(15, .medium).foregroundStyle(RunTone.label).padding(.vertical, 10)
            } else if nearby.isEmpty {
                Text(L(mode == .course ? "story_place_course_empty" : "story_place_nearby_empty")).runText(15, .medium, height: 1.5)
                    .foregroundStyle(RunTone.label).padding(.vertical, 10)
            }
            ForEach(nearby.map(StoryPlaceAt.init), id: \.place.key) { row in
                let place = row.place, meters = row.meters
                StoryPlaceRow(place: place, distance: storyDistance(meters)) { onPick(place) }
                StoryDivider()
            }
        } else if searching || (found == nil && !offline) {
            HStack(spacing: 10) {
                ProgressView()
                Text(L("story_place_searching")).runText(15, .medium).foregroundStyle(RunTone.label)
            }
            .padding(.vertical, 14)
        } else if offline {
            StoryStateBlock(systemImage: "arrow.clockwise", titleKey: "story_place_offline_title", bodyKey: "story_error_body") {
                StoryButton(title: L("story_retry")) { attempt += 1 }
            }
        } else if let found, found.isEmpty {
            Text(L("story_region_results")).runText(15, .medium).foregroundStyle(RunTone.label)
            StoryStateBlock(systemImage: "magnifyingglass", titleKey: "story_blue_place_empty_title", bodyKey: "story_blue_place_empty_body") {
                StoryTextButton(title: L("story_place_clear"), color: RunTone.cobaltText) { query = "" }
            }
        } else if let found {
            Text(L("story_region_results")).runText(15, .medium).foregroundStyle(RunTone.label).padding(.bottom, 4)
            ForEach(found, id: \.key) { place in
                StoryPlaceRow(place: place, distance: storyDistance(origin.map { haversineMeters($0.point, place.point) })) { onPick(place) }
                StoryDivider()
            }
        }
    }

    private func search() async {
        found = nil
        offline = false
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        searching = true
        try? await Task.sleep(for: .milliseconds(350))
        if Task.isCancelled { return }
        let result = await PlaceSearch.search(query, near: origin?.point)
        searching = false
        if let result {
            var seen = Set<String>()
            found = result.filter { seen.insert($0.key).inserted }
        } else {
            offline = true
        }
    }
}

/// 장소 쉽게 고르기 시트(안드로이드 `StoryQuickPlaceSheet`) — 코스 주변 · 내 주변 · 최근 장소, 한 번 누르면 바로 정해진다
struct StoryQuickPlaceSheet: View {
    let mode: StoryPickMode
    let sources: [StoryPlaceSource]
    let origin: StoryOrigin?
    let locating: Bool
    let posts: [PostRow]
    let course: [GeoPoint]
    let recent: [StoryPlace]
    let current: StoryPlace?
    let onMode: (StoryPickMode) -> Void
    let onPick: (StoryPlace) -> Void
    let onSearch: () -> Void
    let onMap: () -> Void
    let onDismiss: () -> Void
    @State private var coursePlaces = StoryCoursePlaces()

    private var rows: [(StoryPlace, Double?)]? {
        switch mode {
        case .course: return coursePlaces.rows(course, posts: posts)
        case .recent: return recent.map { place in (place, origin.map { haversineMeters($0.point, place.point) }) }
        default: return origin == nil && locating ? nil : storyNearbyPlaces(posts, origin: origin)
        }
    }

    var body: some View {
        StorySheet(title: L("story_blue_quick_title"), onDismiss: onDismiss) {
            Text(L("story_blue_quick_body")).runText(16, .medium).foregroundStyle(RunTone.label)
            HStack(spacing: 10) {
                ForEach(sources.filter { $0 != .search }, id: \.self) { source in
                    let (label, icon) = storyPlaceSourceLabel(source)
                    StoryComposeChip(title: label, selected: mode.source == source, systemImage: icon) {
                        onMode(source == .course ? .course : (source == .recent ? .recent : .nearby))
                    }
                }
            }
            .padding(.top, 14)
            ScrollView {
                VStack(spacing: 10) {
                    if let rows {
                        if rows.isEmpty {
                            Text(L(mode == .course ? "story_place_course_empty" : "story_place_nearby_empty")).runText(15, .medium, height: 1.5)
                                .foregroundStyle(RunTone.label).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                        }
                        ForEach(rows.map(StoryPlaceAt.init), id: \.place.key) { row in
                            let place = row.place, meters = row.meters
                            StoryPlaceCardRow(place: place, distance: storyDistance(meters), chosen: current?.key == place.key) { onPick(place) }
                        }
                    } else {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(L(mode == .course ? "story_place_course_finding" : "story_blue_locating_title"))
                                .runText(15, .medium).foregroundStyle(RunTone.label)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 14)
                    }
                }
            }
            .frame(maxHeight: 300)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            StoryButton(title: L("story_noloc_search"), action: onSearch).padding(.top, 16)
            StoryButton(title: L("story_blue_pick_on_map"), style: .secondary, action: onMap).padding(.top, 10)
        }
        .task(id: mode) { if mode == .course { await coursePlaces.load(course) } }
    }
}

/// 지도에서 장소 직접 고르기 · 확인(안드로이드 `StoryPlaceConfirm`)
struct StoryPlaceConfirm: View {
    let initial: StoryPlace?
    let pickOnMap: Bool
    let origin: StoryOrigin?
    let posts: [PostRow]
    var hint: [GeoPoint] = []
    let onBack: () -> Void
    let onChoose: (StoryPlace) -> Void

    @State private var candidate: StoryPlace?
    @State private var tapped: GeoPoint?
    @State private var lookingUp = false
    @State private var lookupFailed = false

    var body: some View {
        let chosen = candidate ?? (tapped == nil && !lookupFailed ? initial : nil)
        let nearby = storyNearbyPlaces(posts, origin: origin)
        var pins = nearby.map { StoryPin(place: $0.0, count: 0, meters: $0.1) }
        if let chosen, !pickOnMap, !pins.contains(where: { $0.place.key == chosen.key }) {
            pins.append(StoryPin(place: chosen, count: 0, meters: origin.map { haversineMeters($0.point, chosen.point) }))
        }
        let extra: [GeoPoint] = (pickOnMap ? [] : [initial?.point].compactMap { $0 })
            + (origin == nil && pins.isEmpty ? (hint.isEmpty ? [storyDefaultMapCenter] : hint) : [])
        return VStack(spacing: 0) {
            StoryHeader(title: L("story_blue_place_confirm_title"), onBack: onBack)
            StoryPinsMap(pins: pins, origin: origin?.point,
                         originLabel: L(origin?.manual == true ? "story_origin_region" : "story_origin_me"),
                         selectedKey: chosen?.key, interactive: true, extraFocus: extra,
                         picked: pickOnMap ? (chosen?.point ?? tapped) : nil,
                         onPin: { pin in candidate = pin.place; lookupFailed = false },
                         onTapMap: pickOnMap ? { point in Task { await lookUp(point) } } : nil)
                .background(RunTone.inset)
                .frame(maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 0) {
                if let chosen {
                    Text(chosen.name).runText(28, .extraBold).foregroundStyle(RunTone.text).lineLimit(2)
                    if !chosen.address.isEmpty { Text(chosen.address).runText(16, .medium).foregroundStyle(RunTone.label) }
                    let away = storyDistanceFrom(origin, chosen.point)
                    if !away.isEmpty { Text(away).runText(15, .medium).foregroundStyle(RunTone.label) }
                    Text(L("story_blue_place_confirm_note")).runText(15, .medium).foregroundStyle(RunTone.label).padding(.top, 12)
                } else {
                    Text(L(lookingUp ? "story_place_looking_up" : (lookupFailed ? "story_place_lookup_failed" : "story_place_tap_map")))
                        .runText(17, .semibold, height: 1.5).foregroundStyle(RunTone.text)
                }
                StoryButton(title: L("story_place_choose"), enabled: chosen != nil && !lookingUp, busy: lookingUp) {
                    if let chosen { onChoose(chosen) }
                }
                .padding(.top, 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, storyComposeGutter)
            .padding(.top, 18)
            .padding(.bottom, 12)
        }
        .background(RunTone.screen.ignoresSafeArea())
    }

    private func lookUp(_ point: GeoPoint) async {
        tapped = point
        candidate = nil
        lookingUp = true
        lookupFailed = false
        let named = await PlaceSearch.nameAt(point)
        lookingUp = false
        if let named { candidate = named } else { lookupFailed = true }
    }
}
