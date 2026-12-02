import SwiftUI

// 크루 랜선 대기실(안드로이드 `walk/CrewLobbyV3.kt` 의 `CrewRemoteLobby`, 2026-12-01 시안 crewopen-02) —
// 머리(← · "퇴근런 크루, 랜선" / 방 이름 · ⋯) · 전국 지도(내 자리 스댕이 · 크루원은 고른 거리 알약) · 보라 남은 시간 카드 · 스댕이 트랙 거리 배번 → 준비 완료.
// 출발은 서버가 정해 둔 시각에 저절로(진행자 출발 버튼 없음). 3분 안에 준비하지 않으면 서버가 뺀다(경고 글 없음 — 줄어드는 막대만).

private let crewReadyGreen = tvHex(0xFF22A45D)
private let crewReadyGreenText = tvHex(0xFF1B8A4C)

/// 크루 화면 머리 — ←(또는 ✕) · 위 작은 보라 글 · 제목 · 오른쪽 하나(안드로이드 `CrewV3Top(kicker, action)`)
struct CrewV3TopBar<Action: View>: View {
    let title: String
    var kicker: String? = nil
    var close = false
    let onBack: (() -> Void)?
    @ViewBuilder var action: () -> Action
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        HStack(spacing: 0) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: close ? "xmark" : "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(ink.label)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L(close ? "common_close" : "cd_back"))
            } else {
                Spacer().frame(width: 12)
            }
            VStack(alignment: .leading, spacing: 0) {
                if let kicker { Text(kicker).v3Text(14, ink.violetText, .bold).lineLimit(1) }
                Text(title).v3Text(22, ink.label, .extraBold, 1.25).lineLimit(1).accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 6)
            action()
        }
        .padding(.leading, 4)
        .padding(.trailing, 8)
        .frame(minHeight: 64)
    }
}

/// 머리 오른쪽 둥근 아이콘 버튼(안드로이드 `CrewV3IconButton(filled)`)
struct CrewV3IconButtonV3: View {
    let systemImage: String
    let label: String
    var filled = true
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        Button(action: action) {
            Image(systemName: systemImage).font(.system(size: 20, weight: .bold)).foregroundStyle(ink.label)
                .frame(width: 48, height: 48)
                .background(Circle().fill(filled ? ink.card : .clear))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 보라 남은 시간 카드 — 점 무늬 · 큰 시간 · 글 · 오른쪽 · 막대(안드로이드 `CrewCountdownCard`)
struct CrewCountdownCardV3<Trailing: View>: View {
    let clock: String
    let caption: String
    var fraction: Double?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                HStack(alignment: .bottom, spacing: 10) {
                    Text(clock).v3Number(52, .white)
                    Text(caption).v3Text(19, Color.white.opacity(0.92), .bold).padding(.bottom, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing()
            }
            if let fraction {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.28)).frame(width: geo.size.width * 0.78)
                        RoundedRectangle(cornerRadius: 4).fill(Color.white).frame(width: geo.size.width * 0.78 * min(1, max(0, fraction)))
                    }
                }
                .frame(height: 7)
                .padding(.top, 10)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .background(shape.fill(CrewV3.violet))
        .overlay(CrewDotsV3().clipShape(shape))
        .padding(.bottom, 5)
        .background(shape.fill(CrewV3.violetDeep))
    }
}

/// 옅은 점 무늬(흰 8%)
private struct CrewDotsV3: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 18
            var y = step / 2
            while y < size.height {
                var x = step / 2
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x - 2.2, y: y - 2.2, width: 4.4, height: 4.4)), with: .color(.white.opacity(0.08)))
                    x += step
                }
                y += step
            }
        }
        .allowsHitTesting(false)
    }
}

/// "02:14" — 한 시간 넘으면 시:분:초(안드로이드 `clockText`)
func crewClockText(_ leftMs: Int64) -> String {
    let s = (max(0, leftMs) + 999) / 1000
    let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
    return h > 0 ? String(format: "%lld:%02lld:%02lld", h, m, sec) : String(format: "%02lld:%02lld", m, sec)
}

