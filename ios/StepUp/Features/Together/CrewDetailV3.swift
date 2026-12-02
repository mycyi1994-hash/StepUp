import SwiftUI

// 크루 보기(명함 — 안드로이드 `crew/CrewDetailV3.kt`, 2026-12-01 시안 crew-02 가입 전 · crew-03 가입 신청 · crew-04 확인 기다림 · crew-06 크루 홈의 머리).
// 트랙 그림 머리 · 이름 · 한 줄 · 이번 주 숫자 · 크루 소개(+ 분위기 칩) · 모이는 곳 · 달리는 때 · 가입 방식 · 크루원 줄 → 아래 큰 버튼 하나.

/// 크루 글자 — 요일 · 거리 · 분위기(안드로이드 `CrewWords`)
enum CrewWordsV3 {
    private static let dayKeys = ["crew_day_mon", "crew_day_tue", "crew_day_wed", "crew_day_thu", "crew_day_fri", "crew_day_sat", "crew_day_sun"]

    /// "화 목" · 모든 요일이면 "매일"
    static func dayList(_ days: Int) -> String {
        if days == 0 { return "" }
        if days == 0x7F { return L("crew_every_day") }
        return (0...6).filter { days & (1 << $0) != 0 }.map { L(dayKeys[$0]) }.joined(separator: " ")
    }

    /// "화 목 20:00"(정해진 일정이 없으면 "정해진 일정 없어요")
    static func scheduleShort(days: Int, minutes: Int?) -> String {
        if days == 0 { return L("crew_schedule_none") }
        var parts = [dayList(days)]
        if let minutes { parts.append(String(format: "%02d:%02d", minutes / 60, minutes % 60)) }
        return parts.joined(separator: " ")
    }

    static func distance(_ code: String?) -> String? {
        switch code {
        case "D1_3": return L("crew_distance_1_3")
        case "D3_5": return L("crew_distance_3_5")
        case "D5P": return L("crew_distance_5p")
        default: return nil
        }
    }

    static func moodLong(_ code: String) -> String? {
        switch code {
        case "WALK_FIRST": return L("crew_mood_walk_first_long")
        case "EASY": return L("crew_mood_easy_long")
        case "RECORD": return L("crew_mood_record_long")
        case "BEGINNER": return L("crew_mood_beginner")
        case "EXPERIENCED": return L("crew_mood_experienced")
        default: return nil
        }
    }

    /// 러닝 스타일 칩 — 거리와 분위기
    static func styleChips(_ card: CrewCardV3Row) -> [String] {
        ([distance(card.runDistance)].compactMap { $0 }) + (card.moods ?? []).compactMap(moodLong)
    }
}

/// 머리 그림 — 트랙 · 뒤로 · ⋯ · 스댕이, 아래에 크루 색 큰 첫 글자(안드로이드 `CrewCoverV3`)
struct CrewCoverHeaderV3: View {
    let name: String
    let bg: Int
    let onBack: () -> Void
    let onMore: (() -> Void)?
    var height: CGFloat = 206

    var body: some View {
        let emblem: CGFloat = 112
        ZStack(alignment: .bottomLeading) {
            ZStack(alignment: .bottomTrailing) {
                TrackScene().frame(maxWidth: .infinity).frame(height: height).clipped()
                PupFace(size: 110, ring: .white, ringWidth: 5).padding(.trailing, 18).padding(.bottom, 14)
            }
            .frame(height: height)
            .overlay(alignment: .top) { buttons }
            .frame(maxHeight: .infinity, alignment: .top)
            CrewEmblemRaised(monogram: name.trimmingCharacters(in: .whitespaces), color: CrewV3.emblem(bg), size: emblem)
                .padding(.leading, 16)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height + emblem / 2)
    }

