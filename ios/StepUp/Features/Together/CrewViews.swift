import SwiftUI

// MARK: - 크루 칸

/// 크루 칸 — 내 크루 · 크루 찾기(가입 · 신청)
struct CrewTabList: View {
    let feed: TogetherFeed
    let onOpenCrew: (String) -> Void
    @State private var making = false

    var body: some View {
        List {
            if feed.crewsLoad == .failed {
                RetryRow(titleKey: "crew3_find_failed") { Task { await feed.refreshCrews() } }
            }
            if !feed.myCrews.isEmpty {
                Section {
                    ForEach(feed.myCrews) { crew in
                        NavigationLink(value: TogetherRoute.crew(crew.id)) { CrewRowView(crew: crew) }
                            .listRowBackground(Color.clear)
                    }
                } header: {
                    Text(L("crew3_my_crew")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
                }
            }
            Section {
                if feed.otherCrews.isEmpty, feed.crewsLoad == .loaded {
                    Text(L("crew3_find_empty"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                        .listRowBackground(Color.clear)
                }
                ForEach(feed.otherCrews) { crew in
                    HStack {
                        CrewRowView(crew: crew)
                        Spacer(minLength: 8)
                        if crew.isRequested {
                            Text(L("crew3_applied"))
                                .stepUpText(StepUpType.caption)
                                .foregroundStyle(StepUpColors.secondaryLabel)
                        } else {
                            Button(crew.joinPolicy == "OPEN" ? L("crew_join_now_button") : L("crew_apply")) {
                                Task { await feed.join(crew) }
                            }
                            .stepUpText(StepUpType.smallButton)
                            .buttonStyle(.bordered)
                            .tint(StepUpColors.primary)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
            } header: {
                Text(L("d26_find_crew")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { await feed.refreshCrews() }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: L("crew3_make"), arrow: false, systemImage: "plus") { making = true }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.bottom, 12)
        }
        .sheet(isPresented: $making) {
            CrewMakeView(feed: feed) { id in onOpenCrew(id) }
        }
    }
}

private struct CrewRowView: View {
    let crew: CrewRow

    var body: some View {
        HStack(spacing: 12) {
            CrewFace(name: crew.name, bg: crew.bg)
            info
        }
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(crew.name)
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
            Text(subtitle)
                .stepUpText(StepUpType.rowSubtitle)
                .foregroundStyle(StepUpColors.secondaryLabel)
                .lineLimit(2)
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String {
        var parts = [L("crew3_members_n", crew.members)]
        if let area = crew.area, !area.isEmpty { parts.append(area) }
        if let tagline = crew.tagline, !tagline.isEmpty { parts.append(tagline) }
        return parts.joined(separator: ", ")
    }
}

// MARK: - 크루 홈

/// 크루 홈 — 오늘 크루 체력 · 열린 대기실(골라서 들어가기) · 크루 달리기 열기 · 게시판 · 크루원
struct CrewHomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String

    @State private var today: CrewRunTodayRow?
    @State private var rooms: PartyRoomsRow?
    @State private var roster: [CrewMemberRow] = []
    @State private var roomsFailed = false
    @State private var creating = false
    @State private var confirmLeave = false

    private var crew: CrewRow? { feed.crew(crewId) }
    private var name: String { crew?.name ?? "" }

    var body: some View {
        List {
            Section {
                TogetherCard {
                    Text(L("crew_run_pool_title")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                    Text(poolLine).stepUpText(StepUpType.numberRow).foregroundStyle(StepUpColors.label)
                    Text(L(today?.mine?.usedToday == true ? "crew_run_done" : "crew_run_pool_sub"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                .listRowBackground(Color.clear)
            }
            Section {
                if roomsFailed {
                    RetryRow(titleKey: "crew5_rooms_failed") { Task { await load() } }
                } else if rooms?.doneToday == true {
                    Text(L("crew5_rooms_done_today"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                        .listRowBackground(Color.clear)
                }
                let list = TogetherRules.orderedRooms(rooms?.rooms ?? [])
                if list.isEmpty, rooms != nil {
                    Text(L("crew3_no_rooms"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                        .listRowBackground(Color.clear)
                }
                ForEach(list) { room in
                    RoomRow(room: room) {
                        Task { await model.together.openCrewRoom(crewId: crewId, crewName: name, partyId: room.id) }
                    }
                }
            } header: {
                Text(L("crew3_runs_title")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
            }
            Section {
                NavigationLink(value: TogetherRoute.board(crewId)) {
                    Text(L("crew_board")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                }
                .listRowBackground(Color.clear)
                if crew?.isJoined == true {
                    NavigationLink(value: TogetherRoute.chat(crewId)) {
                        Text(L("crewhome_chat")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                    }
                    .listRowBackground(Color.clear)
                }
                if crew?.isOwner == true {
                    NavigationLink(value: TogetherRoute.manage(crewId)) {
                        HStack {
                            Text(L("crew_manage_button")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                            if let pending = crew?.pendingCount, pending > 0 {
                                Spacer()
                                Text("\(pending)")
                                    .stepUpText(StepUpType.caption)
                                    .foregroundStyle(StepUpColors.onPrimary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(StepUpColors.primary))
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                }
            }
            Section {
                ForEach(roster) { member in
                    HStack {
                        Text(member.name ?? "").stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                        if member.role == "OWNER" {
                            Text(L("crewhome_members_owner")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.accentText)
                        }
                        Spacer()
                        if let km = member.weekKm, km > 0 {
                            Text(L("crew3_km", String(format: "%.1f", km)))
                                .stepUpText(StepUpType.caption)
                                .foregroundStyle(StepUpColors.secondaryLabel)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
            } header: {
                Text(L("crew_members_title")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: L("crew3_open_title"), state: rooms?.doneToday == true ? .disabled : .idle) { creating = true }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.bottom, 8)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(L("community_leave_crew"), role: .destructive) { confirmLeave = true }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .confirmationDialog(L("crew_leave_title", name), isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(L("community_leave_crew"), role: .destructive) {
                Task {
                    if let crew, await feed.leave(crew) { dismiss() }
                }
            }
            Button(L("common_cancel"), role: .cancel) {}
        } message: {
            Text(L("crew_leave_body"))
        }
        .sheet(isPresented: $creating) {
            CrewRoomCreateView(crewId: crewId, crewName: name)
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private var poolLine: String {
        guard let pool = today?.pool, let remaining = pool.remaining, let total = pool.total else { return "—" }
        return L("crew_run_pool_value", String(format: "%.0f", remaining), String(format: "%.0f", total))
    }

    private func load() async {
        let server = model.together.server
        today = try? await server.crewRunToday(crewId)
        do {
            rooms = try await server.partyRooms(crewId)
            roomsFailed = false
        } catch {
            roomsFailed = rooms == nil
        }
        if let list = try? await server.crewRoster(crewId) { roster = list }
    }
}

private struct RoomRow: View {
    let room: PartyRoomRow
    let onJoin: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(room.name ?? L(room.isRemote ? "crew3_mode_remote" : "crew3_mode_meet"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                Text(subtitle)
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Button(L(room.isMine ? "crew3_in_room" : "crew3_join"), action: onJoin)
                .stepUpText(StepUpType.smallButton)
                .buttonStyle(.borderedProminent)
                .tint(StepUpColors.primary)
                .disabled(!room.isMine && (room.isFull || room.kicked == true))
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.clear)
    }

    private var subtitle: String {
        var parts: [String] = [L(room.isRemote ? "crew3_mode_remote_short" : "crew3_mode_meet_short")]
        if let plan = room.planAt.flatMap(ServerTime.ms) { parts.append(TogetherTime.startLine(meetAt: plan, now: RunController.nowMs())) }
        if !room.isRemote, let place = room.meetPlace, !place.isEmpty { parts.append(place) }
        parts.append(L("crew3_count_short", room.count, room.cap))
        return parts.joined(separator: ", ")
    }
}

// MARK: - 크루 달리기 열기

/// 크루 달리기 열기 — 만나서 / 랜선 · 만나는 곳 · 출발 시각 · 정원(코스는 자유 코스 — 코스 고르기 · 그리기는 아직)
struct CrewRoomCreateView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let crewId: String
    let crewName: String

    @State private var remote = false
    @State private var place = ""
    @State private var when = Date().addingTimeInterval(30 * 60)
    @State private var capacity = 10
    /// 요청 번호 — 답을 잃고 다시 눌러도 방은 하나
    @State private var request = UUID().uuidString
    @State private var sending = false

    var body: some View {
        NavigationStack {
            Form {
                Section(L("crew3_open_how")) {
                    Picker(L("crew3_open_how"), selection: $remote) {
                        Text(L("crew3_mode_meet")).tag(false)
                        Text(L("crew3_mode_remote")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    Text(L(remote ? "crew3_mode_remote_sub" : "crew3_mode_meet_sub"))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                if !remote {
                    Section(L("crew3_row_place")) {
                        TextField(L("post_field_place_hint"), text: $place)
                    }
                }
                Section(L("crew3_row_time")) {
                    DatePicker(L("crew3_time_title"), selection: $when,
                               in: Date()...Date().addingTimeInterval(14 * 24 * 3600))
                }
                Section(L("crew3_row_capacity")) {
                    Stepper(L("crew3_capacity_upto", capacity), value: $capacity, in: 2...20)
                }
            }
            .navigationTitle(L("crew3_open_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("common_cancel")) { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: L("crew3_open_submit"), state: sending ? .loading : (canSubmit ? .idle : .disabled)) {
                    sending = true
                    Task {
                        let planAt = Int64(when.timeIntervalSince1970 * 1000)
                        let ok = await model.together.createCrewRoom(
                            crewId: crewId, crewName: crewName, remote: remote,
                            meetPlace: place.trimmingCharacters(in: .whitespacesAndNewlines), planAt: planAt,
                            capacity: capacity, request: request)
                        sending = false
                        if ok { dismiss() }
                    }
                }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.bottom, 8)
            }
        }
    }

    private var canSubmit: Bool {
        remote || !place.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - 크루 러닝 결과

/// 끝낸 크루 러닝의 서버 결과 — 확정 전에는 숫자를 보이지 않는다
struct CrewRunResultCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let party = model.together
        TogetherCard {
            HStack {
                Text(party.crewResult?.crewName ?? party.title)
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                Spacer()
                Button { party.dismissResult() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel(L("common_close"))
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            if let result = party.crewResult, TogetherRules.showsReward(result), let total = result.reward?.total {
                Text(L("run_cr_result_points")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                Text(String(format: "%.1f SUP", total)).stepUpText(StepUpType.numberRow).foregroundStyle(StepUpColors.label)
                if let n = result.participants, n > 0 {
                    Text(L("crew3_people_n", n)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                }
            } else if party.crewResult?.settled == true {
                Text(L("crew_result_not_crew")).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
            } else if party.resultPending {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(L("finish_pending_short")).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
        }
    }
}
