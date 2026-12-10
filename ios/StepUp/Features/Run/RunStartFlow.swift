import Lottie
import SwiftUI

/// 러닝 시작(안드로이드 `RunStartMenuScreen` · `RunStartV3Body`, 2026-12-01 시안 start-01 ~ 04) — 크루를 앞에:
/// 위 큰 카드(내 크루의 다음 러닝 · 예정 없음 · 근처 크루 · 처음 온 사람이면 곧 출발하는 번개러닝) → 열린 번개러닝 → 혼자 러닝 한 줄 →
/// 내 기록 · 크루 순위. 챌린지 · 코스 · 다이어트 · AI 코칭은 이 화면에 없다(안드로이드 `RunMenuLocks` — 자리 없음).
/// 데이터는 함께 뛰기 탭과 같은 서버 함수(크루 목록 · party_rooms · 번개 글).
struct RunStartMenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onSolo: () -> Void
    let onRecords: () -> Void
    let onRanking: () -> Void

    @State private var feed: TogetherFeed?
    @State private var rooms: PartyRoomsRow?
    @State private var roomsFailed = false

    typealias StartCrew = RunStartCrew

    var body: some View {
        let now = RunController.nowMs()
        let flashes = TogetherRules.flashes(feed?.posts ?? [], now: now)
        RunStartMenuContent(
            state: crewState(flashes: flashes, now: now), flashes: flashes, now: now,
            balance: model.shoes.economy?.balance, busy: model.together.busy,
            actions: RunStartActions(
                onBack: { dismiss() }, onSolo: onSolo, onRecords: onRecords,
                onRanking: onRanking,
                onJoinRoom: { crew, room in
                    Task { await model.together.openCrewRoom(crewId: crew.id, crewName: crew.name, partyId: room.id); RunTabLinks.open("together") }
                },
                onTogether: { RunTabLinks.open("together") },
                onEnterFlash: { post in Task { await model.together.openFlash(post); RunTabLinks.open("together") } },
                onOpenFlash: { Task { await model.together.openFlashQuick(); RunTabLinks.open("together") } }
            )
        )
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if feed == nil { feed = TogetherFeed(server: model.together.server) }
            await feed?.refresh()
        }
        .task(id: feed?.myCrews.first?.id) {
            guard let id = feed?.myCrews.first?.id else { return }
            // 보이는 동안 10초마다(안드로이드와 같다)
            while !Task.isCancelled {
                do { rooms = try await model.together.server.partyRooms(id); roomsFailed = false } catch { if rooms == nil { roomsFailed = true } }
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private func crewState(flashes: [PostRow], now: Int64) -> StartCrew {
        guard let feed else { return .loading }
        if let mine = feed.myCrews.first {
            if let r = rooms {
                let open = (r.rooms ?? []).filter { $0.status != "STARTED" && $0.status != "CLOSED" && $0.kicked != true }
                    .sorted { ($0.isMine ? 0 : 1, planMs($0) ?? Int64.max) < ($1.isMine ? 0 : 1, planMs($1) ?? Int64.max) }
                if let next = open.first { return .next(mine, next) }
                return .noRoom(mine, doneToday: r.doneToday ?? false, failed: false)
            }
            return roomsFailed ? .noRoom(mine, doneToday: false, failed: true) : .loading
        }
        if feed.crewsLoad == .loading && feed.crews.isEmpty { return .loading }
        let nearby = feed.otherCrews.filter { ($0.recruiting ?? false) && !$0.isRequested }
        if model.run.myRuns.isEmpty {
            return .firstTime(flashes.first { $0.meetAtMs > now } ?? flashes.first, nearby.first)
        }
        return .noCrew(Array(nearby.prefix(3)))
    }

    private func planMs(_ room: PartyRoomRow) -> Int64? { RunStartMenuContent.planMs(room) }

}

/// 러닝 시작 위 카드가 보일 것(안드로이드 `StartCrew`)
enum RunStartCrew {
    case loading
    case next(CrewRow, PartyRoomRow)
    case noRoom(CrewRow, doneToday: Bool, failed: Bool)
    case noCrew([CrewRow])
    case firstTime(PostRow?, CrewRow?)
}

/// 러닝 시작 화면의 누를 곳(안드로이드 `RunStartActions`)
struct RunStartActions {
    var onBack: () -> Void = {}
    var onSolo: () -> Void = {}
    var onRecords: () -> Void = {}
    var onRanking: () -> Void = {}
    var onJoinRoom: (CrewRow, PartyRoomRow) -> Void = { _, _ in }
    var onTogether: () -> Void = {}
    var onEnterFlash: (PostRow) -> Void = { _ in }
    var onOpenFlash: () -> Void = {}
}

/// 러닝 시작 그림(상태 없음 — 화면 캡처가 견본 값으로 그린다)
struct RunStartMenuContent: View {
    let state: RunStartCrew
    let flashes: [PostRow]
    let now: Int64
    let balance: Double?
    var busy = false
    var actions = RunStartActions()

    static func planMs(_ room: PartyRoomRow) -> Int64? { room.planAt.flatMap(ServerTime.ms) }
    private func planMs(_ room: PartyRoomRow) -> Int64? { Self.planMs(room) }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: 10) {
                    Spacer().frame(height: 4)
                    startCard(state, now: now)
                    if case .firstTime(_, let nearby) = state {
                        if let nearby { nearbyCard(nearby) }
                    } else if !flashes.isEmpty {
                        flashList(flashes, now: now, max: { if case .noCrew = state { return 1 } else { return 2 } }())
                    }
                    soloRow
                    HStack(spacing: 10) {
                        linkCard(L("hv3_records"), "chart.bar", "run-menu-records", actions.onRecords)
                        linkCard(L("hv3_crew_rank"), "trophy", "run-menu-leaderboard", actions.onRanking)
                    }
                }
                .padding(.horizontal, RunTone.gutter)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("run-menu")
    }

    // MARK: 머리(안드로이드 RunTopBar — "← 러닝 시작" · SUP 알약)

    private var topBar: some View {
        HStack(spacing: 0) {
            Button(action: actions.onBack) {
                Image(systemName: "arrow.left").font(.system(size: 20, weight: .semibold)).foregroundStyle(RunTone.text)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("cd_back"))
            .accessibilityIdentifier("kit-back")
            Text(L("runflow_menu_title")).ktext(20, .extraBold, tracking: -0.04).foregroundStyle(RunTone.text).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("run-crumb")
            SupPill(balance: balance).padding(.trailing, 4)
        }
        .frame(minHeight: 52)
        .padding(.horizontal, 4)
    }

    // MARK: 위 큰 카드

    private static let startBlue = Color(argb: 0xFF2458E9)
    private static let startBlueDeep = Color(argb: 0xFF1A44C4)

    @ViewBuilder private func startCard(_ state: RunStartCrew, now: Int64) -> some View {
        switch state {
        case .loading:
            StartCard(face: CrewV3.violet, edge: CrewV3.violetDeep) {
                ProgressView().tint(.white).frame(maxWidth: .infinity, minHeight: 160)
            }
            .frame(minHeight: 220)
        case .next(let crew, let room):
            nextCard(crew, room)
        case .noRoom(let crew, let doneToday, let failed):
            noRoomCard(crew, doneToday: doneToday, failed: failed)
        case .noCrew(let nearby):
            noCrewCard(nearby)
        case .firstTime(let flash, _):
            firstFlashCard(flash, now: now)
        }
    }

    private func nextCard(_ crew: CrewRow, _ room: PartyRoomRow) -> some View {
        StartCard(face: CrewV3.violet, edge: CrewV3.violetDeep) {
            crewHead(crew, chip: L(room.isRemote ? "crew3_mode_remote_short" : "crew3_mode_meet_short"))
            Spacer().frame(height: 8)
            let title: String? = (!room.isRemote && room.courseName != nil)
                ? L("crew3_course_value", room.courseName ?? "", String(format: "%.1f", room.courseKm ?? 0)) : nil
            Text(title ?? ((room.name ?? "").isEmpty ? L(room.isRemote ? "crew3_mode_remote" : "crew3_mode_meet") : room.name!))
                .v3Text(22, .white, .extraBold, 1.25).lineLimit(2).accessibilityIdentifier("run-start-room-title")
            if let at = planMs(room), at > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(clock(at)).font(StepUpFont.number(58)).foregroundStyle(.white)
                    Text(L("hv3_starts_on", day(at))).v3Text(18, .white.opacity(0.86), .semibold)
                }
            }
            if !room.isRemote, let place = room.meetPlace, !place.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "mappin").font(.system(size: 16)).foregroundStyle(.white.opacity(0.86))
                    Text(place).v3Text(16, .white.opacity(0.9), .semibold).lineLimit(1)
                }
                .padding(.top, 2)
            }
            Spacer().frame(height: 16)
            cardButton(L(room.isMine ? "hv3_enter" : "hv3_join"), ink: CrewV3.violet, tag: "run-start-join") {
                actions.onJoinRoom(crew, room)
            }
        }
    }

    private func noRoomCard(_ crew: CrewRow, doneToday: Bool, failed: Bool) -> some View {
        let keys = (0..<min(5, max(0, crew.members))).map { "\(crew.id)-\($0)" }
        return StartCard(face: CrewV3.violet, edge: CrewV3.violetDeep) {
            crewHead(crew, chip: nil)
            Spacer().frame(height: 12)
            Text(L(failed ? "hv3_rooms_failed" : "hv3_no_room")).v3Text(22, .white, .extraBold, 1.25)
                .accessibilityIdentifier(failed ? "run-start-rooms-failed" : "run-start-no-room")
            if doneToday {
                Spacer().frame(height: 6)
                Text(L("crew_entry_done_today")).v3Text(15, .white.opacity(0.86), .semibold)
            }
            if !keys.isEmpty {
                Spacer().frame(height: 14)
                HStack(spacing: 14) {
                    HStack(spacing: 6) { ForEach(keys, id: \.self) { PersonDot(key: $0, size: 36) } }
                    Text(L("crew3_members_n", crew.members)).v3Text(16, .white, .bold).lineLimit(1)
                }
            }
            Spacer().frame(height: 16)
            cardButton(L("crew3_open_title"), ink: CrewV3.violet, tag: "run-start-open-crew-run") { actions.onTogether() }
        }
    }

    private func noCrewCard(_ nearby: [CrewRow]) -> some View {
        StartCard(face: CrewV3.violet, edge: CrewV3.violetDeep) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("hv3_nearby_crew")).v3Text(15, .white.opacity(0.86), .semibold)
                    Text(L("hv3_find_title")).v3Text(22, .white, .extraBold, 1.25)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PupFace(size: 70, ring: .white, ringWidth: 4)
            }
            if !nearby.isEmpty {
                Spacer().frame(height: 14)
                VStack(spacing: 0) {
                    ForEach(Array(nearby.prefix(3).enumerated()), id: \.offset) { index, crew in
                        if index > 0 { Rectangle().fill(.white.opacity(0.18)).frame(height: 1) }
                        Button { actions.onTogether() } label: {
                            HStack(spacing: 14) {
                                Text(String(crew.name.prefix(1))).v3Text(19, CrewV3.emblem(crew.bg), .extraBold, 1.1)
                                    .frame(width: 42, height: 42).background(RoundedRectangle(cornerRadius: 12).fill(.white))
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(crew.name).v3Text(17, .white, .extraBold).lineLimit(1)
                                    Text(TextJoin.shown([crew.area, L("crew3_members_n", crew.members)])).v3Text(14, .white.opacity(0.8)).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if crew.recruiting ?? false { whiteChip(L("crew3_recruiting")) }
                            }
                            .frame(minHeight: 60)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 22).fill(.white.opacity(0.14)))
            }
            Spacer().frame(height: 16)
            cardButton(L("hv3_find_crew"), ink: CrewV3.violet, tag: "run-start-find-crew") { actions.onTogether() }
        }
    }

    private func firstFlashCard(_ flash: PostRow?, now: Int64) -> some View {
        StartCard(face: Self.startBlue, edge: Self.startBlueDeep) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill").font(.system(size: 17)).foregroundStyle(Color(argb: 0xFFFFD24A))
                        Text(L("hv3_flash_soon")).v3Text(15, .white.opacity(0.88), .semibold)
                    }
                    Text(flash?.title ?? L("hv3_flash_none")).v3Text(22, .white, .extraBold, 1.25).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PupFace(size: 70, ring: .white, ringWidth: 4)
            }
            if let flash {
                let left = clockLeft(flash.meetAtMs - now)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(left ?? whenText(flash.meetAtMs)).font(StepUpFont.number(left != nil ? 58 : 32)).foregroundStyle(.white)
                    if left != nil { Text(L("hv3_to_go")).v3Text(18, .white.opacity(0.86), .semibold) }
                }
                .padding(.top, 2)
                HStack(spacing: 16) {
                    FaceStack(keys: [flash.authorName] + (1..<max(1, flash.joinedN)).map { "\(flash.id)-\($0)" }, size: 38, max: 3,
                              ring: Color(argb: 0xFF8B6CFF))
                    Text(L("hv3_people", flash.joinedN, max(flash.cap, flash.joinedN))).v3Text(17, .white, .bold)
                }
                .padding(.top, 8)
            }
            Spacer().frame(height: 16)
            if let flash {
                cardButton(L("hv3_enter"), ink: Self.startBlue, tag: "run-start-enter-flash", enabled: !busy) {
                    actions.onEnterFlash(flash)
                }
            } else {
                cardButton(L("tv3_open_flash"), ink: Self.startBlue, tag: "run-start-open-flash", enabled: !busy) {
                    actions.onOpenFlash()
                }
            }
        }
    }

    private func crewHead(_ crew: CrewRow, chip: String?) -> some View {
        HStack(spacing: 10) {
            Text(String(crew.name.prefix(1))).v3Text(16, CrewV3.emblem(crew.bg), .extraBold, 1.1)
                .frame(width: 30, height: 30).background(RoundedRectangle(cornerRadius: 9).fill(.white))
            Text(crew.name).v3Text(16, .white.opacity(0.86), .semibold).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            if let chip { whiteChip(chip) }
        }
    }

    private func whiteChip(_ text: String) -> some View {
        Text(text).v3Text(14, .white, .bold).padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(.white.opacity(0.2)))
    }

    private func cardButton(_ text: String, ink: Color, tag: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).v3Text(18, ink, .extraBold)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Capsule().fill(.white.opacity(enabled ? 1 : 0.6)))
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
        .accessibilityIdentifier(tag)
    }

    // MARK: 아래 묶음

    private func whiteCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.card))
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .stepUpRim(RoundedRectangle(cornerRadius: 24), .surface)
    }

    private func flashList(_ flashes: [PostRow], now: Int64, max: Int) -> some View {
        whiteCard {
            HStack {
                Text(L("hv3_flash_list")).v3Text(16, StepUpColors.label, .extraBold).frame(maxWidth: .infinity, alignment: .leading)
                Text(L("hv3_count", flashes.count)).v3Text(16, StepUpColors.secondaryLabel, .semibold)
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 8)
            Rectangle().fill(StepUpColors.separator).frame(height: 1).padding(.horizontal, 20)
            ForEach(Array(flashes.prefix(max).enumerated()), id: \.offset) { index, post in
                if index > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1).padding(.horizontal, 20) }
                Button { actions.onEnterFlash(post) } label: {
                    HStack(spacing: 0) {
                        Image(systemName: "bolt.fill").font(.system(size: 20)).foregroundStyle(.white)
                            .frame(width: 44, height: 44).background(RoundedRectangle(cornerRadius: 13).fill(Self.startBlue))
                        Spacer().frame(width: 14)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(post.title).v3Text(16, StepUpColors.label, .bold).lineLimit(1)
                            Text(L("hv3_people", post.joinedN, Swift.max(post.cap, post.joinedN))).v3Text(14, StepUpColors.secondaryLabel)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Spacer().frame(width: 8)
                        let left = clockLeft(post.meetAtMs - now)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(left ?? whenText(post.meetAtMs)).font(StepUpFont.number(19)).foregroundStyle(StepUpColors.accentText).lineLimit(1)
                            if left != nil { Text(L("hv3_to_go")).v3Text(13, StepUpColors.secondaryLabel) }
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 8)
                    .frame(minHeight: 64)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("run-start-flash-\(post.id)")
            }
        }
        .accessibilityIdentifier("run-start-flashes")
    }

    private func nearbyCard(_ crew: CrewRow) -> some View {
        whiteCard {
            HStack {
                Text(L("hv3_nearby_crew")).v3Text(17, StepUpColors.label, .extraBold).frame(maxWidth: .infinity, alignment: .leading)
                Button { actions.onTogether() } label: {
                    HStack(spacing: 0) {
                        Text(L("hv3_find_crew")).v3Text(15, StepUpColors.secondaryLabel, .semibold)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(StepUpColors.tertiaryLabel).frame(width: 20)
                    }
                    .frame(minHeight: 44).padding(.horizontal, 8)
                }
                .accessibilityIdentifier("run-start-find-crew")
            }
            .padding(.leading, 20).padding(.trailing, 12).padding(.top, 6).padding(.bottom, 2)
            Rectangle().fill(StepUpColors.separator).frame(height: 1).padding(.horizontal, 20)
            Button { actions.onTogether() } label: {
                HStack(spacing: 16) {
                    CrewEmblem(monogram: String(crew.name.prefix(1)), color: CrewV3.emblem(crew.bg), size: 44)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(crew.name).v3Text(17, StepUpColors.label, .bold).lineLimit(1)
                        Text(TextJoin.shown([crew.area, L("crew3_members_n", crew.members)])).v3Text(14, StepUpColors.secondaryLabel).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if crew.recruiting ?? false { Text(L("crew3_recruiting")).v3Text(15, CrewV3.violet, .bold) }
                }
                .padding(.horizontal, 20).padding(.vertical, 8).frame(minHeight: 68).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .accessibilityIdentifier("run-start-nearby")
    }

    /// 혼자 러닝 줄 — 2026-12-09 테스터 "혼자 러닝 버튼도 작다"(안드로이드 58 → 76, 아이콘 · 글자도 크게, 끝 화살표는 파란 원)
    private var soloRow: some View {
        Button(action: actions.onSolo) {
            HStack(spacing: 0) {
                Image(systemName: "figure.run").font(.system(size: 24)).foregroundStyle(StepUpColors.accentText)
                    .frame(width: 48, height: 48).background(RoundedRectangle(cornerRadius: 14).fill(StepUpColors.primary.opacity(0.14)))
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("hv3_solo")).v3Text(20, StepUpColors.label, .extraBold).lineLimit(1)
                    Text(L("hv3_solo_sub")).v3Text(14, StepUpColors.secondaryLabel).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 8)
                ZStack {
                    Circle().fill(StepUpColors.primary)
                    Image(systemName: "arrow.right").font(.system(size: 17, weight: .bold)).foregroundStyle(StepUpColors.onPrimary)
                }
                .frame(width: 40, height: 40)
            }
            .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 10)
            .frame(minHeight: 76)
            .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.card))
            .stepUpRim(RoundedRectangle(cornerRadius: 24), .surface)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("run-menu-free")
    }

    private func linkCard(_ title: String, _ systemImage: String, _ tag: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage).font(.system(size: 19)).foregroundStyle(StepUpColors.accentText).frame(width: 22)
                Text(title).v3Text(16, StepUpColors.label, .bold).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(StepUpColors.tertiaryLabel).frame(width: 20)
            }
            .padding(.leading, 18).padding(.trailing, 12)
            .frame(minHeight: 54)
            .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.card))
            .stepUpRim(RoundedRectangle(cornerRadius: 22), .surface)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier(tag)
    }

    // MARK: 시각 글(안드로이드 roomClock · roomDay · whenText)

    private func clock(_ ms: Int64) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
    }

    private func day(_ ms: Int64) -> String {
        let calendar = Calendar.current
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000)
        let today = calendar.startOfDay(for: Date())
        let target = calendar.startOfDay(for: date)
        let diff = calendar.dateComponents([.day], from: today, to: target).day ?? 0
        if diff == 0 { return L("crew3_today") }
        if diff == 1 { return L("crew3_tomorrow") }
        let f = DateFormatter()
        f.locale = Locale.current
        if diff < 7 { f.setLocalizedDateFormatFromTemplate("EEEE") } else { f.setLocalizedDateFormatFromTemplate("MdEEE") }
        return f.string(from: date)
    }

    private func whenText(_ ms: Int64) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000)
        let calendar = Calendar.current
        let hm = clock(ms)
        if calendar.isDateInToday(date) { return L("d26_when_today", hm) }
        if calendar.isDateInTomorrow(date) { return L("d26_when_tomorrow", hm) }
        let f = DateFormatter()
        f.dateFormat = "M/d HH:mm"
        return f.string(from: date)
    }
}

