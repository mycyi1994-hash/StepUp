import SwiftUI

// 내 크루 홈(안드로이드 `home/CrewHomeV3.kt`, 2026-12-01 시안 crew-06) — 크루 보기와 같은 머리 · 이번 주 숫자 · 이번 주 많이 달린 크루원 →
// "크루 달리기 열기". 채팅 · 다음 모임 · 공지 · 크루 달리기 목록 · 크루원 · 크루 관리는 "더 보기" 한 묶음.

/// 카드 안 이름 | 값 줄(안드로이드 `CrewV3Row`)
struct CrewV3RowItem: Identifiable {
    let id: String
    let label: String
    let value: String
    var accent: String? = nil
    var onClick: (() -> Void)?
}

/// 이름 | 값 줄 묶음 — 줄 사이 1pt 선 · 누르면 끝에 ›(안드로이드 `CrewV3Rows`)
struct CrewV3Rows: View {
    let rows: [CrewV3RowItem]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                if i > 0 { Rectangle().fill(ink.line).frame(height: 1) }
                line(row, ink)
            }
        }
    }

    @ViewBuilder private func line(_ row: CrewV3RowItem, _ ink: CrewV3Ink) -> some View {
        let content = HStack(spacing: 0) {
            Text(row.label).v3Text(16, ink.sub, .medium).padding(.trailing, 12)
            Text(row.value).v3Text(16, ink.label, .bold).lineLimit(1).multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
            if let accent = row.accent {
                Text(accent).v3Text(15, ink.violetText, .bold).lineLimit(1).padding(.leading, 10)
            }
            if row.onClick != nil {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(ink.faint)
                    .frame(width: 20, height: 20).padding(.leading, 6)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        if let onClick = row.onClick {
            Button(action: onClick) { content }.buttonStyle(.plain).accessibilityIdentifier(row.id)
        } else {
            content
        }
    }
}

/// 크루 홈의 동작
struct CrewHomeV3Actions {
    var onBack: () -> Void = {}
    var onMore: () -> Void = {}
    var onWeek: () -> Void = {}
    var onPerson: (String) -> Void = { _ in }
    var onChat: () -> Void = {}
    var onMeeting: (Int64) -> Void = { _ in }
    var onLobby: () -> Void = {}
    var onNotice: (Int64) -> Void = { _ in }
    var onMembers: () -> Void = {}
    var onManage: () -> Void = {}
    var onOpenRun: () -> Void = {}
    var onRetry: () -> Void = {}
}

/// 크루 홈 그림(안드로이드 `CrewHomeV3Content`)
struct CrewHomeV3Content: View {
    let card: CrewCardV3Row
    let home: CrewHomeV3Row
    let members: [CrewWeekMemberV3Row]?
    let stale: Bool
    let actions: CrewHomeV3Actions
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    CrewCoverHeaderV3(name: card.name, bg: card.bg, onBack: actions.onBack, onMore: actions.onMore)
                    Spacer().frame(height: 10)
                    CrewTitleV3(name: card.name, area: card.area, members: home.memberCount ?? card.members, level: card.level)
                    VStack(alignment: .leading, spacing: 0) {
                        if stale {
                            Button(action: actions.onRetry) {
                                Text(L("crewhome_stale")).v3Text(14, StepUpColors.live, .semibold)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer().frame(height: 16)
                        Button(action: actions.onWeek) { CrewStatsV3(cells: statCells) }.buttonStyle(.plain)
                        topMembers(ink)
                        CrewV3Label(text: L("crew3_home_more"))
                        CrewV3Card { CrewV3Rows(rows: moreRows) }
                        Spacer().frame(height: 16)
                    }
                    .padding(.horizontal, 16)
                }
            }
            PrimaryButton(title: L("crew3_open_title"), action: actions.onOpenRun)
                .accessibilityIdentifier("home-open-run")
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
        .background(ink.screen)
        .accessibilityIdentifier(home.isOwner ? "crew-home-owner" : "crew-home")
    }

    private var statCells: [(String, String)] {
        let km = home.week?.km ?? 0
        var cells: [(String, String)] = [
            (crewKmText(km), L("crew3_stat_week_km")),
            (String(home.week?.runners ?? 0), L("crew3_stat_week_runners")),
        ]
        if let percent = crewGoalPercent(goalKm: home.week?.goalKm, doneKm: km) { cells.append(("\(percent)%", L("crew3_stat_goal"))) }
        return cells
    }

    @ViewBuilder private func topMembers(_ ink: CrewV3Ink) -> some View {
        let top = Array((members ?? []).filter { ($0.km ?? 0) > 0 }.sorted { ($0.km ?? 0) > ($1.km ?? 0) }.prefix(5))
        if !top.isEmpty {
            CrewV3Label(text: L("crew3_week_top"))
            CrewV3Card {
                ForEach(Array(top.enumerated()), id: \.element.id) { i, member in
                    if i > 0 { Rectangle().fill(ink.line).frame(height: 1).padding(.horizontal, 20) }
                    memberRow(member, ink)
                }
            }
        }
    }

    private func memberRow(_ member: CrewWeekMemberV3Row, _ ink: CrewV3Ink) -> some View {
        Button { actions.onPerson(member.userId) } label: {
            HStack(spacing: 0) {
                CrewPersonDot(key: member.userId, size: 46)
                Spacer().frame(width: 16)
                Text(member.name ?? "").v3Text(17, ink.label, .bold).lineLimit(1)
                if member.userId == home.ownerId {
                    Text(L("crew3_leader")).v3Text(12, .white, .bold)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Capsule().fill(CrewV3.violet))
                        .padding(.leading, 8)
                }
                Spacer(minLength: 0)
                Text(L("crew3_km", crewKmText(member.km ?? 0))).v3Number(19, ink.label)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(minHeight: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var moreRows: [CrewV3RowItem] {
        var rows: [CrewV3RowItem] = [
            CrewV3RowItem(id: "home-chat", label: L("chat_row_crew_chat"), value: (home.unread ?? 0) > 0 ? String(home.unread ?? 0) : "",
                          onClick: actions.onChat),
        ]
        if let meeting = home.meeting {
            rows.append(CrewV3RowItem(id: "home-meeting", label: L("crewhome_next"), value: meeting.title ?? "",
                                      onClick: { actions.onMeeting(meeting.id) }))
        }
        rows.append(CrewV3RowItem(id: "home-lobby", label: L("crew3_runs_title"), value: "", onClick: actions.onLobby))
        if let notice = home.notice {
            rows.append(CrewV3RowItem(id: "home-notice", label: L("crew3_notice"), value: notice.title ?? "", onClick: { actions.onNotice(notice.id) }))
        }
        rows.append(CrewV3RowItem(id: "home-members", label: L("crew_detail_members"), value: L("crew3_members_n", home.memberCount ?? card.members),
                                  onClick: actions.onMembers))
        if home.isOwner {
            rows.append(CrewV3RowItem(id: "home-manage", label: L("crewhome_menu_manage"), value: "", onClick: actions.onManage))
        }
        return rows
    }
}

// MARK: - 서버를 붙인 크루 홈

/// 크루 홈 — 크루 한 장(`crew_feed`) · 요약(`crew_home`) · 이번 주(`crew_week`)를 읽어 그린다(안드로이드 `CrewHomeScreen` 의 V3 갈래)
struct CrewHomeV3Screen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String
    let onRoute: (TogetherRoute) -> Void
    let onOpenRun: (CrewRow) -> Void

    @State private var card: CrewCardV3Row?
    @State private var home: CrewHomeV3Row?
    @State private var members: [CrewWeekMemberV3Row]?
    @State private var stale = false
    @State private var failed = false
    @State private var menu = false
    @State private var confirmLeave = false

    var body: some View {
        Group {
            if let card, let home {
                CrewHomeV3Content(card: card, home: home, members: members, stale: stale, actions: actions)
            } else if failed {
                VStack(spacing: 16) {
                    CrewV3Top(title: feed.crew(crewId)?.name ?? "", onBack: { dismiss() })
                    Spacer()
                    RetryRow(titleKey: "crew5_rooms_failed") { Task { await load() } }
                    Spacer()
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .sheet(isPresented: $menu) { menuSheet.presentationDetents([.medium]).presentationBackground(RunTone.sheet) }
        .confirmationDialog(L("crew_leave_title", card?.name ?? ""), isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(L("community_leave_crew"), role: .destructive) {
                Task { if let crew = feed.crew(crewId), await feed.leave(crew) { dismiss() } }
            }
            Button(L("common_cancel"), role: .cancel) {}
        } message: {
            Text(L("crew_leave_body"))
        }
    }

    private var actions: CrewHomeV3Actions {
        CrewHomeV3Actions(
            onBack: { dismiss() }, onMore: { menu = true }, onWeek: { onRoute(.crewWeek(crewId)) }, onPerson: { onRoute(.crewPerson(crewId, $0)) },
            onChat: { onRoute(.chat(crewId)) }, onMeeting: { onRoute(.crewMeeting($0)) }, onLobby: { onRoute(.crewRooms(crewId)) },
            onNotice: { _ in onRoute(.chat(crewId)) }, onMembers: { onRoute(.crewMembers(crewId)) }, onManage: { onRoute(.manageV3(crewId)) },
            onOpenRun: { if let crew = feed.crew(crewId) { onOpenRun(crew) } }, onRetry: { Task { await load() } })
    }

    /// ⋯ — 크루 소개 · 크루원 보기 · 크루 게시판 · 같이 달리기 · 크루 관리 · 크루 나가기(안드로이드 `HomeMenuSheet`)
    private var menuSheet: some View {
        RunSheetPanel(onClose: { menu = false }) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("crewhome_bar")).v3Text(21, RunTone.label, .extraBold).frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(height: 12)
                CrewV3Rows(rows: menuRows)
            }
        }
    }

    private var menuRows: [CrewV3RowItem] {
        var rows: [CrewV3RowItem] = [
            CrewV3RowItem(id: "home-menu-intro", label: L("crewhome_menu_intro"), value: "", onClick: { menu = false; onRoute(.crewInfo(crewId)) }),
            CrewV3RowItem(id: "home-menu-members", label: L("crewhome_menu_members"), value: L("crewhome_menu_count", home?.memberCount ?? 0),
                          onClick: { menu = false; onRoute(.crewMembers(crewId)) }),
            CrewV3RowItem(id: "home-menu-board", label: L("crewhome_menu_board"), value: "", onClick: { menu = false; onRoute(.board(crewId)) }),
            CrewV3RowItem(id: "home-menu-lobby", label: L("crewhome_menu_lobby"), value: "", onClick: { menu = false; onRoute(.crewRooms(crewId)) }),
        ]
        if home?.isOwner == true {
            rows.append(CrewV3RowItem(id: "home-menu-manage", label: L("crewhome_menu_manage"), value: "",
                                      onClick: { menu = false; onRoute(.manageV3(crewId)) }))
        } else {
            rows.append(CrewV3RowItem(id: "home-menu-leave", label: L("crew_menu_leave"), value: "",
                                      onClick: { menu = false; confirmLeave = true }))
        }
        return rows
    }

    private func load() async {
        let server = model.together.server
        do {
            let nextCard = try await server.crewCard(crewId)
            let nextHome = try await server.crewHome(crewId)
            card = nextCard
            home = nextHome
            stale = false
            failed = nextCard == nil
        } catch {
            if home == nil { failed = true } else { stale = true }
        }
        if let week = try? await server.crewWeek(crewId) { members = week.members }
    }
}