    private var buttons: some View {
        HStack {
            coverButton("arrow.left", L("cd_back"), onBack)
            Spacer()
            if let onMore { coverButton("ellipsis", L("common_more"), onMore) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func coverButton(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Color.white)
                Image(systemName: icon).font(.system(size: 21, weight: .semibold)).foregroundStyle(tvHex(0xFF10192C))
            }
            .frame(width: 52, height: 52)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 이름 · 한 줄(동네 · 크루원 · 크루 레벨)(안드로이드 `CrewTitleV3`)
struct CrewTitleV3: View {
    let name: String
    let area: String?
    let members: Int
    let level: Int?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        var parts: [String] = []
        if let area, !area.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(area) }
        parts.append(L("crew3_members_n", members))
        if let level { parts.append(L("crew3_level", level)) }
        return VStack(alignment: .leading, spacing: 0) {
            Text(name).v3Text(30, ink.label, .extraBold, 1.25).lineLimit(2)
            Text(joinShownV3(parts)).v3Text(16, ink.sub).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
    }
}

/// 숫자 칸 줄 — 서버 값만(안드로이드 `CrewStatsV3`)
struct CrewStatsV3: View {
    let cells: [(String, String)]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        if !cells.isEmpty {
            CrewV3Card {
                HStack(spacing: 0) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { i, cell in
                        if i > 0 { Rectangle().fill(ink.line).frame(width: 1, height: 56) }
                        VStack(spacing: 0) {
                            Text(cell.0).v3Number(32, ink.label).lineLimit(1)
                            Text(cell.1).v3Text(14, ink.sub).lineLimit(1).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 18)
            }
        }
    }
}

/// 크루 보기 본문 — [footer] 는 아래 큰 버튼(안드로이드 `CrewDetailV3Content`)
struct CrewDetailV3Content<Footer: View>: View {
    let card: CrewCardV3Row
    let onBack: () -> Void
    let onMore: () -> Void
    let onMembers: () -> Void
    @ViewBuilder let footer: () -> Footer
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    CrewCoverHeaderV3(name: card.name, bg: card.bg, onBack: onBack, onMore: onMore)
                    Spacer().frame(height: 10)
                    CrewTitleV3(name: card.name, area: card.area, members: card.members, level: card.level)
                    VStack(alignment: .leading, spacing: 0) {
                        Spacer().frame(height: 16)
                        CrewStatsV3(cells: statCells)
                        introCard(ink)
                        Spacer().frame(height: 14)
                        CrewWhereWhenCardV3(card: card)
                        Spacer().frame(height: 14)
                        membersCard(ink)
                        Spacer().frame(height: 16)
                    }
                    .padding(.horizontal, 16)
                    Spacer().frame(height: 96)
                }
            }
            footerBar(ink)
        }
        .background(ink.screen)
        .accessibilityIdentifier("crew-detail")
    }

    private var statCells: [(String, String)] {
        var cells: [(String, String)] = [
            (crewKmText(card.weekKm ?? 0), L("crew3_stat_week_km")),
            (String(card.weekRunners ?? 0), L("crew3_stat_week_runners")),
        ]
        if let percent = crewGoalPercent(goalKm: card.weeklyGoalKm, doneKm: card.weekKm ?? 0) {
            cells.append(("\(percent)%", L("crew3_stat_goal")))
        }
        return cells
    }

    @ViewBuilder private func introCard(_ ink: CrewV3Ink) -> some View {
        let intro = [card.tagline ?? "", card.leaderNote ?? ""].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: "\n")
        let chips = CrewWordsV3.styleChips(card)
        if !intro.isEmpty || !chips.isEmpty {
            Spacer().frame(height: 14)
            CrewV3Card {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("crew3_intro")).v3Text(17, ink.label, .extraBold)
                    if !intro.isEmpty {
                        Spacer().frame(height: 8)
                        Text(intro).v3Text(16, ink.label.opacity(0.85), .medium, 1.55)
                    }
                    if !chips.isEmpty {
                        Spacer().frame(height: 14)
                        CrewChipFlowV3(chips: chips)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
            }
        }
    }

    private func membersCard(_ ink: CrewV3Ink) -> some View {
        Button(action: onMembers) {
            CrewV3Card {
                HStack(spacing: 14) {
                    let faces = (0..<min(5, max(1, card.members))).map { "\(card.id)-\($0)" }
                    FaceStack(keys: faces, size: 44, max: 5, ring: .white)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("crew3_members_n", card.members)).v3Text(18, ink.label, .extraBold)
                        if let leader = card.leaderName, !leader.isEmpty {
                            Text(L("crew3_leader_is", leader)).v3Text(14, ink.sub).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(ink.faint)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(minHeight: 80)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("crew-detail-members")
    }

    /// 아래 큰 버튼 — 화면 바닥에 겹쳐 두고 바탕을 깐다(위 24 는 흐려지며)
    private func footerBar(_ ink: CrewV3Ink) -> some View {
        footer()
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 12)
            .background(
                LinearGradient(stops: [.init(color: ink.screen.opacity(0), location: 0), .init(color: ink.screen, location: 0.22),
                                       .init(color: ink.screen, location: 1)], startPoint: .top, endPoint: .bottom)
            )
    }
}

/// 보라 칩 흐름 줄(안드로이드 FlowRow — 넘치면 다음 줄)
struct CrewChipFlowV3: View {
    let chips: [String]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        CrewFlowLayoutV3(spacing: 8) {
            ForEach(chips, id: \.self) { chip in
                Text(chip).v3Text(15, ink.violetText, .bold)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Capsule().fill(ink.violetSoft))
            }
        }
    }
}

