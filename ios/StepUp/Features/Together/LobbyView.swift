import SwiftUI

/// 대기실(번개 · 크루 같은 틀) — 안드로이드 `FlashLobbyV3` · `CrewLobbyV3` 의 줄을 옮겼다.
/// 언제 · 어디서 · 남은 시간 · 들어온 사람(준비 · 고른 거리) · 거리 고르기(번개) · 준비 완료 · 진행자 출발(만나서 크루 방) · 나가기.
/// 출발 · 러닝 켜기는 [PartyStore] 가 한다(이 화면이 떠 있지 않아도).
struct LobbyView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmLeave = false

    private var party: PartyStore { model.together }
    private static let goals = [3, 5, 7, 10]

    var body: some View {
        // 번개러닝 대기실은 안드로이드 FlashLobbyV3 모양(LobbyFlashV3.swift)
        if party.kind == .flash {
            FlashLobbyV3Screen()
        } else if party.state?.isRemote == true {
            // 크루 랜선 대기실은 안드로이드 CrewRemoteLobby 모양(LobbyCrewV3.swift)
            CrewRemoteLobbyV3Screen()
        } else if party.state != nil {
            // 크루 만나서 방 · 현장 대기실(LobbyMeetV3.swift)
            CrewMeetLobbyV3Screen()
        } else {
            crewBody
        }
    }

    private var crewBody: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if party.offline {
                        Text(L("crew5_lobby_offline"))
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.live)
                    }
                    if let state = party.state {
                        infoCard(state)
                        if party.kind == .crew, state.status == "LOBBY" {
                            LobbyCrewRows(state: state)
                        }
                        if party.kind == .flash, let me = state.me {
                            goalPicker(me)
                        }
                        members(state)
                        if state.needTwo == true {
                            Text(L("fxc_need_two")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                        } else if party.kind == .flash, state.status == "LOBBY" {
                            Text(L(state.people.count > 1 ? "tb2_flash_early_soon" : "tb2_flash_solo_soon"))
                                .stepUpText(StepUpType.caption)
                                .foregroundStyle(StepUpColors.secondaryLabel)
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.bottom, 24)
            }
            .safeAreaInset(edge: .bottom) { actions.padding(.horizontal, StepUpMetrics.gutter).padding(.bottom, 8) }
            .background(StepUpColors.background.ignoresSafeArea())
            .navigationTitle(party.kind == .flash ? L("tv3_flash_label") : party.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("crew3_leave")) { confirmLeave = true }
                }
            }
            .confirmationDialog(L("crew3_leave_title"), isPresented: $confirmLeave, titleVisibility: .visible) {
                Button(L("crew3_leave"), role: .destructive) { Task { await party.leave() } }
                Button(L("crew3_stay"), role: .cancel) {}
            } message: {
                if party.kind == .crew {
                    Text(L(party.state?.iAmHost == true ? "crew3_leave_host_body" : "crew3_leave_body"))
                }
            }
        }
    }

    // MARK: - 머리

    @ViewBuilder private var header: some View {
        if let state = party.state {
            VStack(alignment: .leading, spacing: 6) {
                if let left = party.untilStartMs {
                    Text(left > 0 ? TogetherTime.countdown(left) : L("tv3_starting_now"))
                        .stepUpText(StepUpType.numberCard)
                        .foregroundStyle(StepUpColors.label)
                    if left > 0 {
                        Text(L("tv3_to_go")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                    }
                } else if let plan = state.planAt.flatMap(ServerTime.ms) {
                    Text(TogetherTime.startLine(meetAt: plan, now: party.now))
                        .stepUpText(StepUpType.section)
                        .foregroundStyle(StepUpColors.label)
                } else {
                    Text(L("run_cr_waiting_start"))
                        .stepUpText(StepUpType.section)
                        .foregroundStyle(StepUpColors.label)
                }
                Text(L("tv3_ready_count", state.readyCount, state.people.count))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            .padding(.top, 8)
        }
    }

    private func infoCard(_ state: PartyStateRow) -> some View {
        TogetherCard {
            row(L("crew3_row_when"), whenText(state))
            if state.isRemote {
                row(L("crew3_row_place"), L("d26_room_remote_line"))
            } else if let place = state.meetPlace, !place.isEmpty {
                row(L("crew3_row_place"), place)
            }
            if let course = state.courseName, !course.isEmpty {
                row(L("crew3_row_course"), L("crew3_course_value", course, String(format: "%.1f", state.courseKm ?? 0)))
            }
            if let capacity = state.capacity {
                row(L("crew3_row_capacity"), L("crew3_count_of", state.people.count, capacity))
            }
        }
    }

    private func whenText(_ state: PartyStateRow) -> String {
        if let plan = state.planAt.flatMap(ServerTime.ms) { return TogetherTime.startLine(meetAt: plan, now: party.now) }
        if let starts = state.startsAt.flatMap(ServerTime.ms) { return TogetherTime.clock(starts) }
        return L("crew3_waiting_crew")
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                .frame(width: 64, alignment: .leading)
            Text(value).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.label)
            Spacer(minLength: 0)
        }
    }

    // MARK: - 거리 · 사람

    private func goalPicker(_ me: PartyMemberRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("tv3_pick_km")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
            HStack(spacing: 8) {
                ForEach(Self.goals, id: \.self) { km in
                    let picked = me.goalKm == km
                    Button {
                        Task { await party.setGoal(km) }
                    } label: {
                        Text("\(km)\(L("tv3_km"))")
                            .stepUpText(StepUpType.smallButton)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .foregroundStyle(picked ? StepUpColors.onPrimary : StepUpColors.label)
                            .background(Capsule().fill(picked ? StepUpColors.primary : StepUpColors.fill))
                    }
                    .buttonStyle(PressScale())
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
            }
        }
    }

    private func members(_ state: PartyStateRow) -> some View {
        TogetherCard {
            ForEach(state.people) { member in
                HStack(spacing: 8) {
                    Image(systemName: member.isReady ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(member.isReady ? StepUpColors.success : StepUpColors.tertiaryLabel)
                    Text(member.me ? L("crew3_me") : (member.name ?? ""))
                        .stepUpText(StepUpType.rowTitle)
                        .foregroundStyle(StepUpColors.label)
                    if member.host {
                        Text(L("crew3_host")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.accentText)
                    }
                    Spacer()
                    if let km = member.goalKm {
                        Text(L("tv3_going", km)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                    } else if !member.isReady {
                        Text(L("run_cr_not_ready")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.tertiaryLabel)
                    }
                }
            }
        }
    }

    // MARK: - 버튼

    @ViewBuilder private var actions: some View {
        if let state = party.state, state.status == "LOBBY", let me = state.me {
            let hostStarts = party.kind == .crew && state.iAmHost && !state.isAuto
            if hostStarts && me.isReady {
                // 만나서 크루 방 — 진행자가 준비한 사람들과 출발(준비 2명 이상 — 서버가 본다)
                PrimaryButton(title: L("run_cr_start_n", state.readyCount), state: party.busy ? .loading : (state.readyCount >= 2 ? .idle : .disabled)) {
                    Task { await party.hostStart() }
                }
            } else {
                PrimaryButton(title: L(me.isReady ? "run_cr_ready" : "tv3_ready"), arrow: false,
                              systemImage: me.isReady ? "checkmark" : nil) {
                    Task { await party.setReady(!me.isReady) }
                }
            }
        }
    }
}