/// 보라(크루) · 파랑(번개) 카드 — 점무늬 면 · 아래 두께 10(안드로이드 `StartCard`)
private struct StartCard<Content: View>: View {
    let face: Color
    let edge: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30)
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(face).overlay {
                    Canvas { context, size in
                        let dot = Color.white.opacity(0.10)
                        let step: CGFloat = 26
                        let r: CGFloat = 2.6
                        var y = step / 2
                        var row = 0
                        while y < size.height {
                            var x = row % 2 == 0 ? step / 2 : step
                            while x < size.width {
                                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(dot))
                                x += step
                            }
                            y += step / 2
                            row += 1
                        }
                    }
                }
                .clipShape(shape)
            }
            .padding(.bottom, 10)
            .background(alignment: .bottom) { shape.fill(edge).padding(.top, 10) }
    }
}

/// 사람 얼굴 점(안드로이드 `PersonDot`) — 흰 테두리 · 이름 열쇠마다 같은 색 · 사람 그림
struct PersonDot: View {
    let key: String
    let size: CGFloat
    var border: Color = .white
    var borderWidth: CGFloat = 2

    var body: some View {
        Circle().fill(border).frame(width: size, height: size)
            .overlay(
                Circle().fill(faceColor(key)).padding(borderWidth)
                    .overlay(alignment: .bottom) {
                        Image(systemName: "person.fill").font(.system(size: size * 0.6)).foregroundStyle(.white).offset(y: size * 0.06)
                    }
                    .clipShape(Circle().inset(by: borderWidth))
            )
            .accessibilityHidden(true)
    }
}

