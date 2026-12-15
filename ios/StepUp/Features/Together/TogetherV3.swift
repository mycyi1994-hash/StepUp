import SwiftUI

// 함께 뛰기 리디자인(2026-12-01, docs/redesign/together-2026-12-01) — 안드로이드 `TogetherV3.kt` · `ChatListTab.kt` · `CrewV3Kit.kt` 를 한 줄씩 옮겼다.
// 크기(dp → pt) · 색 · 글꼴 · 문구 키를 그대로 둔다. 바꾸면 안드로이드와 함께.

// MARK: - 공통 부품

/// 테두리 종류(안드로이드 `RimKind`) — 카드 · 조작 · 파란 면
enum TVRim { case surface, control, primary }

extension View {
    /// 둘레 선(안드로이드 `Modifier.stepUpRim(shape, kind)`) — 선은 모양 안쪽에
    func tvRim<S: InsettableShape>(_ shape: S, _ kind: TVRim) -> some View {
        let color: Color
        let width: CGFloat
        switch kind {
        case .surface: color = StepUpColors.rim; width = StepUpMetrics.rimWidth
        case .control: color = StepUpColors.rimControl; width = StepUpMetrics.rimWidth
        case .primary: color = StepUpColors.rimPrimary; width = StepUpMetrics.photoRimWidth
        }
        return overlay(shape.inset(by: width / 2).stroke(color, lineWidth: width))
    }
}

extension StepUpTextStyle {
    /// `style.copy(fontSize = …, fontWeight = …)` 와 같다
    func copy(size: CGFloat? = nil, weight: StepUpFont.Weight? = nil) -> StepUpTextStyle {
        StepUpTextStyle(size: size ?? self.size, weight: weight ?? self.weight, trackingEm: trackingEm,
                        lineHeight: lineHeight, isNumber: isNumber, italic: italic)
    }
}

/// 자바 `String.hashCode` — 안드로이드와 같은 색을 고르려고
func javaHash(_ text: String) -> Int32 {
    var h: Int32 = 0
    for unit in text.utf16 { h = h &* 31 &+ Int32(unit) }
    return h
}

private func floorMod(_ value: Int32, _ count: Int) -> Int {
    let n = Int32(count)
    return Int(((value % n) + n) % n)
}

func tvHex(_ argb: UInt32) -> Color {
    Color(.sRGB, red: Double((argb >> 16) & 0xFF) / 255, green: Double((argb >> 8) & 0xFF) / 255,
          blue: Double(argb & 0xFF) / 255, opacity: Double((argb >> 24) & 0xFF) / 255)
}

/// 크루 보라 · 크루 색(안드로이드 `CrewV3`)
enum CrewV3 {
    static let violet = tvHex(0xFF7B5CFF)
    static let violetDeep = tvHex(0xFF5A3BE6)
    /// 크루 바탕 번호(서버 image_bg 0 ~ 3) → 크루 색. 크루 만들기에서 고르는 넷
    static let emblemColors: [UInt32] = [0xFF7B5CFF, 0xFF16B08A, 0xFFFF9F43, 0xFF2458E9]

    static func emblem(_ bg: Int) -> Color { tvHex(emblemColors[((bg % 4) + 4) % 4]) }
}

/// 사람 얼굴 대신 쓰는 색 동그라미(안드로이드 `faceColor`)
private let faceColors: [UInt32] = [0xFFCFE0FF, 0xFFFFDCC2, 0xFFCDEFD9, 0xFFE6D9FF, 0xFFFFEDB3, 0xFFFFD3DD]
func faceColor(_ key: String) -> Color { tvHex(faceColors[floorMod(javaHash(key), faceColors.count)]) }

/// 크루 상징 — 색 둥근 네모 위 첫 글자(안드로이드 `CrewEmblem`)
struct CrewEmblem: View {
    let monogram: String
    let color: Color
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26)
            .fill(color)
            .frame(width: size, height: size)
            .overlay(
                Text(String(monogram.prefix(1)))
                    .font(StepUpFont.sans(size * 0.42, .extraBold))
                    .foregroundStyle(.white)
            )
            .accessibilityHidden(true)
    }
}