/// 넘치면 다음 줄로 놓는 배치
struct CrewFlowLayoutV3: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(width, widest), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

/// 모이는 곳 · 달리는 때 · 가입 — 크루장이 적은 동네 · 정기 모임만, 가입 방식은 늘(안드로이드 `WhereWhenCard`)
struct CrewWhereWhenCardV3: View {
    let card: CrewCardV3Row
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        CrewV3Card {
            HStack(spacing: 16) {
                if let point = card.point {
                    CrewV3MapBox(center: point, spanMeters: 500) {
                        CrewPlaceIcon(color: CrewV3.violet, size: 44)
                    }
                    .frame(width: 132, height: 132)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                VStack(alignment: .leading, spacing: 8) {
                    if let area = card.area, !area.trimmingCharacters(in: .whitespaces).isEmpty { pair(L("crew3_where"), area, ink) }
                    if (card.meetDays ?? 0) != 0 {
                        pair(L("crew3_when_run"), CrewWordsV3.scheduleShort(days: card.meetDays ?? 0, minutes: card.meetTime), ink)
                    }
                    pair(L("crew3_join_policy"), L(card.openJoin ? "crew3_join_open_long" : "crew3_join_approval_long"), ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(18)
        }
    }

    private func pair(_ label: String, _ value: String, _ ink: CrewV3Ink) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).v3Text(13, ink.sub, .semibold)
            Text(value).v3Text(17, ink.label, .extraBold).lineLimit(2)
        }
    }
}

/// 아래 큰 버튼 하나 — 역할 · 모집 상태로(안드로이드 `CrewDetailFooterV3`)
struct CrewDetailFooterV3: View {
    let card: CrewCardV3Row
    let busy: Bool
    let onApply: () -> Void
    let onJoinNow: () -> Void
    let onPending: () -> Void
    let onMembers: () -> Void
    let onManage: () -> Void

    var body: some View {
        switch CrewFooterV3.of(card) {
        case .apply: PrimaryButton(title: L("crew3_apply"), action: onApply)
        case .joinNow: PrimaryButton(title: L("crew3_join_now"), state: busy ? .loading : .idle, action: onJoinNow)
        case .paused: PrimaryButton(title: L("crew_paused_button"), state: .disabled, action: {})
        case .full: PrimaryButton(title: L("crew_full_button"), state: .disabled, action: {})
        case .pending:
            // 확인을 기다리는 중(crew-04) — 회색. 누르면 보낸 신청(취소할 수 있다)
            PrimaryButton(title: L("crew3_pending"), state: .disabled, action: {})
                .overlay(Color.clear.contentShape(Capsule()).onTapGesture(perform: onPending))
        case .member: PrimaryButton(title: L("crew_members_button"), action: onMembers)
        case .owner: PrimaryButton(title: L("crew_manage_button"), action: onManage)
        }
    }
}

