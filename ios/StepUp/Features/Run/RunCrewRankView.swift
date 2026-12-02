import SwiftUI

/// 크루 순위(안드로이드 `CrewRankScreen` · 2026-12-01 시안 ranking-01) — 러닝 시작의 "크루 순위".
/// 위 트랙 장면에서 이번 주 크루들이 달린 거리만큼 트랙 위에 선다(우리 크루는 크게 · 보라). "이번 주"와 우리 크루 순위 · 바로 앞 크루까지 남은 거리,
/// 아래 순위 목록(우리 크루는 보라 테두리). 값은 서버 weekly_crew_board 그대로 — 순위를 다시 세지 않는다.
struct RunCrewRankView: View {
    @Environment(AppModel.self) private var model
    let onBack: () -> Void
    var onPersonal: (() -> Void)? = nil

    @State private var state: CrewRankLoad = .loading
    @State private var top = CrewRankAPI.page
    @State private var loadingMore = false

    var body: some View {
        CrewRankContent(
            state: state, loadingMore: loadingMore, onBack: onBack, onPersonal: onPersonal,
            onRetry: { Task { await load() } },
            onMore: { Task { await more() } }
        )
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
    }

    private func load() async {
        if case .ready = state {} else { state = .loading }
        state = await CrewRankAPI(service: model.service).crews(top: top)
    }

    private func more() async {
        guard !loadingMore else { return }
        loadingMore = true
        let next = min(top + CrewRankAPI.page, CrewRankAPI.maxTop)
        let answer = await CrewRankAPI(service: model.service).crews(top: next)
        if case .ready = answer { top = next; state = answer }
        loadingMore = false
    }
}

/// 순위 한 줄(안드로이드 `LeaderEntry` 의 크루 몫)
struct CrewRankEntry: Equatable, Identifiable {
    var id: String
    var name: String
    var mark: String
    var rank: Int?
    var km: Double
    var isMe: Bool
    var tint: Int
    var previousRank: Int? = nil
    var participants: Int? = nil
}

struct CrewRankBoard: Equatable {
    var weekStart: Date? = nil
    var weekEnd: Date? = nil
    var total: Int
    var top: [CrewRankEntry]
    var mine: CrewRankEntry?
    var nearby: [CrewRankEntry]

    /// 목록 — 상위 크루, 우리 크루가 그 밖이면 끝에 한 줄
    var rows: [CrewRankEntry] {
        guard let mine, mine.rank != nil, !top.contains(where: { $0.id == mine.id }) else { return top }
        return top + [mine]
    }

    /// 바로 앞 순위 크루 — 1위이거나 모르면 nil
    var ahead: CrewRankEntry? {
        guard let rank = mine?.rank, rank > 1 else { return nil }
        return (nearby + top).first { $0.rank == rank - 1 }
    }

    /// 장면에 세울 크루 — 상위 다섯, 우리 크루가 그 밖이면 우리 크루도
    var scene: [CrewRankEntry] {
        let first = Array(top.filter { $0.rank != nil }.prefix(5))
        guard let mine, mine.rank != nil, !first.contains(where: { $0.id == mine.id }) else { return first }
        return first + [mine]
    }

    static func parse(_ data: Data) -> CrewRankBoard? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func entry(_ any: Any?) -> CrewRankEntry? {
            guard let r = any as? [String: Any], let id = r["crew_id"] as? String else { return nil }
            let name = r["name"] as? String ?? ""
            let mono = (r["monogram"] as? String).flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
            return CrewRankEntry(
                id: id, name: name, mark: mono ?? String(name.trimmingCharacters(in: .whitespaces).prefix(1)),
                rank: (r["rank"] as? NSNumber)?.intValue, km: ((r["meters"] as? NSNumber)?.doubleValue ?? 0) / 1000,
                isMe: (r["is_mine"] as? Bool) ?? false, tint: (r["image_bg"] as? NSNumber)?.intValue ?? 0,
                previousRank: (r["previous_rank"] as? NSNumber)?.intValue, participants: (r["runners"] as? NSNumber)?.intValue
            )
        }
        return CrewRankBoard(
            weekStart: (o["week_start"] as? String).flatMap(LbText.parseDay),
            weekEnd: (o["week_end"] as? String).flatMap(LbText.parseDay),
            total: (o["total"] as? NSNumber)?.intValue ?? 0,
            top: (o["top"] as? [Any] ?? []).compactMap(entry),
            mine: entry(o["my_crew"]),
            nearby: (o["nearby"] as? [Any] ?? []).compactMap(entry)
        )
    }
}