/// 겹친 얼굴 동그라미 — 많아도 [max] 개까지(안드로이드 `FaceStack`)
struct FaceStack: View {
    let keys: [String]
    var size: CGFloat = 30
    var max: Int = 4
    var ring: Color = StepUpColors.card

    var body: some View {
        let shown = Array(keys.prefix(max))
        ZStack(alignment: .leading) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, key in
                Circle().fill(ring)
                    .frame(width: size, height: size)
                    .overlay(
                        Circle().fill(faceColor(key)).padding(2)
                            .overlay(Image(systemName: "person.fill").font(.system(size: size * 0.42)).foregroundStyle(.white))
                    )
                    .offset(x: size * 0.62 * CGFloat(index))
            }
        }
        .frame(width: shown.isEmpty ? 0 : size + size * 0.62 * CGFloat(shown.count - 1), height: size, alignment: .leading)
        .accessibilityHidden(true)
    }
}

/// 미확인 수 빨간 알약(안드로이드 `ChatCountBadge`)
struct ChatCountBadge: View {
    let count: Int
    var size: CGFloat = 26

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(StepUpFont.sans(size * 0.52, .bold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(minWidth: size, minHeight: size)
            .background(Capsule().fill(tvHex(0xFFF0443A)))
    }
}

/// 남은 시간 "07:42"(한 시간 안) — 넘으면 nil
func clockLeft(_ leftMs: Int64) -> String? {
    guard leftMs < 60 * 60_000 else { return nil }
    let sec = (Swift.max(0, leftMs) + 999) / 1000
    return String(format: "%02lld:%02lld", sec / 60, sec % 60)
}

/// 회색 원 버튼(52)
private struct HeaderCircle: View {
    let systemImage: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(StepUpColors.label)
                .frame(width: 52, height: 52)
                .background(Circle().fill(StepUpColors.fill))
                .tvRim(Circle(), .control)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - 머리 · 위 탭

/// 머리 — 큰 제목과 찾기 원. 찾는 중이면 그 자리에 찾기 칸과 닫기(안드로이드 `TogetherHeaderV3`)
struct TogetherHeaderV3: View {
    let searching: Bool
    @Binding var query: String
    let onSearch: () -> Void
    let onCloseSearch: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 0) {
            if !searching {
                Text(L("community_together"))
                    .stepUpText(StepUpType.largeTitle.copy(size: 30))
                    .foregroundStyle(StepUpColors.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                HeaderCircle(systemImage: "magnifyingglass", label: L("tv3_search"), action: onSearch)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 17)).foregroundStyle(StepUpColors.secondaryLabel)
                    TextField(L("tv3_search_hint"), text: $query)
                        .stepUpText(StepUpType.body)
                        .foregroundStyle(StepUpColors.label)
                        .submitLabel(.search)
                        .focused($focused)
                        .onChange(of: query) { _, value in
                            let clean = String(value.replacingOccurrences(of: "\n", with: " ").prefix(40))
                            if clean != value { query = clean }
                        }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.fill))
                .tvRim(RoundedRectangle(cornerRadius: 24), .control)
                .onAppear { focused = true }
                Spacer().frame(width: 8)
                HeaderCircle(systemImage: "xmark", label: L("tv3_search_close"), action: onCloseSearch)
            }
        }
        .padding(.leading, StepUpMetrics.titleGutter)
        .padding(.trailing, 14)
        .padding(.top, 8)
        .frame(minHeight: 64)
    }
}

/// 위 탭 넷 — 글자 탭(고른 탭은 굵게 · 아래 굵은 줄), 아래 화면 폭 구분선(안드로이드 `TogetherTabsV3`)
struct TogetherTabsV3: View {
    let selected: Int
    let onSelect: (Int) -> Void
    var chatUnread: Int = 0

    static let flash = 0, crew = 1, community = 2, chat = 3