/// 배번 모양 버튼 — 위 두 모서리 구멍 · 아래 두께, 고르면 보라(안드로이드 `CrewV3Bib`)
struct CrewBibV3: View {
    let top: String
    let bottom: String?
    let selected: Bool
    var numeric = false
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let shape = RoundedRectangle(cornerRadius: 18)
        let face: Color = selected ? ink.violet : ink.card
        let edge: Color = selected ? CrewV3.violetDeep : (ink.dark ? tvHex(0xFF0A1020) : tvHex(0xFFD9DCE6))
        let fg: Color = selected ? .white : ink.label
        let sub: Color = selected ? Color.white.opacity(0.92) : ink.sub
        let hole: Color = selected ? Color.white.opacity(0.55) : ink.faint.opacity(0.6)
        Button(action: action) {
            VStack(spacing: 0) {
                if numeric { Text(top).v3Number(30, fg).lineLimit(1) } else { Text(top).v3Text(20, fg, .extraBold, 1.2).lineLimit(1) }
                if let bottom { Text(bottom).v3Text(13, sub, .semibold, 1.2).lineLimit(1) }
            }
            .padding(.top, 12).padding(.bottom, 11).padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 73)
            .background(shape.fill(face))
            .overlay(shape.inset(by: 0.5).stroke(selected ? Color.clear : ink.line, lineWidth: 1))
            .overlay(alignment: .topLeading) { Circle().fill(hole).frame(width: 6, height: 6).padding(.leading, 9).padding(.top, 8) }
            .overlay(alignment: .topTrailing) { Circle().fill(hole).frame(width: 6, height: 6).padding(.trailing, 9).padding(.top, 8) }
            .padding(.bottom, 5)
            .background(shape.fill(edge))
        }
        .buttonStyle(.plain)
        .accessibilityLabel([top, bottom].compactMap { $0 }.joined(separator: " "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 스댕이 트랙 위 거리 배번 — 고른 거리를 말풍선으로(안드로이드 `GoalScene`)
struct CrewGoalSceneV3: View {
    let goal: Int?
    let enabled: Bool
    let onGoal: (Int) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                PupFace(size: 70, ring: .white, ringWidth: 4)
                Text(goal.map { L("crew3_goal_say", $0) } ?? L("crew3_goal_ask")).v3Text(17, ink.violet, .extraBold)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(Capsule().fill(Color.white))
            }
            .frame(maxWidth: .infinity)
            Spacer().frame(height: 14)
            HStack(spacing: 8) {
                ForEach(flashGoalKmsV3, id: \.self) { km in
                    CrewBibV3(top: String(km), bottom: "km", selected: goal == km, numeric: true) { if enabled { onGoal(km) } }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .background { TrackScene().scaledToFill() }
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .accessibilityIdentifier("crew3-goal")
    }
}

/// 지도 아래 크루원 한 명 — 얼굴 · 이름 · 고른 거리(준비하면 초록 테)(안드로이드 `MemberGoalPill`)
private struct MemberGoalPillV3: View {
    let person: FlashLobbyPersonV3
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let label: String = person.goalKm.map { L("crew3_name_goal", person.name, $0) } ?? person.name
        HStack(spacing: 6) {
            CrewPersonDot(key: person.id, size: 28, border: person.ready ? crewReadyGreen : .white)
            Text(label).v3Text(13, person.ready ? crewReadyGreenText : ink.label, .bold).lineLimit(1)
        }
        .padding(.leading, 4).padding(.trailing, 12).padding(.vertical, 4)
        .background(Capsule().fill(ink.dark ? tvHex(0xEE0F1829) : Color.white))
    }
}

/// 랜선 대기실 그림(상태 없음 — 캡처도 이것)
struct CrewRemoteLobbyV3Content: View {
    let crewName: String
    let roomName: String
    let people: [FlashLobbyPersonV3]
    let here: GeoPoint?
    let leftMs: Int64
    let fraction: Double?
    let myGoal: Int?
    /// 준비 버튼: 0 준비 · 1 준비함(다시 누르면 풂) · 2 막힘
    let readyState: Int
    let deadline: Double?
    let notice: String?
    var onBack: () -> Void = {}
    var onMenu: () -> Void = {}
    var onReady: () -> Void = {}
    var onCancelReady: () -> Void = {}
    var onGoal: (Int) -> Void = { _ in }
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            CrewV3TopBar(title: roomName, kicker: L("crew3_kicker_remote", crewName), onBack: onBack) {
                CrewV3IconButtonV3(systemImage: "ellipsis", label: L("crew3_menu"), action: onMenu)
            }
            ScrollView {
                VStack(spacing: 0) {
                    CrewV3Card { mapPart(ink) }
                    Spacer().frame(height: 14)
                    countdown
                    Spacer().frame(height: 14)
                    CrewGoalSceneV3(goal: myGoal, enabled: readyState != 2, onGoal: onGoal)
                    Spacer().frame(height: 6)
                }
                .padding(.horizontal, 16)
            }
            VStack(spacing: 6) {
                if let deadline { ReadyDeadlineBarV3(fraction: deadline, color: CrewV3.violet) }
                readyButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .background(ink.screen)
        .overlay(alignment: .top) {
            if let notice {
                Text(L(notice)).v3Text(15, .white, .semibold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18).padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 18).fill(tvHex(0xF21A2340)))
                    .padding(.horizontal, 16).padding(.top, 72)
            }
        }
        .accessibilityIdentifier("party-lobby")
    }

    private func mapPart(_ ink: CrewV3Ink) -> some View {
        let height: CGFloat = min(380, max(240, UIScreen.main.bounds.height * 0.40))
        let others = people.filter { !$0.me }
        let meLabel: String = myGoal.map { L("crew3_me_goal", $0) } ?? L("crew3_me")
        return CrewV3MapBox(center: nil, focus: crewKoreaSpan, edge: 12, projected: { projection in
            AnyView(meMarker(projection, label: meLabel, ink: ink))
        }) {
            if !others.isEmpty {
                CrewFlowLayoutV3(spacing: 6) {
                    ForEach(others.prefix(8)) { MemberGoalPillV3(person: $0) }
                    if others.count > 8 { CrewMapPill(text: "+\(others.count - 8)") }
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
        .frame(height: height)
    }

    /// 내 자리 — 스댕이 얼굴 · 이름표(안드로이드 `drawPupAt`)
    @ViewBuilder private func meMarker(_ projection: CrewMapProjection, label: String, ink: CrewV3Ink) -> some View {
        if let here {
            let at = projection.screen(here)
            ZStack {
                PupFace(size: 64, ring: StepUpColors.primary, ringWidth: 4).frame(width: 72, height: 72).position(at)
                Text(label).v3Text(13, ink.label, .bold)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(ink.dark ? tvHex(0xEE0F1829) : Color.white))
                    .fixedSize()
                    .position(x: at.x, y: at.y + 32 + 8 + 12)
            }
            .frame(width: projection.size.width, height: projection.size.height)
        }
    }

    private var countdown: some View {
        let ready = people.filter(\.ready)
        return CrewCountdownCardV3(clock: crewClockText(leftMs), caption: L(leftMs > 0 ? "crew3_until_start" : "crew3_starting"),
                                   fraction: fraction) {
            VStack(alignment: .trailing, spacing: 6) {
                if !ready.isEmpty { CrewFaceStack(keys: ready.map(\.id), size: 30, max: 3) }
                Text(L("crew3_ready_of", ready.count, people.count)).v3Text(15, .white, .bold)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(Capsule().fill(Color.white.opacity(0.18)))
            }
        }
    }

    @ViewBuilder private var readyButton: some View {
        switch readyState {
        case 1: PrimaryButton(title: L("crew3_ready"), arrow: false, systemImage: "checkmark", action: onCancelReady)
        case 2: PrimaryButton(title: L("crew3_ready"), state: .disabled, action: {})
        default: PrimaryButton(title: L("crew3_ready"), action: onReady)
        }
    }
}

/// [PartyStore] 의 지금 크루 랜선 대기실을 그린다
struct CrewRemoteLobbyV3Screen: View {
    @Environment(AppModel.self) private var model
    @State private var locator = StoryLocator()
    @State private var confirmLeave = false

    private var party: PartyStore { model.together }

    var body: some View {
        let state = party.state
        let me = state?.me
        let lobby = state?.status == "LOBBY"
        let serverNow = party.now + party.offset
        let plan = state?.planAt.flatMap(ServerTime.ms) ?? 0
        let opened = state?.createdAt.flatMap(ServerTime.ms) ?? 0
        let span: Int64 = plan - opened
        let fraction: Double? = (opened > 0 && span > 0) ? Double(serverNow - opened) / Double(span) : nil
        let readyBy = me?.readyBy.flatMap(ServerTime.ms) ?? 0
        let auto = state?.isAuto ?? false
        let deadline: Double? = (lobby && me != nil && me?.isReady == false && readyBy > 0 && auto)
            ? Double(readyBy - serverNow) / Double(readyWindowMsV3) : nil
        let readyState: Int = (!lobby || party.offline) ? 2 : (me?.isReady == true ? 1 : 0)
        CrewRemoteLobbyV3Content(
            crewName: party.title, roomName: state?.name ?? party.title,
            people: (state?.people ?? []).map(Self.person),
            here: locator.here, leftMs: plan > 0 ? plan - serverNow : 0, fraction: fraction, myGoal: me?.goalKm,
            readyState: readyState, deadline: deadline,
            notice: party.offline ? "crew5_lobby_offline" : (state?.needTwo == true ? "fxc_need_two" : nil),
            onBack: { confirmLeave = true }, onMenu: { confirmLeave = true },
            onReady: {
                Task {
                    if me?.goalKm == nil { await party.setGoal(5) }
                    await party.setReady(true)
                }
            },
            onCancelReady: { Task { await party.setReady(false) } },
            onGoal: { km in Task { await party.setGoal(km) } })
        .onAppear { locator.start() }
        .confirmationDialog(L("crew3_leave_title"), isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(L("crew3_leave"), role: .destructive) { Task { await party.leave() } }
            Button(L("crew3_stay"), role: .cancel) {}
        } message: {
            Text(L(state?.iAmHost == true ? "crew3_leave_host_body" : "crew3_leave_body"))
        }
    }

    private static func person(_ m: PartyMemberRow) -> FlashLobbyPersonV3 {
        FlashLobbyPersonV3(id: m.userId, name: m.name ?? "", ready: m.isReady, me: m.me, goalKm: m.goalKm, point: nil)
    }
}

// MARK: - 크루 달리기 열기(crewopen-01)

/// 크루 달리기 열기 첫 화면 — 크루 카드 · "어떻게 달릴까요" · 만나서 / 랜선 카드(안드로이드 `CrewOpenPickContent`)
struct CrewOpenPickV3Content: View {
    let crewName: String
    let crewBg: Int
    let members: Int
    let busy: Bool
    let problem: String?
    let meetCenter: GeoPoint?
    var onBack: () -> Void = {}
    var onMeet: () -> Void = {}
    var onRemote: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            CrewV3TopBar(title: L("crew3_open_title"), close: true, onBack: onBack) { EmptyView() }
            VStack(alignment: .leading, spacing: 0) {
                CrewV3Card {
                    HStack(spacing: 16) {
                        CrewEmblem(monogram: crewName, color: CrewV3.emblem(crewBg), size: 52)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(crewName).v3Text(19, ink.label, .extraBold).lineLimit(1)
                            Text(L("crew3_members_n", members)).v3Text(15, ink.sub)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }
                if let problem {
                    Text(L(problem)).v3Text(14, StepUpColors.live, .semibold).padding(.top, 10).padding(.leading, 4)
                }
                CrewV3Label(text: L("crew3_open_how"))
                modeCard(L("crew3_mode_meet"), L("crew3_mode_meet_sub"), busy: false, ink: ink, action: onMeet) {
                    CrewV3MapBox(center: meetCenter, spanMeters: 600) { EmptyView() }
                }
                Spacer().frame(height: 14)
                modeCard(L("crew3_mode_remote"), L("crew3_mode_remote_sub"), busy: busy, ink: ink, action: onRemote) {
                    CrewV3MapBox(center: nil, focus: crewKoreaSpan, edge: 12) { EmptyView() }
                }
                Spacer().frame(height: 12)
            }
            .padding(.horizontal, 16)
        }
        .background(ink.screen)
        .accessibilityIdentifier("crew3-open")
    }

    private func modeCard<Map: View>(_ title: String, _ sub: String, busy: Bool, ink: CrewV3Ink, action: @escaping () -> Void,
                                     @ViewBuilder map: () -> Map) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26)
        return Button(action: action) {
            VStack(spacing: 0) {
                map()
                    .overlay(alignment: .bottomTrailing) {
                        PupFace(size: 84, ring: .white, ringWidth: 4).padding(.trailing, 18).padding(.bottom, 14)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).v3Text(23, ink.label, .extraBold, 1.25)
                        Text(sub).v3Text(15, ink.sub)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ZStack {
                        Circle().fill(ink.violetSoft)
                        if busy { ProgressView() } else {
                            Image(systemName: "chevron.right").font(.system(size: 20, weight: .bold)).foregroundStyle(ink.violetText)
                        }
                    }
                    .frame(width: 52, height: 52)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }
            .background(ink.card)
            .clipShape(shape)
            .overlay(shape.inset(by: 0.5).stroke(ink.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel("\(title), \(sub)")
    }
}

/// 크루 달리기 열기 — 첫 화면(만나서 / 랜선) → 랜선은 바로 연다(10분 뒤 출발 · 정원 20, 안드로이드 `REMOTE_START_MS` · `REMOTE_CAPACITY`),
/// 만나서는 정하기 → 열었어요 → 방으로 가기(안드로이드 `CrewOpenFlow`)
struct CrewOpenV3Screen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let crew: CrewRow
    @State private var step = 0 // 0 고르기 · 1 만나서 정하기 · 2 열었어요
    @State private var remoteRequest = UUID().uuidString
    @State private var meetRequest = UUID().uuidString
    @State private var place: StoryPlace?
    @State private var course: RoomCourse?
    @State private var day = Date()
    @State private var minuteOfDay = 0
    @State private var capacity = 10
    @State private var busy = false
    @State private var problem: String?
    @State private var opened: Int64 = 0
    @State private var picker: String?

    private var planAt: Int64 {
        Int64(Calendar.current.startOfDay(for: day).timeIntervalSince1970 * 1000) + Int64(minuteOfDay) * 60_000
    }

    var body: some View {
        let party = model.together
        Group {
            switch step {
            case 1:
                CrewMeetSetupV3Content(
                    placeName: place?.name, courseLine: course.map { L("crew3_course_value", $0.name, crewCourseKmText($0.km)) },
                    day: day, minuteOfDay: minuteOfDay, capacity: capacity, center: place?.point ?? crew.point, busy: busy, problem: problem,
                    onBack: { step = 0 }, onPlace: { picker = "place" }, onCourse: { picker = "course" }, onDay: { day = $0 },
                    onCalendar: { picker = "calendar" }, onTime: { picker = "time" }, onCapacity: { capacity = $0 }, onOpen: { openMeet() })
            case 2:
                CrewOpenedV3Content(
                    crewName: crew.name, placeName: place?.name, courseLine: course.map { L("crew3_course_value", $0.name, crewCourseKmText($0.km)) },
                    planAt: planAt, capacity: capacity,
                    shareText: [L("crew3_share_head", crew.name), joinShownV3([crewMeetWhenText(planAt), place?.name ?? ""])].joined(separator: "\n"),
                    onClose: { dismiss() },
                    onRoom: { Task { await party.openCrewRoom(crewId: crew.id, crewName: crew.name, partyId: opened); dismiss() } })
            default:
                CrewOpenPickV3Content(
                    crewName: crew.name, crewBg: crew.bg, members: crew.members, busy: party.busy, problem: problem ?? party.noticeKey,
                    meetCenter: crew.point,
                    onBack: { dismiss() }, onMeet: { problem = nil; step = 1 },
                    onRemote: {
                        Task {
                            let ok = await party.createCrewRoom(crewId: crew.id, crewName: crew.name, remote: true, meetPlace: nil,
                                                                planAt: RunController.nowMs() + 10 * 60_000, capacity: 20, request: remoteRequest)
                            if ok { dismiss() }
                        }
                    })
            }
        }
        .onAppear {
            if minuteOfDay == 0 {
                let start = crewDefaultPlanAt()
                let date = Date(timeIntervalSince1970: TimeInterval(start) / 1000)
                day = date
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                minuteOfDay = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        }
        .fullScreenCover(item: Binding(get: { picker == "place" || picker == "course" ? PickerKey(id: picker ?? "") : nil },
                                       set: { picker = $0?.id })) { key in
            if key.id == "place" {
                CrewPlacePickV3(near: place?.point ?? crew.point, onPick: { place = $0; picker = nil; meetRequest = UUID().uuidString },
                                onBack: { picker = nil })
            } else {
                CrewCoursePickV3(onPick: { course = $0; picker = nil; meetRequest = UUID().uuidString }, onBack: { picker = nil })
                    .environment(model)
            }
        }
        .sheet(item: Binding(get: { picker == "calendar" || picker == "time" ? PickerKey(id: picker ?? "") : nil },
                             set: { picker = $0?.id })) { key in
            dateSheet(key.id)
        }
    }

    private struct PickerKey: Identifiable { let id: String }

    @ViewBuilder private func dateSheet(_ id: String) -> some View {
        let today = Calendar.current.startOfDay(for: Date())
        if id == "calendar" {
            RunSheetPanel(onClose: { picker = nil }) {
                DatePicker("", selection: $day, in: today...(Calendar.current.date(byAdding: .day, value: 14, to: today) ?? today),
                           displayedComponents: .date)
                    .datePickerStyle(.graphical).tint(CrewV3.violet)
                PrimaryButton(title: L("common_confirm"), arrow: false) { picker = nil; meetRequest = UUID().uuidString }
            }
            .fitSheet()
        } else {
            RunSheetPanel(onClose: { picker = nil }) {
                DatePicker("", selection: Binding(get: {
                    Calendar.current.date(byAdding: .minute, value: minuteOfDay, to: today) ?? today
                }, set: { date in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                    minuteOfDay = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                }), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel).labelsHidden()
                PrimaryButton(title: L("common_confirm"), arrow: false) { picker = nil; meetRequest = UUID().uuidString }
            }
            .fitSheet()
        }
    }

    /// 만나서 방 열기 — 방 이름은 코스 이름(없으면 만나는 곳), 연 사람이 진행자
    private func openMeet() {
        guard !busy, let place else { return }
        if model.run.isRecording { problem = "tlf_create_running"; return }
        busy = true
        problem = nil
        let name = String((course?.name ?? place.name).prefix(40))
        Task {
            do {
                opened = try await model.together.server.partyCreateMeet(
                    crewId: crew.id, name: name.isEmpty ? L("crew3_mode_meet") : name, course: course, meetPlace: String(place.name.prefix(60)),
                    meetPoint: place.point, planAt: planAt, capacity: capacity, request: meetRequest)
                step = 2
            } catch let failure as TogetherServer.Failure {
                problem = failure.message.contains("crew_run_done_today") ? "crew5_create_failed_done"
                    : (failure.message.contains("room_options_invalid") ? "d26_create_invalid" : (failure.rejected ? "crew3_open_failed" : "crew3_open_failed_network"))
            } catch {
                problem = "crew3_open_failed_network"
            }
            busy = false
        }
    }
}