/// 출발 전 신발 확인(안드로이드 `FreeRunShoeCheck` · `SoloStartV3`, 2026-12-01 solo-02 ~ 06) — 아래 시트: 제목 · 파란 무대(이름 · 등급 Lv ·
/// 신발 바꾸기 · 신발) · 내구도 · 효율 · 착화감 칸 · 신발 줄 · 아이템 배번 칸 · "이 신발로 출발"(다 닳았으면 수리 + "그대로 출발").
/// "이 신발로 출발"은 가운데 창(출발할까요?)을 띄우고, 창의 "출발"이 기록을 켠다. 신발 바꾸기는 같은 시트 안(꾹 1초).
struct RunShoeCheckSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onGo: () -> Void

    @State private var confirming = false
    @State private var picking = false
    @State private var pickFailed = false
    @State private var wearing = false
    @State private var fired = false
    @State private var repairShoe: ServerSneaker?

    private var home: RunHomeModel { model.run.home }

    var body: some View {
        RunSheetPanel(onClose: { model.items.clearPicks(); dismiss() }, closeTag: "run-shoe-check-close") {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if picking {
                        ShoePickGrid(shoes: model.shoes.sneakers.filter(\.inApp), current: model.shoes.equipped?.id,
                                     wearing: wearing, failed: pickFailed, onPick: pick, onBack: { picking = false })
                    } else {
                        checkBody
                    }
                }
                .accessibilityIdentifier("run-shoe-check")
            }
            .scrollIndicators(.hidden)
        }
        .runSheetChrome()
        .overlay {
            if confirming && !picking && !fired {
                CenterDialog(onDismiss: { confirming = false }) {
                    SoloStartConfirm(shoe: model.shoes.equipped, items: appliedItems, onGo: go, onCancel: { confirming = false })
                }
            }
        }
        .animation(.easeOut(duration: 0.15), value: confirming)
        .sheet(item: $repairShoe, onDismiss: { Task { await home.refresh() } }) { shoe in
            ShoeRepairSheet(shoe: shoe).environment(model)
        }
        .task {
            model.items.clearPicks()
            await model.items.refresh()
            if !model.shoes.loaded { await model.shoes.refresh() }
        }
    }

    @ViewBuilder private var checkBody: some View {
        let shoe = model.shoes.equipped
        let runShoe = home.shoe
        let line = runShoe.map { RunShoeCheckLine.of(shoe: $0, energySteps: home.energySteps) }
        RunShoeCheckContent(
            shoe: shoe,
            name: shoe.map { model.shoes.name($0) } ?? "",
            line: line,
            lineText: runShoe.map { lineText($0) },
            v5: shoe.flatMap { model.shoes.v5?.shoes[$0.id] },
            rules: home.rules ?? .fallback,
            energyEmpty: home.energySteps == 0,
            items: runItems,
            picked: model.items.picks,
            covered: { model.items.isCovered($0) },
            wearing: wearing,
            animate: !reduceMotion && !confirming,
            canChange: !model.shoes.sneakers.isEmpty,
            onChange: { picking = true },
            onRepair: { repairShoe = $0 },
            onPick: { model.items.toggle($0) },
            onGo: ask
        )
    }

    /// 배번 칸 셋 — 하나라도 가졌으면 세 가지 모두(없는 것은 0개로 흐리게), 하나도 없으면 칸을 두지 않는다
    private var runItems: [BagItem] {
        guard let bag = model.items.bag, bag.items.contains(where: { $0.kind.runPick && $0.qty > 0 }) else { return [] }
        return ItemKind.allCases.filter(\.runPick).map { BagItem(kind: $0, value: bag.value($0), qty: bag.qty($0)) }
    }

    private var appliedItems: [ItemKind] {
        runItems.filter { model.items.picks.contains($0.kind) && $0.qty > 0 && !model.items.isCovered($0.kind) }.map(\.kind)
    }

    private func ask() { if !fired && !wearing { confirming = true } }

    private func go() {
        guard !fired else { return }
        fired = true
        confirming = false
        // 고른 아이템을 이 출발에 싣는다 — 러닝이 켜지면 시작 시각에 묶인다
        model.items.arm()
        onGo()
    }

    private func pick(_ id: Int64) {
        if id == model.shoes.equipped?.id {
            picking = false
            return
        }
        pickFailed = false
        wearing = true
        Task {
            let answer = await model.shoes.equip(id)
            wearing = false
            if case .ok = answer {
                picking = false
                await home.refresh()
            } else {
                pickFailed = true
            }
        }
    }

    private func lineText(_ shoe: RunShoe) -> String {
        let worn = home.wornPercent
        switch RunShoeCheckLine.of(shoe: shoe, energySteps: home.energySteps) {
        case .wornOut:
            return worn.map { L("roots_check_worn", $0) } ?? L("run_free_check_low_durability_none")
        case .low(let minutes):
            return worn.map { L("roots_check_low_minutes", minutes, $0) } ?? L("run_free_check_low_durability_minutes", minutes)
        case .earns(let minutes):
            return worn.map { L("roots_check_earn_minutes", minutes, $0) } ?? L("run_check_earn_minutes", minutes)
        case .energyEnds(let minutes):
            return L("run_check_energy_minutes", minutes)
        case .wornNoEnergy:
            return worn != nil ? L("roots_run_worn_body") : L("run_free_check_low_durability_none")
        case .ready:
            return L("run_free_check_ready")
        }
    }
}