enum CrewRankLoad: Equatable {
    case loading
    case ready(CrewRankBoard)
    case failed(offline: Bool)
    case signedOut
    case unavailable
}

struct CrewRankAPI {
    static let page = 30
    static let maxTop = 100
    let service: SupabaseService

    func crews(top: Int) async -> CrewRankLoad {
        let body = (try? JSONSerialization.data(withJSONObject: ["p_top": top])) ?? Data("{}".utf8)
        switch await service.rpcRaw("weekly_crew_board", body: body) {
        case .ok(let data): return CrewRankBoard.parse(data).map { .ready($0) } ?? .failed(offline: false)
        case .retry: return .failed(offline: true)
        case .signInRequired: return .signedOut
        // 서버에 아직 함수가 없으면 준비 중으로
        case .rejected(let reason): return SupabaseRunServer.missingFunction(reason) ? .unavailable : .failed(offline: false)
        }
    }
}

enum CrewRankText {
    /// 안드로이드 `kmShort` — 10km 넘으면 정수(내림), 아래는 한 자리
    static func kmShort(_ km: Double) -> String {
        km >= 10 ? String(format: "%.0f", km.rounded(.down)) : String(format: "%.1f", km)
    }

    /// 안드로이드 `LeaderboardMath.gapKm` — 0 보다 크면 올려서 한 자리
    static func gapKm(_ gap: Double) -> String {
        gap <= 0 ? "0.0" : String(format: "%.1f", ((gap * 10 - 1e-9).rounded(.up)) / 10)
    }
}

/// 크루 순위 그림(상태 없음 — 화면 캡처가 견본 값으로 그린다)
struct CrewRankContent: View {
    let state: CrewRankLoad
    var loadingMore = false
    var onBack: () -> Void = {}
    /// 머리 오른쪽 "개인 순위"(예전 리더보드 화면, 개인 판부터)
    var onPersonal: (() -> Void)? = nil
    var onRetry: () -> Void = {}
    var onMore: () -> Void = {}

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let board: CrewRankBoard? = { if case .ready(let b) = state { return b } else { return nil } }()
        VStack(spacing: 0) {
            RunCrumbBar(title: L("hv3_rank_title"), onBack: onBack) {
                if let onPersonal {
                    Button(action: onPersonal) {
                        Text(L("hv3_rank_personal")).v3Text(15, ink.sub, .bold)
                            .padding(.horizontal, 10).padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("crew-rank-personal")
                }
            }
            ScrollView {
                LazyVStack(spacing: 12) {
                    RankTrackCard(board: board)
                    switch state {
                    case .loading:
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 36).accessibilityIdentifier("lb-loading")
                    case .failed(let offline):
                        RankStateCard(title: L("lb_failed_title"), message: offline ? L("lb_failed_offline") : nil,
                                      action: L("lb_retry"), onAction: onRetry, tag: "lb-failed")
                    case .signedOut:
                        RankStateCard(title: L("lb_signed_out_title"), message: L("lb_signed_out_body"), action: nil, onAction: nil, tag: "lb-signed-out")
                    case .unavailable:
                        RankStateCard(title: L("lb_unavailable_title"), message: L("lb_unavailable_body"),
                                      action: L("lb_retry"), onAction: onRetry, tag: "lb-unavailable")
                    case .ready(let b):
                        ForEach(b.rows) { RankRow(entry: $0) }
                        if b.total > b.top.count && b.top.count < CrewRankAPI.maxTop {
                            Button(action: onMore) {
                                Group {
                                    if loadingMore { ProgressView() } else { Text(L("lb_more")).v3Text(15, ink.sub, .bold) }
                                }
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(loadingMore)
                            .accessibilityIdentifier("lb-crew-more")
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 12)
                Spacer().frame(height: 16)
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("crew-rank-list")
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("crew-rank")
    }
}

/// 트랙 장면 카드(안드로이드 `RankTrackCard`) — 높이 300 · 모서리 28 · 사진 둘레
private struct RankTrackCard: View {
    let board: CrewRankBoard?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: 28)
        ZStack(alignment: .topLeading) {
            TrackFill()
            VStack(alignment: .leading, spacing: 0) {
                Text(L("hv3_rank_week")).v3Text(24, dark ? .white : Color(argb: 0xFF10192C), .extraBold, 1.2)
                    .accessibilityAddTraits(.isHeader)
                if let line {
                    Text(line).v3Text(16, dark ? Color(argb: 0xFFB7C8FF) : Color(argb: 0xFF2458E9), .bold).lineLimit(2)
                        .accessibilityIdentifier("crew-rank-gap")
                }
            }
            .padding(.leading, 22).padding(.top, 20).padding(.trailing, 22)
            if let board, !board.scene.isEmpty {
                TrackRunners(crews: board.scene)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 26)
            }
        }
        .frame(height: 300)
        .clipShape(shape)
        .stepUpRim(shape, .photo)
        .accessibilityIdentifier("crew-rank-scene")
    }

    private var line: String? {
        guard let board else { return nil }
        guard let mine = board.mine, let rank = mine.rank else {
            return (board.mine != nil || board.top.isEmpty) ? L("hv3_rank_none") : nil
        }
        if rank == 1 { return L("hv3_rank_first", mine.name) }
        guard let ahead = board.ahead else { return nil }
        let gap = max(0, ahead.km - mine.km)
        let aheadRank = ahead.rank ?? (rank - 1)
        if gap <= 0 { return L("hv3_rank_mine_tied", rank, aheadRank) }
        var km = CrewRankText.gapKm(gap)
        if km.hasSuffix(".0") { km.removeLast(2) }
        return L("hv3_rank_mine", rank, aheadRank, km)
    }
}

/// 트랙 그림(안드로이드 `TrackFill`) — 그림 아래 1230px 부터(스댕이 발 아래) 칸 비율에 맞게 가운데를 고른다
struct TrackFill: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            if let image = BundleImage.named(scheme == .dark ? "home_pup_night" : "home_pup_track")?.cgImage {
                let w = image.width, h = image.height
                let top = min(1230, h - 1)
                let regionH = h - top
                let aspect = max(0.01, proxy.size.width / max(1, proxy.size.height))
                let crop: CGRect = {
                    var srcW = Int(CGFloat(regionH) * aspect), srcH = regionH
                    if srcW > w { srcW = w; srcH = min(max(1, Int(CGFloat(w) / aspect)), h) }
                    let x = (w - srcW) / 2
                    let y = srcH <= regionH ? top + (regionH - srcH) / 2 : max(0, h - srcH)
                    return CGRect(x: x, y: y, width: max(1, srcW), height: srcH)
                }()
                if let cut = image.cropping(to: crop) {
                    Image(decorative: cut, scale: 1).resizable().frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
        }
    }
}