    var body: some View {
        let items = [L("tv3_tab_flash"), L("tv3_tab_crew"), L("tv3_tab_community"), L("tv3_tab_chat")]
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 24) {
                    ForEach(items.indices, id: \.self) { index in
                        let on = index == selected
                        let badge = index == Self.chat && !on && chatUnread > 0 ? chatUnread : 0
                        Button { if !on { onSelect(index) } } label: {
                            HStack(alignment: .top, spacing: 3) {
                                Text(items[index])
                                    .stepUpText(StepUpType.section.copy(size: 19, weight: on ? .extraBold : .semibold))
                                    .foregroundStyle(on ? StepUpColors.label : StepUpColors.secondaryLabel)
                                    .lineLimit(1)
                                    .padding(.bottom, 11)
                                    .overlay(alignment: .bottom) {
                                        if on { Capsule().fill(StepUpColors.label).frame(height: 3) }
                                    }
                                if badge > 0 {
                                    ChatCountBadge(count: badge, size: 22).offset(y: -6).accessibilityHidden(true)
                                }
                            }
                            .frame(minHeight: 48, alignment: .bottom)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
                        .accessibilityValue(badge > 0 ? "\(badge)" : "")
                    }
                }
                .padding(.horizontal, StepUpMetrics.titleGutter)
            }
            Rectangle().fill(StepUpColors.separator).frame(height: 1)
        }
    }
}

// MARK: - 번개러닝 칸

/// 인원 수만 아는 방의 얼굴 열쇠 — 연 사람 이름부터
private func facesOf(_ post: PostRow) -> [String] {
    (0..<Swift.max(1, post.joinedN)).map { $0 == 0 ? post.authorName : "\(post.id)-\($0)" }
}

/// 번개러닝 칸(flash-01 · flash-04) — 파란 첫 카드 · 다른 방 목록 · 모든 번개러닝 · 아래 "번개러닝 열기"(안드로이드 `FlashRunsBody`)
struct FlashRunsBody: View {
    let flashes: [PostRow]
    let now: Int64
    let failed: Bool
    let loaded: Bool
    let onRetry: () -> Void
    let onEnter: (PostRow) -> Void
    let entering: Int64?
    let onAllFlashes: () -> Void
    let opening: Bool
    let onOpen: () -> Void
    @Binding var fullOf: String?

    var body: some View {
        let hero = flashes.first(where: { $0.meetAtMs > now }) ?? flashes.first
        let rest = flashes.filter { $0.id != hero?.id }
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 14) {
                        if failed && flashes.isEmpty {
                            RetryRow(titleKey: "board_load_failed", action: onRetry)
                        }
                        if let hero {
                            FlashHeroCard(post: hero, now: now, busy: entering == hero.id) { onEnter(hero) }
                        } else if loaded {
                            FlashEmptyCard()
                        }
                        if !rest.isEmpty {
                            FlashRoomList(rooms: rest, now: now, onEnter: onEnter)
                        }
                        Button(action: onAllFlashes) {
                            HStack(spacing: 0) {
                                Text(L("tv3_all_flashes"))
                                    .stepUpText(StepUpType.rowSubtitle.copy(size: 14))
                                    .foregroundStyle(StepUpColors.secondaryLabel)
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(StepUpColors.tertiaryLabel)
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .padding(.horizontal, 6)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, StepUpMetrics.gutter)
                    .padding(.top, 18)
                    .padding(.bottom, 12)
                }
                PrimaryButton(title: L("tv3_open_flash"), state: opening ? .loading : .idle, action: onOpen)
                    .padding(.horizontal, StepUpMetrics.gutter)
                    .padding(.top, 6)
                    .padding(.bottom, 12)
            }
            FlashFullToast(author: $fullOf).padding(.bottom, 86)
        }
    }
}

/// 파란 첫 카드 — 곧 출발 · 제목 · 남은 시간 · 얼굴 · 인원 · 흰 "들어가기"
private struct FlashHeroCard: View {
    let post: PostRow
    let now: Int64
    let busy: Bool
    let onEnter: () -> Void