/// 출발 전 확인 시트의 안쪽(상태 없음 — 화면 캡처가 견본 값으로 그린다)
struct RunShoeCheckContent: View {
    let shoe: ServerSneaker?
    let name: String
    let line: RunShoeCheckLine?
    let lineText: String?
    let v5: StatV5Snapshot.Shoe?
    let rules: RunShoeRules
    let energyEmpty: Bool
    let items: [BagItem]
    let picked: Set<ItemKind>
    let covered: (ItemKind) -> Bool
    let wearing: Bool
    let animate: Bool
    let canChange: Bool
    let onChange: () -> Void
    let onRepair: (ServerSneaker) -> Void
    let onPick: (ItemKind) -> Void
    let onGo: () -> Void

    var body: some View {
        let worn = line == .wornOut || line == .wornNoEnergy
        let low: Bool = { if case .low? = line { return true } else { return false } }()
        VStack(alignment: .leading, spacing: 0) {
            Text(L("v13_check_title")).ktext(22, .extraBold).foregroundStyle(StepUpColors.label)
                .padding(.trailing, 40).accessibilityAddTraits(.isHeader).accessibilityIdentifier("run-shoe-check-title")
            Spacer().frame(height: 16)
            if let shoe {
                SoloShoeStage(shoe: shoe, name: name, animate: animate,
                              onChange: (!canChange || wearing) ? nil : onChange)
                Spacer().frame(height: 12)
                SoloStatCells(shoe: shoe, v5: v5, rules: rules, urgent: worn || low,
                              onRepair: wearing || shoe.missingDurability <= 0 ? nil : ({ onRepair(shoe) } as () -> Void))
                if let lineText, v5?.damaged != true {
                    Text(lineText).ktext(14).foregroundStyle(worn || low ? StepUpColors.live : StepUpColors.secondaryLabel)
                        .padding(.top, 10)
                        .accessibilityIdentifier(worn || low ? "run-shoe-check-low-durability" : "run-shoe-check-earn")
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("home_no_shoe_title")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                    Text(L("home_no_shoe_body")).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            if energyEmpty {
                Text(L("run_check_energy_empty")).ktext(14).foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 10)
            }
            if !items.isEmpty {
                Spacer().frame(height: 16)
                SoloItemTiles(items: items, picked: picked, enabled: !wearing, covered: covered, onPick: onPick)
            }
            Spacer().frame(height: 16)
            let wornOut = shoe != nil && worn && (shoe?.missingDurability ?? 0) > 0
            if v5?.damaged == true || (wornOut && v5 != nil) {
                Text(L(v5?.damaged == true ? "v5_damaged_line" : "v5_worn_warn")).ktext(14, .semibold).foregroundStyle(StepUpColors.live)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 12)
            }
            if v5?.damaged == true, let shoe {
                PrimaryButton(title: L("care_repair"), state: wearing ? .disabled : .idle, large: true) { onRepair(shoe) }
                    .accessibilityIdentifier("run-shoe-check-repair-primary")
            } else if wornOut, let shoe {
                PrimaryButton(title: L("care_repair"), state: wearing ? .disabled : .idle, large: true) { onRepair(shoe) }
                    .accessibilityIdentifier("run-shoe-check-repair-primary")
                Button(action: onGo) {
                    Text(L("v13_check_go_anyway")).ktext(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                        .frame(maxWidth: .infinity).padding(.vertical, 12).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(wearing)
                .padding(.top, 8)
                .accessibilityIdentifier("run-shoe-check-go")
            } else {
                PrimaryButton(title: L(shoe != nil ? "run_free_check_go" : "home_start_run"), state: wearing ? .disabled : .idle, large: true, action: onGo)
                    .accessibilityIdentifier("run-shoe-check-go")
            }
        }
    }
}

private enum Stage {
    static let light = Color(argb: 0xFF5C8CFF)
    static let mid = Color(argb: 0xFF2453E6)
    static let deep = Color(argb: 0xFF1A3BB0)
    static let lip = Color(argb: 0xFF16318F)
    static let durabilityGreen = Color(argb: 0xFF16B27F)
    static let durabilityLow = Color(argb: 0xFFFF7A1A)
    static let pickedCheck = Color(argb: 0xFF17B07B)
}

/// 파란 무대(안드로이드 `SoloShoeStage`) — 빛줄기(4.6초마다 1.4초) · 고리 숨쉬기(3.2초) · 신발 둥둥(2.8초), 모션 줄이기면 멈춤
private struct SoloShoeStage: View {
    let shoe: ServerSneaker
    let name: String
    let animate: Bool
    let onChange: (() -> Void)?

    var body: some View {
        TimelineView(.animation(paused: !animate)) { context in
            let t = animate ? Int64(context.date.timeIntervalSinceReferenceDate * 1000) : 0
            stage(t)
        }
        .frame(height: 256)
        .accessibilityIdentifier("run-shoe-check-stage")
    }

    private func wave(_ t: Int64, _ period: Int64) -> CGFloat { CGFloat(sin(2 * Double.pi * Double(t % period) / Double(period))) }

    private func stage(_ t: Int64) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        return ZStack {
            shape.fill(Stage.lip)
            ZStack(alignment: .top) {
                Canvas { context, size in
                    let w = size.width, h = size.height
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                        Gradient(stops: [.init(color: Stage.light, location: 0), .init(color: Stage.mid, location: 0.5), .init(color: Stage.deep, location: 1)]),
                        center: CGPoint(x: w * 0.42, y: h * 0.46), startRadius: 0, endRadius: max(w, h) * 0.85))
                    let k = Double(t % 4_600) / 1_400
                    if k >= 0 && k <= 1 && t > 0 {
                        let p = FreeRunStartMotion.exitEnter(CGFloat(k))
                        let x = -0.6 * w + 2.2 * w * p
                        let band = w * 0.32
                        var c = context
                        c.translateBy(x: w / 2, y: h / 2)
                        c.rotate(by: .degrees(22))
                        c.translateBy(x: -w / 2, y: -h / 2)
                        c.fill(Path(CGRect(x: -w, y: -h, width: w * 3, height: h * 3)), with: .linearGradient(
                            Gradient(colors: [.clear, .white.opacity(0.18), .clear]),
                            startPoint: CGPoint(x: x - band / 2, y: 0), endPoint: CGPoint(x: x + band / 2, y: 0)))
                    }
                    let breath = wave(t, 3_200)
                    let ring = CGPoint(x: w / 2, y: h * 0.80)
                    let rx = w * 0.37 * (1 + 0.025 * breath), ry = h * 0.075 * (1 + 0.025 * breath)
                    let oval = Path(ellipseIn: CGRect(x: ring.x - rx, y: ring.y - ry, width: rx * 2, height: ry * 2))
                    context.fill(oval, with: .color(.white.opacity(0.07 + 0.03 * breath)))
                    context.stroke(oval, with: .color(.white.opacity(0.42 + 0.12 * breath)), lineWidth: 1.5)
                    let lift = (wave(t, 2_800) + 1) / 2
                    let sw = w * 0.28 * (1 - 0.08 * lift), sh = h * 0.05
                    context.fill(Path(ellipseIn: CGRect(x: ring.x - sw, y: ring.y - sh, width: sw * 2, height: sh * 2)),
                                 with: .radialGradient(Gradient(colors: [Color(argb: 0x66071A5C), .clear]), center: ring, startRadius: 0, endRadius: sw))
                }
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).ktext(20, .extraBold, line: 25).foregroundStyle(.white).lineLimit(2)
                            .accessibilityIdentifier("run-shoe-check-name")
                        Text(L("run_free_check_grade_level", L(shoe.rarity.nameKey), shoe.level)).ktext(13).foregroundStyle(.white.opacity(0.82))
                    }
                    .padding(.top, 8).padding(.trailing, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let onChange {
                        Button(action: onChange) {
                            Text(L("solo_change_shoe")).ktext(14, .bold).foregroundStyle(Stage.mid).lineLimit(1)
                                .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 36)
                                .background(RoundedRectangle(cornerRadius: 18).fill(.white))
                        }
                        .buttonStyle(PressScale())
                        .accessibilityIdentifier("run-shoe-check-change")
                    }
                }
                .padding(.leading, 24).padding(.trailing, 16).padding(.top, 16)
                VStack {
                    Spacer()
                    ShoeImage(shoe)
                        .frame(height: 150)
                        .padding(.horizontal, 28)
                        .offset(y: -3 * wave(t, 2_800))
                        .onTapGesture { onChange?() }
                        .padding(.bottom, 24)
                        .accessibilityIdentifier("run-shoe-check-card")
                }
            }
            .clipShape(shape)
            .padding(.bottom, 5)
        }
    }
}