/// 트랙 위 크루들(안드로이드 `TrackRunners`) — 가장 많이 달린 크루가 오른쪽 끝, 나머지는 거리 비율만큼. 아래 막대는 우리 크루까지 보라
private struct TrackRunners: View {
    let crews: [CrewRankEntry]

    var body: some View {
        GeometryReader { proxy in
            let small: CGFloat = 50, big: CGFloat = 64, pad: CGFloat = 6
            let span = proxy.size.width - pad * 2 - big
            let placed = place(span: span, small: small, big: big)
            let mineX = placed.first { $0.0.isMe }?.1
            ZStack(alignment: .bottomLeading) {
                Capsule().fill(Color.white.opacity(0.75)).frame(height: 14).padding(.horizontal, pad)
                if let mineX {
                    Capsule().fill(CrewV3.violet).frame(width: mineX + big / 2, height: 14).padding(.leading, pad)
                }
                ForEach(placed.sorted { !$0.0.isMe && $1.0.isMe }, id: \.0.id) { entry, x in
                    let size = entry.isMe ? big : small
                    let left = pad + x + (big - size) / 2
                    runner(entry, size: size)
                        .frame(width: size + 12)
                        .padding(.bottom, 22)
                        .offset(x: left - 6)
                }
            }
            .frame(width: proxy.size.width, height: 132, alignment: .bottomLeading)
        }
        .frame(height: 132)
    }