    var body: some View {
        let left = post.meetAtMs - now
        let shape = RoundedRectangle(cornerRadius: 28)
        let ink = tvHex(0xFF1C3FAF)
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 120))
                    .foregroundStyle(Color.white.opacity(0.14))
                    .offset(x: 18, y: -6)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill").font(.system(size: 15)).foregroundStyle(tvHex(0xFFFFC83D))
                        Text(L(left > 0 ? "tv3_soon" : "tv3_started"))
                            .stepUpText(StepUpType.rowSubtitle.copy(size: 15, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.85))
                    }
                    Text(post.title)
                        .stepUpText(StepUpType.section.copy(size: 23))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.top, 6)
                    HStack(alignment: .bottom) {
                        HStack(alignment: .lastTextBaseline, spacing: 8) {
                            if left > 0 {
                                if let clock = clockLeft(left) {
                                    Text(clock).stepUpText(StepUpType.numberPoster.copy(size: 68)).foregroundStyle(.white).lineLimit(1)
                                    Text(L("tv3_to_go")).stepUpText(StepUpType.rowTitle.copy(size: 17))
                                        .foregroundStyle(Color.white.opacity(0.9)).lineLimit(1).fixedSize()
                                } else {
                                    Text(TogetherTime.startLine(meetAt: post.meetAtMs, now: now))
                                        .stepUpText(StepUpType.section.copy(size: 28)).foregroundStyle(.white).lineLimit(1)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 6) {
                            FaceStack(keys: facesOf(post), size: 34, ring: StepUpColors.primary)
                            Text(post.cap > 0 ? L("tv3_people_hero", post.joinedN, post.cap) : L("d26_room_count", post.joinedN, post.joinedN))
                                .stepUpText(StepUpType.rowTitle.copy(size: 16))
                                .foregroundStyle(Color.white.opacity(0.9))
                        }
                        .padding(.bottom, 6)
                    }
                    .padding(.top, 10)
                }
            }
            Button(action: onEnter) {
                HStack(spacing: 10) {
                    if busy {
                        ProgressView().tint(ink)
                    } else {
                        Text(L("tv3_enter")).stepUpText(StepUpType.button.copy(size: 18, weight: .extraBold)).foregroundStyle(ink)
                        Image(systemName: "arrow.right").font(.system(size: 18, weight: .bold)).foregroundStyle(ink)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Capsule().fill(Color.white))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .padding(.top, 18)
        }
        .padding(22)
        .background(
            shape.fill(StepUpColors.primary)
                .overlay(FlashStripes().clipShape(shape))
        )
        .clipShape(shape)
        .tvRim(shape, .primary)
    }
}

/// 파란 면의 옅은 빗금
private struct FlashStripes: View {
    var body: some View {
        Canvas { context, size in
            let gap: CGFloat = 34, width: CGFloat = 12
            var x = -size.height
            while x < size.width + size.height {
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height * 0.55, y: 0))
                context.stroke(path, with: .color(Color.white.opacity(0.06)), lineWidth: width)
                x += gap
            }
        }
        .accessibilityHidden(true)
    }
}

/// 스댕이 그림(밝게 · 어둡게)
struct PupTrackImage: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let image = BundleImage.named(scheme == .dark ? "home_pup_night" : "home_pup_track") {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            StepUpColors.card
        }
    }
}

/// 열린 번개러닝이 없을 때 — 스댕이 그림 위 한 줄(번개러닝 칸 · 모든 번개러닝 목록, 안드로이드 `FlashEmptyCard`)
struct FlashEmptyCard: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28)
        let dark = scheme == .dark
        ZStack(alignment: .top) {
            GeometryReader { geo in
                // 그림을 아래쪽(BiasAlignment 0, .25)에 맞춰 자른다
                PupTrackImage()
                    .frame(width: geo.size.width, height: geo.size.height * 1.5)
                    .offset(y: -geo.size.height * 0.3)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
            Text(L("tv3_flash_none"))
                .stepUpText(StepUpType.section.copy(size: 19))
                .foregroundStyle(dark ? .white : tvHex(0xFF10192C))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Capsule().fill(dark ? tvHex(0x99000000) : tvHex(0xCCFFFFFF)))
                .padding(.top, 22)
                .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 300)
        .background(StepUpColors.card)
        .clipShape(shape)
        .tvRim(shape, .surface)
    }
}