/// 내구도 · 효율 · 착화감 칸(+ 5판 행운) — 안드로이드 `SoloStatCells`
private struct SoloStatCells: View {
    let shoe: ServerSneaker
    let v5: StatV5Snapshot.Shoe?
    let rules: RunShoeRules
    let urgent: Bool
    let onRepair: (() -> Void)?

    var body: some View {
        let grade = rules.grade(shoe.rarity.rawValue)
        let percent = min(100, max(0, Int(shoe.durabilityPct.rounded(.down))))
        let hot = urgent || v5?.damaged == true
        let durability: String = {
            if v5?.damaged == true { return L("v5_damaged") }
            if shoe.durabilityPct <= 0 { return L("v13_shoe_worn") }
            if shoe.durabilityMax > 0 { return L("v4s_minutes", "\(shoe.minutesLeft)/\(shoe.minutesFull)") }
            return "\(percent)%"
        }()
        HStack(spacing: 8) {
            cell(L("sdv_stat_durability"), durability,
                 shoe.durabilityMax > 0 ? Double(shoe.durabilityNow) / Double(shoe.durabilityMax) : Double(percent) / 100,
                 hot || percent < 30 ? Stage.durabilityLow : Stage.durabilityGreen,
                 valueColor: hot ? StepUpColors.live : StepUpColors.label, repair: onRepair != nil, hot: hot)
                .onTapGesture { onRepair?() }
                .accessibilityIdentifier("run-shoe-check-durability")
            let eff = RunShoeRules.efficiencyIndex(shoe.efficiencyBps)
            cell(L("my_shoes_stat_efficiency"), RunGrouped.text(Int(eff.rounded())), eff / RunShoeRules.efficiencyIndex(grade.efficiencyHi),
                 ShoeStatRows.efficiencyColor)
            let comfort = RunShoeRules.comfortIndex(shoe.comfortBps)
            cell(L("sdv_stat_comfort"), v5.map { "+" + String(format: "%.1f", $0.comfortPct) + "%" } ?? RunGrouped.text(Int(comfort.rounded())),
                 comfort / RunShoeRules.comfortIndex(grade.comfortHi), ShoeStatRows.comfortColor)
            if let v5 {
                cell(L("v5_stat_luck"), String(format: "%.0f", v5.luck), v5.luck / 100, ShoeStatRows.luckColor)
            }
        }
    }