    private func runner(_ e: CrewRankEntry, size: CGFloat) -> some View {
        let face = e.isMe ? CrewV3.violet : CrewV3.emblem(e.tint)
        return VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.26).fill(.white)
                RoundedRectangle(cornerRadius: size * 0.22).fill(face).padding(3)
                Text(String(e.mark.prefix(1))).v3Text(size * 0.4, .white, .extraBold, 1.1)
            }
            .frame(width: size, height: size)
            Text(L("hv3_km", CrewRankText.kmShort(e.km))).v3Text(12, e.isMe ? .white : Color(argb: 0xFF10192C), .bold, 1.1)
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 8).fill(e.isMe ? CrewV3.violet : .white))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(e.rank ?? 0). \(e.name) \(String(format: "%.1f", e.km))km")
        .accessibilityIdentifier("crew-rank-runner-\(e.id)")
    }

    private func place(span: CGFloat, small: CGFloat, big: CGFloat) -> [(CrewRankEntry, CGFloat)] {
        let max = Swift.max(crews.map(\.km).max() ?? 0, 0.001)
        let min = crews.map(\.km).min() ?? 0
        let raw = crews.map { e -> (CrewRankEntry, CGFloat) in
            let f = max - min < 1e-6 ? 1 : 0.12 + 0.88 * CGFloat((e.km - min) / (max - min))
            return (e, span * f)
        }.sorted { $0.1 < $1.1 }
        func slot(_ e: CrewRankEntry) -> CGFloat { Swift.max(e.isMe ? big : small, 56) }
        var placed: [(CrewRankEntry, CGFloat)] = []
        for (e, x) in raw {
            if let prev = placed.last {
                let need = prev.1 + (slot(prev.0) + slot(e)) / 2 + 4
                placed.append((e, x < need ? need : x))
            } else {
                placed.append((e, x))
            }
        }
        if let last = placed.last, last.1 > span {
            placed[placed.count - 1] = (last.0, span)
            if placed.count >= 2 {
                for i in stride(from: placed.count - 2, through: 0, by: -1) {
                    let next = placed[i + 1]
                    let limit = next.1 - (slot(next.0) + slot(placed[i].0)) / 2 - 4
                    if placed[i].1 > limit { placed[i] = (placed[i].0, Swift.max(limit, 0)) }
                }
            }
        }
        return placed
    }
}

/// 순위 한 줄(안드로이드 `RankRow`) — 순위 · 크루 색 머리글자 · 이름 · km. 우리 크루는 보라 테두리 · 옅은 보라 면
private struct RankRow: View {
    let entry: CrewRankEntry
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let shape = RoundedRectangle(cornerRadius: 22)
        HStack(spacing: 0) {
            Text(entry.rank.map(String.init) ?? "-").font(StepUpFont.number(20)).foregroundStyle(entry.isMe ? ink.violetText : ink.faint)
                .frame(width: 34, alignment: .leading)
            Text(String(entry.mark.prefix(1))).v3Text(20, .white, .extraBold, 1.1)
                .frame(width: 52, height: 52)
                .background(RoundedRectangle(cornerRadius: 14).fill(entry.isMe ? CrewV3.violet : CrewV3.emblem(entry.tint)))
            Spacer().frame(width: 16)
            Text(entry.name).v3Text(17, ink.label, .bold).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 8)
            Text(L("hv3_km", CrewRankText.kmShort(entry.km))).font(StepUpFont.number(22)).foregroundStyle(ink.label).lineLimit(1)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .frame(minHeight: 84)
        .background(shape.fill(entry.isMe ? ink.violetSoft : ink.card))
        .overlay { if entry.isMe { shape.stroke(CrewV3.violet, lineWidth: 1.5) } }
        .clipShape(shape)
        .stepUpRim(shape, .surface, enabled: !entry.isMe)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(entry.isMe ? "crew-rank-mine" : "crew-rank-row-\(entry.id)")
    }
}

/// 불러오지 못함 · 로그인 · 순위 없음(안드로이드 `RankStateCard`) — 지어낸 숫자 대신
private struct RankStateCard: View {
    let title: String
    let message: String?
    let action: String?
    let onAction: (() -> Void)?
    let tag: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let shape = RoundedRectangle(cornerRadius: 22)
        VStack(alignment: .leading, spacing: 0) {
            Text(title).v3Text(18, ink.label, .bold)
            if let message { Text(message).v3Text(15, ink.sub).padding(.top, 4) }
            if let action, let onAction {
                Button(action: onAction) {
                    Text(action).v3Text(16, ink.violetText, .extraBold).padding(.vertical, 8).padding(.horizontal, 2)
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
                .accessibilityIdentifier("\(tag)-retry")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(shape.fill(ink.card))
        .clipShape(shape)
        .stepUpRim(shape, .surface)
        .accessibilityIdentifier(tag)
    }
}