/// 다른 방 목록(흰 카드 안 줄)
private struct FlashRoomList: View {
    let rooms: [PostRow]
    let now: Int64
    let onEnter: (PostRow) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        VStack(spacing: 0) {
            ForEach(Array(rooms.enumerated()), id: \.element.id) { index, post in
                if index > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1).padding(.horizontal, 18) }
                FlashRoomRow(post: post, now: now) { onEnter(post) }
            }
        }
        .background(StepUpColors.card)
        .clipShape(shape)
        .tvRim(shape, .surface)
    }
}

private struct FlashRoomRow: View {
    let post: PostRow
    let now: Int64
    let onClick: () -> Void

    var body: some View {
        let minutes = Swift.max(0, (post.meetAtMs - now) / 60_000)
        Button(action: onClick) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    if post.meetAtMs <= now {
                        Text(L("tv3_started")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.accentText)
                    } else if minutes < 60 {
                        HStack(alignment: .lastTextBaseline, spacing: 2) {
                            Text("\(minutes)").stepUpText(StepUpType.numberRow.copy(size: 34)).foregroundStyle(StepUpColors.label)
                            Text(L("tv3_min_unit")).stepUpText(StepUpType.rowTitle.copy(size: 20, weight: .medium)).foregroundStyle(StepUpColors.label)
                        }
                        Text(L("tv3_to_go")).stepUpText(StepUpType.caption.copy(weight: .semibold)).foregroundStyle(StepUpColors.accentText)
                    } else {
                        Text(TogetherTime.startLine(meetAt: post.meetAtMs, now: now))
                            .stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label).lineLimit(2)
                    }
                }
                .frame(width: 86, alignment: .leading)
                Text(post.title)
                    .stepUpText(StepUpType.rowTitle.copy(size: 17))
                    .foregroundStyle(StepUpColors.label)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                VStack(alignment: .trailing, spacing: 6) {
                    FaceStack(keys: facesOf(post), size: 30)
                    Text(L("tv3_people", post.joinedN, Swift.max(post.cap, post.joinedN)))
                        .stepUpText(StepUpType.rowSubtitle.copy(size: 15))
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .frame(minHeight: 92)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 찬 방 알림(flash-04) — 아래에서 잠깐 떠 있다 사라진다
struct FlashFullToast: View {
    @Binding var author: String?

    var body: some View {
        if let name = author {
            HStack(spacing: 14) {
                Circle().fill(Color.white).frame(width: 38, height: 38)
                    .overlay(Circle().fill(faceColor(name)).padding(2)
                        .overlay(Image(systemName: "person.fill").font(.system(size: 16)).foregroundStyle(.white)))
                Text(L("tv3_flash_full", name))
                    .stepUpText(StepUpType.rowTitle.copy(weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: 520)
            .background(RoundedRectangle(cornerRadius: 22).fill(tvHex(0xFF1B2540)))
            .padding(.horizontal, StepUpMetrics.gutter)
            .transition(.opacity)
            .task(id: name) {
                try? await Task.sleep(for: .milliseconds(2_600))
                if author == name { withAnimation { author = nil } }
            }
        }
    }
}

// MARK: - 채팅 칸

/// 내 크루 대화 한 줄 — `crew_chat_rooms`
struct ChatRoomRow: Decodable, Equatable, Identifiable, Sendable {
    let crewId: String
    let name: String?
    let imageBg: Int?
    let memberCount: Int?
    let last: ChatMessageRow?
    let unread: Int?

    enum CodingKeys: String, CodingKey {
        case name, last, unread
        case crewId = "crew_id"
        case imageBg = "image_bg"
        case memberCount = "member_count"
    }

    var id: String { crewId }
    var title: String { name ?? "" }
}

/// 채팅 칸의 몸(안드로이드 `ChatListBody`) — 방 목록 · 가입한 크루가 없을 때
struct ChatListBody: View {
    let rooms: [ChatRoomRow]?
    let failed: Bool
    let query: String
    let onOpenRoom: (String) -> Void
    let onFindCrews: () -> Void
    let onRetry: () -> Void

    var body: some View {
        if let rooms {
            if rooms.isEmpty {
                ChatNoCrew(onFind: onFindCrews)
            } else {
                let shown = query.isEmpty ? rooms : rooms.filter { $0.title.localizedCaseInsensitiveContains(query) }
                let shape = RoundedRectangle(cornerRadius: 26)
                ScrollView {
                    if !shown.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(Array(shown.enumerated()), id: \.element.id) { index, room in
                                if index > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1).padding(.horizontal, 18) }
                                ChatListRow(room: room) { onOpenRoom(room.crewId) }
                            }
                        }
                        .background(StepUpColors.card)
                        .clipShape(shape)
                        .tvRim(shape, .surface)
                        .padding(.horizontal, StepUpMetrics.gutter)
                        .padding(.top, 16)
                        .padding(.bottom, 40)
                    }
                }
            }
        } else if failed {
            VStack(spacing: 10) {
                Text(L("chat_list_error")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
                Text(L("chat_error_body")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
                Button(L("chat_error_retry"), action: onRetry).stepUpText(StepUpType.smallButton)
            }
            .multilineTextAlignment(.center)
            .padding(.top, 72)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: 16) {
                        RoundedRectangle(cornerRadius: 16).fill(StepUpColors.fill).frame(width: 62, height: 62)
                        VStack(alignment: .leading, spacing: 10) {
                            RoundedRectangle(cornerRadius: 6).fill(StepUpColors.fill).frame(width: 120, height: 18)
                            RoundedRectangle(cornerRadius: 6).fill(StepUpColors.fill).frame(height: 14)
                        }
                    }
                    .padding(.vertical, 14)
                }
            }
            .padding(.horizontal, StepUpMetrics.titleGutter)
            .padding(.vertical, 18)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

private struct ChatListRow: View {
    let room: ChatRoomRow
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                CrewEmblem(monogram: room.title, color: CrewV3.emblem(CrewMakeRules.bg(room.imageBg, id: room.crewId)), size: 62)
                VStack(alignment: .leading, spacing: 6) {
                    Text(room.title).stepUpText(StepUpType.rowTitle.copy(size: 18, weight: .extraBold))
                        .foregroundStyle(StepUpColors.label).lineLimit(1)
                    Text(ChatRules.preview(room.last)).stepUpText(StepUpType.rowSubtitle.copy(size: 15))
                        .foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 16)
                VStack(alignment: .trailing, spacing: 8) {
                    Text(room.last.map { ChatRules.listTime($0.createdMs) } ?? L("chat_list_new"))
                        .stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.tertiaryLabel).lineLimit(1)
                    if let unread = room.unread, unread > 0 { ChatCountBadge(count: unread) }
                }
                .padding(.leading, 10)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(minHeight: 96)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 가입한 크루가 없다 — 스댕이 그림 · 한 줄 · "크루 찾기"
private struct ChatNoCrew: View {
    let onFind: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    PupTrackImage()
                        .frame(width: 150, height: 150)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(StepUpColors.card, lineWidth: 5))
                    Text(L("chat_none_title")).stepUpText(StepUpType.section.copy(size: 22, weight: .extraBold))
                        .foregroundStyle(StepUpColors.label).padding(.top, 26).accessibilityAddTraits(.isHeader)
                    Text(L("chat_none_body")).stepUpText(StepUpType.body)
                        .foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 8)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, StepUpMetrics.titleGutter)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
            }
            PrimaryButton(title: L("chat_none_find"), action: onFind)
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.bottom, 12)
        }
    }
}