    private func cell(_ label: String, _ value: String, _ fraction: Double, _ bar: Color,
                      valueColor: Color = StepUpColors.label, repair: Bool = false, hot: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(label).ktext(13, .semibold).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if repair {
                    Image(systemName: "wrench.adjustable").font(.system(size: 12)).foregroundStyle(hot ? StepUpColors.live : StepUpColors.tertiaryLabel)
                        .accessibilityIdentifier("run-shoe-check-repair")
                }
            }
            Spacer().frame(height: 4)
            Text(value).font(StepUpFont.sans(20, .extraBold)).tracking(-0.4).foregroundStyle(valueColor).lineLimit(1).minimumScaleFactor(0.55)
            Spacer().frame(height: 8)
            RoundBar(fraction: fraction, fill: AnyShapeStyle(bar), track: StepUpColors.fill, height: 6)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.card))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(StepUpColors.separator, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

/// 아이템 배번 칸 셋(안드로이드 `SoloItemTiles`) — 고른 칸은 파랗게, 0개 · 덮인 배수는 흐리게 · 누를 수 없음
private struct SoloItemTiles: View {
    let items: [BagItem]
    let picked: Set<ItemKind>
    let enabled: Bool
    let covered: (ItemKind) -> Bool
    let onPick: (ItemKind) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shown = Array(items.prefix(3))
        VStack(alignment: .leading, spacing: 0) {
            Text(L("v13_check_items")).ktext(14, .semibold).foregroundStyle(StepUpColors.secondaryLabel).accessibilityAddTraits(.isHeader)
            Spacer().frame(height: 8)
            HStack(spacing: 8) {
                ForEach(shown, id: \.kind) { item in
                    let blocked = covered(item.kind) || item.qty <= 0
                    tile(item, on: picked.contains(item.kind) && !blocked, enabled: enabled && !blocked)
                        .opacity(blocked ? 0.42 : 1)
                }
            }
        }
        .accessibilityIdentifier("run-items")
    }

    private func tile(_ item: BagItem, on: Bool, enabled: Bool) -> some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: 16)
        let dot = on ? Color.white.opacity(0.55) : (dark ? Color(argb: 0xFF2A3550) : Color(argb: 0xFFC6CCD8))
        return Button { onPick(item.kind) } label: {
            VStack(spacing: 0) {
                BundleArt(name: item.kind.imageName).frame(width: 52, height: 52)
                Spacer().frame(height: 8)
                Text(L(item.kind.nameKey)).font(StepUpFont.sans(14, .bold)).foregroundStyle(on ? .white : StepUpColors.label)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Text(L("solo_item_count", item.qty)).ktext(12).foregroundStyle(on ? .white.opacity(0.85) : StepUpColors.secondaryLabel).lineLimit(1)
            }
            .padding(.horizontal, 8).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(shape.fill(on ? Stage.mid : StepUpColors.card))
            .overlay { if !on { shape.stroke(StepUpColors.separator, lineWidth: 1) } }
            .overlay(alignment: .top) {
                HStack {
                    Circle().fill(dot).frame(width: 5, height: 5)
                    Spacer()
                    Circle().fill(dot).frame(width: 5, height: 5)
                }
                .padding(8)
            }
            // 아래 두께(배번 카드의 입술) — 내용 높이에 맞춰 4 아래로
            .padding(.bottom, 4)
            .background(shape.fill(on ? Stage.deep : (dark ? Color(argb: 0xFF070C17) : Color(argb: 0xFFD5DAE4))))
            .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("run-item-\(item.kind.rawValue)")
    }
}

/// 출발 확인 창(안드로이드 `SoloStartConfirmContent`) — 신발 · 출발할까요? · 적용 중인 아이템 · 출발 · 취소
private struct SoloStartConfirm: View {
    let shoe: ServerSneaker?
    let items: [ItemKind]
    let onGo: () -> Void
    let onCancel: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: 28)
        VStack(spacing: 0) {
            if let shoe {
                let ring = dark ? Color(argb: 0xFF3B5BA8) : Color(argb: 0xFFC7D5F7)
                ZStack(alignment: .top) {
                    GeometryReader { proxy in
                        let w = proxy.size.width, h = proxy.size.height
                        let c = CGPoint(x: w / 2, y: h * 0.84)
                        let rect = CGRect(x: c.x - w * 0.42, y: c.y - h * 0.11, width: w * 0.84, height: h * 0.22)
                        Ellipse().fill(RadialGradient(colors: [ring.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: w * 0.42))
                            .frame(width: rect.width, height: rect.height).position(c)
                        Ellipse().stroke(ring, lineWidth: 1.5).frame(width: rect.width, height: rect.height).position(c)
                    }
                    ShoeImage(shoe).frame(height: 128).padding(.horizontal, 30)
                }
                .frame(height: 152)
                Spacer().frame(height: 16)
            }
            Text(L("solo_confirm_title")).ktext(24, .extraBold, tracking: -0.03).foregroundStyle(StepUpColors.label)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).accessibilityIdentifier("run-start-confirm-title")
            if !items.isEmpty {
                Spacer().frame(height: 16)
                Text(L("solo_confirm_items")).ktext(12, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                Spacer().frame(height: 8)
                if items.count == 1, let kind = items.first {
                    HStack(spacing: 16) {
                        BundleArt(name: kind.imageName).frame(width: 72, height: 72)
                        Text(L(kind.nameKey)).font(StepUpFont.sans(20, .extraBold)).foregroundStyle(StepUpColors.label).lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 24).padding(.vertical, 16).frame(minHeight: 96)
                    .background(RoundedRectangle(cornerRadius: 20).fill(dark ? StepUpColors.fill : Color(argb: 0xFFF1F3F7)))
                    .overlay(alignment: .topTrailing) { picked.padding(12) }
                } else {
                    HStack(spacing: 8) {
                        ForEach(Array(items.prefix(3)), id: \.self) { kind in
                            VStack(spacing: 0) {
                                Spacer().frame(height: 8)
                                BundleArt(name: kind.imageName).frame(width: items.count >= 3 ? 56 : 72, height: items.count >= 3 ? 56 : 72)
                                Spacer().frame(height: 12)
                                Text(L(kind.nameKey)).font(StepUpFont.sans(items.count >= 3 ? 17 : 18, .extraBold)).foregroundStyle(StepUpColors.label)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 16).frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 20).fill(dark ? StepUpColors.fill : Color(argb: 0xFFF1F3F7)))
                            .overlay(alignment: .topTrailing) { picked.padding(8) }
                        }
                    }
                }
            }
            Spacer().frame(height: 24)
            PrimaryButton(title: L("solo_confirm_go"), arrow: false, large: true, action: onGo).accessibilityIdentifier("run-start-confirm-go")
            Spacer().frame(height: 8)
            Button(action: onCancel) {
                Text(L("common_cancel")).ktext(17, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("run-start-confirm-cancel")
        }
        .padding(24)
        .frame(maxWidth: 440)
        .background(shape.fill(dark ? StepUpColors.card : .white))
        .overlay(shape.stroke(dark ? Color(argb: 0xFF3A4A6B) : Color(argb: 0xFF0E1424), lineWidth: 2))
        .padding(.horizontal, 16)
        .accessibilityIdentifier("run-start-confirm")
    }

    private var picked: some View {
        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
            .frame(width: 24, height: 24).background(Circle().fill(Stage.pickedCheck))
    }
}

/// 신발 바꾸기(안드로이드 `ShoePickV3`) — 두 칸 격자, 1초 꾹 눌러 신는다(고리가 차오름 · 진동), 짧게 누르면 안내가 흔들린다
private struct ShoePickGrid: View {
    @Environment(AppModel.self) private var model
    let shoes: [ServerSneaker]
    let current: Int64?
    let wearing: Bool
    let failed: Bool
    let onPick: (Int64) -> Void
    let onBack: () -> Void