/// 가입 신청(crew-03) — 크루에 한마디 → 신청하기(안드로이드 `CrewJoinSheetV3`)
struct CrewJoinSheetV3: View {
    let crewName: String
    @Binding var message: String
    let busy: Bool
    let failed: Bool
    let onSend: () -> Void
    @Environment(\.colorScheme) private var scheme
    static let maxShown = 100

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        RunSheetPanel(onClose: nil) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("crew3_join_title", crewName)).v3Text(21, ink.label, .extraBold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(height: 16)
                VStack(alignment: .trailing, spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        if message.isEmpty { Text(L("crew3_join_hint")).v3Text(17, ink.faint, .medium, 1.5) }
                        TextField("", text: Binding(get: { message }, set: { message = String($0.prefix(Self.maxShown)) }), axis: .vertical)
                            .font(StepUpFont.sans(17, .medium))
                            .foregroundStyle(ink.label)
                            .tint(StepUpColors.primary)
                            .accessibilityLabel(L("crew3_join_hint"))
                    }
                    .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
                    Text("\(message.count)/\(Self.maxShown)").v3Text(14, ink.faint)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .background(RoundedRectangle(cornerRadius: 22).fill(ink.dark ? ink.chip : tvHex(0xFFF2F3F7)))
                if failed {
                    Text(L("crew_join_failed")).v3Text(14, StepUpColors.live, .semibold).padding(.top, 10)
                }
                Spacer().frame(height: 18)
                PrimaryButton(title: L("crew3_join_send"), state: busy ? .loading : .idle, action: onSend)
            }
        }
    }
}

// MARK: - 서버를 붙인 크루 보기

/// 크루 보기 — 가입 전 크루를 누르면(안드로이드 `CrewDetailScreen` 의 V3)
struct CrewDetailV3Screen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String
    let onOpenHome: (String) -> Void
    let onManage: (String) -> Void

    @State private var card: CrewCardV3Row?
    @State private var failed = false
    @State private var busy = false
    @State private var joining = false
    @State private var message = ""
    @State private var sendFailed = false
    @State private var request = UUID().uuidString
    @State private var cancelAsk = false

    var body: some View {
        Group {
            if let card {
                CrewDetailV3Content(card: card, onBack: { dismiss() }, onMore: {}, onMembers: { onOpenHome(card.id) }) {
                    CrewDetailFooterV3(card: card, busy: busy, onApply: { joining = true }, onJoinNow: { Task { await joinNow(card) } },
                                       onPending: { cancelAsk = true }, onMembers: { onOpenHome(card.id) }, onManage: { onManage(card.id) })
                }
            } else if failed {
                VStack(spacing: 16) {
                    CrewV3Top(title: "", onBack: { dismiss() })
                    Spacer()
                    RetryRow(titleKey: "crew3_find_failed") { Task { await load() } }
                    Spacer()
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .sheet(isPresented: $joining) {
            CrewJoinSheetV3(crewName: card?.name ?? "", message: $message, busy: busy, failed: sendFailed) {
                Task { await apply() }
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.hidden)
            .presentationBackground(RunTone.sheet)
            .interactiveDismissDisabled(busy)
        }
        .confirmationDialog(L("crew_cancel_title"), isPresented: $cancelAsk, titleVisibility: .visible) {
            Button(L("crew_pending_cancel"), role: .destructive) { Task { await cancelApplication() } }
            Button(L("common_close"), role: .cancel) {}
        }
    }

    private func load() async {
        do {
            card = try await model.together.server.crewCard(crewId)
            failed = card == nil
        } catch {
            if card == nil { failed = true }
        }
    }

    private func joinNow(_ card: CrewCardV3Row) async {
        busy = true
        if let row = feed.crew(card.id) { await feed.join(row) }
        await load()
        busy = false
        if self.card?.joined == true { onOpenHome(card.id) }
    }

    private func apply() async {
        guard let card else { return }
        busy = true
        sendFailed = false
        do {
            try await model.together.server.crewApply(card.id, message: message, clientKey: request)
            joining = false
            message = ""
            request = UUID().uuidString
            await feed.refreshCrews()
            await load()
        } catch {
            sendFailed = true
        }
        busy = false
    }

    private func cancelApplication() async {
        guard let id = card?.myApplicationId else { return }
        try? await model.together.server.crewApplicationCancel(id)
        await feed.refreshCrews()
        await load()
    }
}