    @State private var nudge = 0
    @State private var holding: Int64?

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onBack) {
                Image(systemName: "arrow.left").font(.system(size: 20, weight: .semibold)).foregroundStyle(StepUpColors.label).frame(width: 44, height: 44)
            }
            .accessibilityLabel(L("cd_back"))
            .accessibilityIdentifier("run-shoe-pick-back")
            Text(L("sv3a_pick_title")).ktext(24, .extraBold).foregroundStyle(StepUpColors.label).accessibilityAddTraits(.isHeader)
        }
        .padding(.trailing, 44)
        Text(L(failed ? "run_shoe_pick_failed" : "sv3a_pick_hint")).ktext(15, .medium)
            .foregroundStyle(failed ? StepUpColors.live : StepUpColors.secondaryLabel)
            .padding(.leading, 4).padding(.top, 4).padding(.bottom, 12)
            .modifier(Shake(animatableData: CGFloat(nudge)))
            .animation(.linear(duration: 0.22), value: nudge)
            .accessibilityIdentifier("run-shoe-pick-hint")
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(shoes) { shoe in card(shoe) }
        }
    }

    private func card(_ shoe: ServerSneaker) -> some View {
        let worn = shoe.id == current
        let held = holding == shoe.id
        let shape = RoundedRectangle(cornerRadius: 24)
        return VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 18).fill(ShoeGradeBadge.fill(shoe.rarity).opacity(0.14))
                ShoeImage(shoe).padding(8)
                if worn {
                    Text(L("run_shoe_pick_wearing")).ktext(13, .bold).foregroundStyle(.white).lineLimit(1)
                        .padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(StepUpColors.primary)).padding(8)
                }
                if held {
                    Circle().trim(from: 0, to: 1).stroke(StepUpColors.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90)).frame(width: 52, height: 52)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity)
                }
            }
            .aspectRatio(1.62, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            Text(model.shoes.name(shoe)).ktext(15, .bold).foregroundStyle(StepUpColors.label).lineLimit(1)
            HStack(spacing: 6) {
                ShoeGradeBadge(rarity: shoe.rarity)
                Text(verbatim: "Lv.\(shoe.level)").ktext(13, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
        .padding(12)
        .background(shape.fill(StepUpColors.card))
        .stepUpRim(shape, .surface)
        .overlay { if held { shape.stroke(StepUpColors.primary, lineWidth: 2) } }
        .scaleEffect(held ? 0.97 : 1)
        .animation(.linear(duration: 1), value: held)
        .contentShape(shape)
        .onTapGesture { nudge += 1 }
        .onLongPressGesture(minimumDuration: 1, perform: {
            holding = nil
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            onPick(shoe.id)
        }, onPressingChanged: { down in
            holding = down && !wearing ? shoe.id : nil
            if down { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        })
        .disabled(wearing)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(worn ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: L("sv3a_pick_hint")) { onPick(shoe.id) }
        .accessibilityIdentifier("run-shoe-pick-\(shoe.id)")
    }
}

/// 짧게 누르면 안내 글이 좌우로 흔들린다(안드로이드 6 · −5 · 3 · 0)
private struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        let phase = animatableData - floor(animatableData)
        let x = phase == 0 ? 0 : 6 * sin(phase * .pi * 4) * (1 - phase)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: 0))
    }
}

/// 자유러닝 시작 연출(안드로이드 `FreeRunStartStage`) — 사진 · 출발선 위 풍선 숫자(3 분홍 · 2 보라 · 1 파랑 · 0) · 끈을 잡은 스댕이(Lottie) →
/// StepUP! 로고 · 꽃가루 · 스댕이 폴짝 → 빗금 와이프로 러닝 화면을 펼친다. 기록은 "출발"을 누른 순간 이미 돌고 있다(RECORD_AT = 0).
/// 누를 곳은 없다(안드로이드도 터치를 막는다).
struct RunCountdownOverlay: View {
    let startedAt: Int64
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduced

    private static let navy = Color(argb: 0xFF061B30)
    private static let accent = Color(argb: 0xFF1450FF)
    private static let revealLead = Color(argb: 0xFF5287FF)
    private static let lineInk = Color(argb: 0xFF121826)
    private static let balloons: [(Color, Color)] = [
        (Color(argb: 0xFFF68FA0), Color(argb: 0xFFE47C90)),
        (Color(argb: 0xFF9A7BF2), Color(argb: 0xFF8566E2)),
        (Color(argb: 0xFF2A56E8), Color(argb: 0xFF2048D4)),
    ]
    private static let confettiColors = [Color(argb: 0xFFF68FA0), Color(argb: 0xFFFFD66B), Color(argb: 0xFF8AB4FF), .white, Color(argb: 0xFFB9A3FF)]

    var body: some View {
        TimelineView(.animation) { context in
            let t = Int64(context.date.timeIntervalSince1970 * 1000) - startedAt
            let since: Int64? = t >= FreeRunStartMotion.revealAt ? t - FreeRunStartMotion.revealAt : nil
            GeometryReader { proxy in
                stage(t: t, since: since, size: proxy.size)
            }
            .ignoresSafeArea()
        }
        .contentShape(Rectangle())
        .onTapGesture {}
        .accessibilityIdentifier("run-start-sequence")
        .task(id: startedAt) {
            let end = FreeRunStartMotion.revealAt + FreeRunStartMotion.revealDuration(reduced: reduced)
            let left = end - (RunController.nowMs() - startedAt)
            if left > 0 { try? await Task.sleep(for: .milliseconds(left)) }
            onDone()
        }
    }

    @ViewBuilder private func stage(t: Int64, since: Int64?, size: CGSize) -> some View {
        let w = size.width, h = size.height
        let lineY = h * 0.76
        let pupH = min(w * 0.42, h * 0.2)
        let pupBox = pupH * (1080 / 520)
        let balloonW = min(w * 0.5, h * 0.27, 210)
        let balloonH = balloonW * 1.15
        let balloonY = h * 0.31
        let digit = FreeRunStartMotion.digitAt(t)
        let launched = t >= FreeRunStartMotion.launchAt
        let countGone = t >= FreeRunStartMotion.launchAt + FreeRunStartMotion.launchMs
        let look = FreeRunStartMotion.balloon(t, reduced: reduced)
        let exit = FreeRunStartMotion.countExit(t - FreeRunStartMotion.launchAt, reduced: reduced)
        let pup = FreeRunStartMotion.pup(t, sinceReveal: since, reduced: reduced)
        let word = since.map { FreeRunStartMotion.wordmarkExit($0, reduced: reduced) }
            ?? FreeRunStartMotion.wordmarkEnter(t - FreeRunStartMotion.launchAt, reduced: reduced)
        ZStack(alignment: .topLeading) {
            // 바탕 — 남색 · 사진 · 위 그늘 · 체크 출발선
            Self.navy
            BundleArt(name: "run_start_photo", mode: .fill).frame(width: w, height: h).clipped()
            LinearGradient(stops: [.init(color: Self.navy.opacity(0.45), location: 0), .init(color: Self.navy.opacity(0), location: 0.55)],
                           startPoint: .top, endPoint: .bottom)
            Canvas { context, _ in
                let cell: CGFloat = 16
                context.fill(Path(CGRect(x: 0, y: lineY, width: w, height: cell)), with: .color(.white))
                var x = cell
                while x < w {
                    context.fill(Path(CGRect(x: x, y: lineY, width: cell, height: cell)), with: .color(Self.lineInk))
                    x += cell * 2
                }
                if !countGone {
                    // 풍선 끈 — 매듭에서 스댕이 발로
                    let half = balloonH / 2
                    let tilt = Double(look.tilt) * .pi / 180
                    let knot = CGPoint(x: w / 2 - CGFloat(sin(tilt)) * half * 0.8, y: balloonY + look.dy + CGFloat(cos(tilt)) * half)
                    let paw = CGPoint(x: w / 2, y: lineY - pupH * 0.97 - pup.hop * pupH)
                    var string = Path()
                    string.move(to: knot)
                    string.addQuadCurve(to: paw, control: CGPoint(x: (knot.x + paw.x) / 2 + 6, y: (knot.y + paw.y) / 2))
                    context.stroke(string, with: .color(.white.opacity(0.85 * exit.alpha)), lineWidth: 1.5)
                }
            }
            if !countGone {
                let tone = Self.balloons[digit == 2 ? 1 : (digit == 1 ? 2 : 0)]
                ZStack {
                    Balloon(body: tone.0, shade: tone.1)
                    Text(verbatim: "\(digit)").font(StepUpFont.number(balloonH * 0.56)).foregroundStyle(.white).offset(y: -4)
                        .accessibilityIdentifier("run-countdown-digit")
                }
                .frame(width: balloonW, height: balloonH)
                .scaleEffect(look.scale * exit.scale, anchor: UnitPoint(x: 0.5, y: 0.9))
                .rotationEffect(.degrees(Double(look.tilt)), anchor: UnitPoint(x: 0.5, y: 0.9))
                .opacity(look.alpha * exit.alpha)
                .offset(x: (w - balloonW) / 2, y: balloonY - balloonH / 2 + look.dy)
            }
            if !reduced, let p = FreeRunStartMotion.confetti(t, reduced: false) {
                Canvas { context, _ in drawConfetti(context, origin: CGPoint(x: w / 2, y: balloonY), p: p) }
            }
            let groupWidth = min(w - 48, 296)
            BundleArt(name: "run_start_wordmark")
                .frame(width: groupWidth, height: 82)
                .scaleEffect(word.scale)
                .offset(x: (w - groupWidth) / 2 + word.dx, y: balloonY - 41)
                .opacity(word.alpha)
                .accessibilityLabel(launched ? L("run_free_start_wordmark") : "")
            StartPup(happy: pup.happy, frame: pup.frame)
                .frame(width: pupBox, height: pupBox)
                .scaleEffect(x: pup.scaleX, y: pup.scaleY, anchor: UnitPoint(x: 0.5, y: 900.0 / 1080))
                .rotationEffect(.degrees(Double(pup.tilt)), anchor: UnitPoint(x: 0.5, y: 900.0 / 1080))
                .offset(x: w / 2 - pupBox * 0.5 + pup.dash * (w / 2 + pupBox / 2),
                        y: lineY + 2 - pupBox * (900.0 / 1080) - pup.hop * pupH)
                .opacity(pup.alpha)
                .accessibilityHidden(true)
        }
        .frame(width: w, height: h)
        .overlay {
            // 펼침 — 빗금 앞 띠(밝은 파랑) · 강조(파랑)
            if let since, !reduced {
                Canvas { context, size in
                    let extra: CGFloat = 12, band: CGFloat = 14
                    func edge(_ layer: FreeRunStartMotion.Layer, _ x: CGFloat) -> CGFloat {
                        FreeRunStartMotion.wipeEdge(FreeRunStartMotion.revealFraction(layer, since), x: x, width: size.width, height: size.height, extra: extra)
                    }
                    func screen(_ x: CGFloat) -> CGFloat { edge(.screen, x) }
                    func accentEdge(_ x: CGFloat) -> CGFloat { screen(x) + min(band, max(0, edge(.accent, x) - screen(x))) }
                    func lead(_ x: CGFloat) -> CGFloat { accentEdge(x) + min(band, max(0, edge(.lead, x) - edge(.accent, x))) }
                    context.fill(cover(size, extra, lead), with: .color(Self.revealLead))
                    context.fill(cover(size, extra, accentEdge), with: .color(Self.accent))
                }
            }
        }
        .mask {
            // 화면 몫이 지나간 위쪽은 지워 아래 러닝 화면이 보인다
            if let since {
                if reduced {
                    Color.black.opacity(1 - Double(FreeRunStartMotion.fraction(since, FreeRunStartMotion.reducedFadeMs)))
                } else {
                    Canvas { context, size in
                        let extra: CGFloat = 12
                        var path = Path()
                        let f = FreeRunStartMotion.revealFraction(.screen, since)
                        let y0 = FreeRunStartMotion.wipeEdge(f, x: 0, width: size.width, height: size.height, extra: extra)
                        let y1 = FreeRunStartMotion.wipeEdge(f, x: size.width, width: size.width, height: size.height, extra: extra)
                        path.move(to: CGPoint(x: -extra, y: y0))
                        path.addLine(to: CGPoint(x: size.width + extra, y: y1))
                        path.addLine(to: CGPoint(x: size.width + extra, y: size.height + extra))
                        path.addLine(to: CGPoint(x: -extra, y: size.height + extra))
                        path.closeSubpath()
                        context.fill(path, with: .color(.black))
                    }
                }
            } else {
                Color.black
            }
        }
    }

    private func cover(_ size: CGSize, _ extra: CGFloat, _ at: (CGFloat) -> CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: -extra, y: -extra))
        path.addLine(to: CGPoint(x: size.width + extra, y: -extra))
        path.addLine(to: CGPoint(x: size.width + extra, y: at(size.width)))
        path.addLine(to: CGPoint(x: -extra, y: at(0)))
        path.closeSubpath()
        return path
    }

    private func drawConfetti(_ context: GraphicsContext, origin: CGPoint, p: CGFloat) {
        let sec = p * CGFloat(FreeRunStartMotion.confettiMs) / 1000
        let fade = p < 0.7 ? 1 : 1 - (p - 0.7) / 0.3
        func noise(_ i: Int, _ salt: Int) -> CGFloat {
            let v = sin((Double(i) * 12.9898 + Double(salt) * 78.233) * 43.758) * 43_758.5453
            return CGFloat(v - floor(v))
        }
        for i in 0..<36 {
            let angle = (-90 + (Double(noise(i, 1)) - 0.5) * 170) * .pi / 180
            let speed = 260 + 420 * noise(i, 2)
            let x = origin.x + CGFloat(cos(angle)) * speed * sec
            let y = origin.y + CGFloat(sin(angle)) * speed * sec + 0.5 * 1_400 * sec * sec
            if i % 5 == 4 {
                let r: CGFloat = 8
                var heart = Path()
                heart.move(to: CGPoint(x: x, y: y + r))
                heart.addCurve(to: CGPoint(x: x, y: y - r * 0.5), control1: CGPoint(x: x - r * 1.6, y: y - r * 0.1), control2: CGPoint(x: x - r * 0.9, y: y - r * 1.4))
                heart.addCurve(to: CGPoint(x: x, y: y + r), control1: CGPoint(x: x + r * 0.9, y: y - r * 1.4), control2: CGPoint(x: x + r * 1.6, y: y - r * 0.1))
                context.fill(heart, with: .color(Self.confettiColors[0].opacity(fade)))
            } else {
                var c = context
                c.translateBy(x: x, y: y)
                c.rotate(by: .degrees(Double(noise(i, 3)) * 360 + Double(sec) * (i % 2 == 0 ? 540 : -420)))
                c.fill(Path(roundedRect: CGRect(x: -4.5, y: -8, width: 9, height: 16), cornerRadius: 3),
                       with: .color(Self.confettiColors[i % Self.confettiColors.count].opacity(fade)))
            }
        }
    }
}

/// 풍선(안드로이드 `drawBalloon`) — 그늘 타원 · 몸 · 하이라이트 · 매듭
private struct Balloon: View {
    let body_: Color
    let shade: Color

    init(body: Color, shade: Color) {
        body_ = body
        self.shade = shade
    }

    var body: some View {
        Canvas { context, size in
            let knot: CGFloat = 8
            let bw = size.width, bh = size.height - knot
            context.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: bw, height: bh)), with: .color(shade))
            context.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: bw * 0.93, height: bh * 0.94)), with: .color(body_))
            var hl = context
            hl.translateBy(x: bw * 0.27, y: bh * 0.2)
            hl.rotate(by: .degrees(-28))
            hl.translateBy(x: -bw * 0.27, y: -bh * 0.2)
            hl.fill(Path(ellipseIn: CGRect(x: bw * 0.2, y: bh * 0.1, width: bw * 0.14, height: bh * 0.2)), with: .color(.white.opacity(0.3)))
            var tip = Path()
            let cx = size.width / 2
            tip.move(to: CGPoint(x: cx, y: bh - 2))
            tip.addLine(to: CGPoint(x: cx + knot * 0.75, y: size.height))
            tip.addLine(to: CGPoint(x: cx - knot * 0.75, y: size.height))
            tip.closeSubpath()
            context.fill(tip, with: .color(shade))
        }
    }
}

/// 출발선의 스댕이 — Lottie(pup/lv4 idle_loop · touch), 진행은 시간표가 정한다
private struct StartPup: View {
    let happy: Bool
    let frame: CGFloat

    private static let idle = Bundle.main.path(forResource: "start_pup_idle", ofType: "json").flatMap { LottieAnimation.filepath($0) }
    private static let touch = Bundle.main.path(forResource: "start_pup_touch", ofType: "json").flatMap { LottieAnimation.filepath($0) }

    var body: some View {
        LottieView(animation: happy ? (Self.touch ?? Self.idle) : Self.idle)
            .currentProgress(frame)
    }
}
