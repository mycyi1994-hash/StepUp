import SwiftUI

// 만나서 방 · 현장 대기실 · 놓친 출발 · 취소된 방 · 방 메뉴 · 명단 · 크루에 알리기(안드로이드 `walk/CrewLobbyV3.kt` meet-08 ~ 18).
// 출발까지 30분 넘게 남았으면 방 화면(지도 위 자리 · 장소 · 코스 · 언제 · 들어온 사람 → 길찾기 · 나가기), 그 안이면 현장 대기실(준비 · 진행자 출발).

/// 만나서 방 — 출발까지 이만큼 남으면 현장 대기실(안드로이드 `SITE_LOBBY_MS`)
let siteLobbyMsV3: Int64 = 30 * 60_000

/// 만나서 방 · 현장 대기실의 한 사람
struct MeetPersonV3: Equatable, Identifiable {
    let id: String
    let name: String
    let ready: Bool
    let me: Bool
    let host: Bool
    var goalKm: Int? = nil
}

/// 오후 8:00(안드로이드 `timeOfDay`)
func crewTimeOfDay(_ minuteOfDay: Int) -> String {
    let h = minuteOfDay / 60, m = minuteOfDay % 60
    let h12 = h % 12 == 0 ? 12 : h % 12
    return L(h < 12 ? "crew3_am_time" : "crew3_pm_time", String(format: "%d:%02d", h12, m))
}

/// "오늘 오후 8:00" · "내일 …" · "12/9 수 …"(안드로이드 `meetWhenText`)
func crewMeetWhenText(_ planAt: Int64) -> String {
    guard planAt > 0 else { return "" }
    let calendar = Calendar.current
    let date = Date(timeIntervalSince1970: TimeInterval(planAt) / 1000)
    let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
    let time = crewTimeOfDay((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    if calendar.isDateInToday(date) { return L("crew3_when_today", time) }
    if calendar.isDateInTomorrow(date) { return L("crew3_when_tomorrow", time) }
    let f = DateFormatter()
    f.locale = CrewRoomTime.locale
    f.dateFormat = "EEE"
    return L("crew3_when_day", L("crew3_month_day", parts.month ?? 1, parts.day ?? 1), f.string(from: date), time)
}

/// "1시간 40분 뒤" · "12분 뒤" — 지났으면 nil(안드로이드 `leftText`)
func crewLeftText(_ planAt: Int64, now: Int64) -> String? {
    let left = planAt - now
    guard planAt > 0, left > 0 else { return nil }
    let minutes = Int((left + 59_999) / 60_000)
    let days = minutes / (24 * 60), hours = (minutes % (24 * 60)) / 60, mins = minutes % 60
    if days > 0 { return L("crew3_left_days", days) }
    if hours > 0 && mins > 0 { return L("crew3_left_hm", hours, mins) }
    if hours > 0 { return L("crew3_left_h", hours) }
    return L("crew3_left_m", mins)
}

/// "준호, 소라, 현우 외 1명"(안드로이드 `namesLine`)
func crewNamesLine(_ names: [String], count: Int) -> String {
    let shown = Array(names.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.prefix(3))
    if shown.isEmpty { return L("crew3_people_n", count) }
    let rest = count - shown.count
    return rest > 0 ? L("crew3_names_more", joinShownV3(shown), rest) : joinShownV3(shown)
}

/// 잠든 스댕이(안드로이드 `PupSleeping`)
struct PupSleepingV3: View {
    let size: CGFloat

    var body: some View {
        PupCrop(name: "pup_soon_cushion", src: CGRect(x: 600, y: 0, width: 400, height: 360))
            .clipShape(Circle()).padding(4).background(Circle().fill(Color.white))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// 얼굴 줄 카드 — 겹친 얼굴 · 굵은 한 줄 · 작은 한 줄 · ›(안드로이드 `FacesCard`)
struct CrewFacesCardV3: View {
    let keys: [String]
    let title: String
    let sub: String?
    var me = false
    var onClick: (() -> Void)?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let shown = Array(keys.prefix(me ? 3 : 4))
        let content = CrewV3Card {
            HStack(spacing: 16) {
                HStack(spacing: -11.2) {
                    CrewFaceStack(keys: shown, size: 40, max: shown.count)
                    if me { PupFace(size: 40, ring: .white, ringWidth: 2) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).v3Text(17, ink.label, .bold).lineLimit(1)
                    if let sub { Text(sub).v3Text(14, ink.sub, .medium).lineLimit(1) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if onClick != nil {
                    Image(systemName: "chevron.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(ink.faint)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: 76)
        }
        if let onClick { Button(action: onClick) { content }.buttonStyle(.plain) } else { content }
    }
}

// MARK: - 만나서 방(meet-08 · 09 · 10)

/// 만나서 방 틀 — 지도 위 만나는 곳 둘레의 자리 · 장소 · 코스 · 언제 · 들어온 사람 → [primary](안드로이드 `CrewMeetRoomFrame`)
struct CrewMeetRoomFrameV3<Action: View, Primary: View>: View {
    let title: String
    let capacity: Int
    let memberKeys: [String]
    let memberNames: [String]
    let memberCount: Int
    let hostName: String
    let hostIsMe: Bool
    let meIn: Bool
    let center: GeoPoint?
    let meetPlace: String?
    let courseLine: String?
    let planAt: Int64
    let now: Int64
    var onBack: () -> Void = {}
    var onCourse: (() -> Void)?
    var onPlace: (() -> Void)?
    var onRoster: (() -> Void)?
    @ViewBuilder var action: () -> Action
    @ViewBuilder var primary: () -> Primary
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let mapHeight: CGFloat = min(460, max(240, UIScreen.main.bounds.height * 0.46))
        VStack(spacing: 0) {
            CrewV3TopBar(title: title, onBack: onBack, action: action)
            ScrollView {
                VStack(spacing: 0) {
                    CrewV3Card {
                        CrewV3MapBox(center: center, spanMeters: 650) { mapOverlay(ink) }.frame(height: mapHeight)
                        Rectangle().fill(ink.line).frame(height: 1)
                        CrewV3Rows(rows: rows)
                    }
                    Spacer().frame(height: 14)
                    CrewFacesCardV3(keys: memberKeys, title: crewNamesLine(memberNames, count: memberCount), sub: nil, me: meIn, onClick: onRoster)
                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, 16)
            }
            VStack(spacing: 6) { primary() }
                .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
        }
        .background(ink.screen)
        .accessibilityIdentifier("party-lobby")
    }

    private func mapOverlay(_ ink: CrewV3Ink) -> some View {
        ZStack(alignment: .topLeading) {
            CrewSeatRing(capacity: max(capacity, memberCount), taken: memberKeys, meIn: meIn).padding(.vertical, 10)
            HStack(spacing: 8) {
                if hostIsMe { PupFace(size: 32, ring: nil) } else { CrewPersonDot(key: hostName, size: 32, borderWidth: 0) }
                Text(hostIsMe ? L("crew3_host_me") : L("crew3_host_opened", hostName)).v3Text(14, ink.label, .bold).lineLimit(1)
            }
            .padding(.leading, 6).padding(.trailing, 14).padding(.vertical, 6)
            .background(Capsule().fill(ink.dark ? tvHex(0xEE0F1829) : Color.white))
            .padding(14)
            if capacity > 0 {
                CrewCountChip(text: L("crew3_count_of", memberCount, capacity))
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
    }

    private var rows: [CrewV3RowItem] {
        var rows: [CrewV3RowItem] = []
        if let meetPlace, !meetPlace.isEmpty { rows.append(CrewV3RowItem(id: "crew3-room-place", label: L("crew3_row_place"), value: meetPlace, onClick: onPlace)) }
        rows.append(CrewV3RowItem(id: "crew3-room-course", label: L("crew3_row_course"), value: courseLine ?? L("crew3_course_none"),
                                  onClick: courseLine == nil ? nil : onCourse))
        rows.append(CrewV3RowItem(id: "crew3-room-when", label: L("crew3_row_when"), value: crewMeetWhenText(planAt),
                                  accent: crewLeftText(planAt, now: now)))
        return rows
    }
}

/// 보라 글 버튼(안드로이드 `CrewV3TextButton`)
struct CrewV3TextButtonV3: View {
    let text: String
    var muted = false
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        Button(action: action) {
            Text(text).v3Text(16, muted ? ink.sub : ink.violetText, .bold).frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 현장 대기실(meet-13 · 14)

/// 만나는 곳 둘레의 사람 — 준비한 사람은 초록 테와 이름, 나는 스댕이(안드로이드 `SitePeople`)
private struct SitePeopleV3: View {
    let people: [MeetPersonV3]

    var body: some View {
        GeometryReader { geo in
            let r: CGFloat = min(geo.size.width, geo.size.height) * 0.30
            let shown = Array(people.sorted { !$0.me && $1.me }.prefix(12))
            ZStack {
                Circle().fill(CrewV3.violet.opacity(0.16))
                    .overlay(Circle().inset(by: 0.75).stroke(CrewV3.violet.opacity(0.5), lineWidth: 1.5))
                    .frame(width: r * 2 + 40, height: r * 2 + 40)
                CrewPlaceIcon(color: CrewV3.violet, size: 44).offset(y: -14)
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, m in
                    let angle: Double = -Double.pi / 2 + 2 * Double.pi * (Double(i) + 0.5) / Double(max(1, shown.count))
                    person(m).offset(x: r * CGFloat(cos(angle)), y: r * CGFloat(sin(angle)))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func person(_ m: MeetPersonV3) -> some View {
        VStack(spacing: -4) {
            if m.me { PupFace(size: 50, ring: CrewV3.violet, ringWidth: 3) } else {
                CrewPersonDot(key: m.id, size: 46, border: m.ready ? tvHex(0xFF22A45D) : .white, borderWidth: 3)
            }
            Text(m.me ? L("crew3_me") : m.name).v3Text(13, m.ready ? tvHex(0xFF1B8A4C) : tvHex(0xFF3A4255), .bold).lineLimit(1)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(Capsule().fill(Color.white))
        }
    }
}

/// 현장 대기실 그림(안드로이드 `CrewSiteLobby`)
struct CrewSiteLobbyV3Content: View {
    let title: String
    let people: [MeetPersonV3]
    let center: GeoPoint?
    let meetPlace: String?
    let leftMs: Int64
    let isHost: Bool
    let myReady: Bool
    let canAct: Bool
    var onBack: () -> Void = {}
    var onMenu: () -> Void = {}
    var onRoster: () -> Void = {}
    var onReady: () -> Void = {}
    var onCancelReady: () -> Void = {}
    var onStart: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let ready = people.filter(\.ready)
        let waiting = people.filter { !$0.ready && !$0.me }.prefix(3).map(\.name)
        VStack(spacing: 0) {
            CrewV3TopBar(title: title, onBack: onBack) {
                CrewV3IconButtonV3(systemImage: "ellipsis", label: L("crew3_menu"), filled: false, action: onMenu)
            }
            ScrollView {
                VStack(spacing: 0) {
                    CrewV3Card {
                        CrewV3MapBox(center: center, spanMeters: 320) {
                            ZStack(alignment: .topLeading) {
                                SitePeopleV3(people: people)
                                if let meetPlace { CrewMapPill(text: meetPlace, pin: true).padding(14) }
                            }
                        }
                        .frame(height: min(520, max(260, UIScreen.main.bounds.height * 0.52)))
                    }
                    Spacer().frame(height: 14)
                    CrewCountdownCardV3(clock: crewClockText(leftMs), caption: L(leftMs > 0 ? "crew3_until_start" : "crew3_starting")) {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(L("crew3_ready")).v3Text(15, .white, .bold)
                            Text("\(ready.count)/\(people.count)").v3Number(30, .white)
                        }
                    }
                    Spacer().frame(height: 14)
                    CrewFacesCardV3(keys: ready.filter { !$0.me }.map(\.id), title: L("crew3_ready_n", ready.count),
                                    sub: waiting.isEmpty ? nil : L("crew3_waiting_for", joinShownV3(Array(waiting))), me: myReady, onClick: onRoster)
                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, 16)
            }
            Group {
                if isHost {
                    PrimaryButton(title: L("crew3_start"), state: canAct ? .idle : .disabled, action: onStart)
                } else if myReady {
                    PrimaryButton(title: L("crew3_ready"), arrow: false, systemImage: "checkmark", action: onCancelReady)
                } else {
                    PrimaryButton(title: L("crew3_ready"), state: canAct ? .idle : .disabled, action: onReady)
                }
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
        }
        .background(ink.screen)
        .accessibilityIdentifier("party-lobby")
    }
}

// MARK: - 놓친 출발(meet-16) · 취소된 방(meet-17) · 진행자 바뀜(meet-18)

/// 놓친 출발 — 지도 · "N분 전 출발" · 잠든 스댕이 · 달리는 중인 크루원 → 혼자 달리기 / 크루 홈(안드로이드 `CrewMissedPage`)
struct CrewMissedV3Content: View {
    let title: String
    let center: GeoPoint?
    let minutesAgo: Int
    let hostName: String
    let others: [MeetPersonV3]
    var onBack: () -> Void = {}
    var onSolo: (() -> Void)?
    var onCrewHome: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            CrewV3TopBar(title: title, onBack: onBack) { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    CrewV3Card {
                        CrewV3MapBox(center: center, spanMeters: 900) {
                            if minutesAgo > 0 {
                                HStack(spacing: 8) {
                                    CrewPersonDot(key: hostName.isEmpty ? "-" : hostName, size: 32, borderWidth: 0)
                                    Text(L("crew3_left_ago", minutesAgo)).v3Text(14, ink.label, .bold)
                                }
                                .padding(.leading, 6).padding(.trailing, 14).padding(.vertical, 6)
                                .background(Capsule().fill(ink.dark ? tvHex(0xEE0F1829) : Color.white))
                                .padding(14)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            }
                        }
                        .frame(height: min(400, max(240, UIScreen.main.bounds.height * 0.40)))
                    }
                    Spacer().frame(height: 18)
                    HStack(spacing: 18) {
                        PupSleepingV3(size: 120)
                        Text(L("crew3_missed_title")).v3Text(24, ink.label, .extraBold, 1.3).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Spacer().frame(height: 14)
                    if !others.isEmpty {
                        CrewFacesCardV3(keys: others.map(\.id), title: crewNamesLine(others.map(\.name), count: others.count), sub: L("crew3_running_now"))
                    }
                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, 16)
            }
            VStack(spacing: 6) {
                if let onSolo {
                    PrimaryButton(title: L("crew3_run_solo"), action: onSolo)
                    CrewV3TextButtonV3(text: L("crew3_to_crew_home"), action: onCrewHome)
                } else {
                    PrimaryButton(title: L("crew3_to_crew_home"), action: onCrewHome)
                }
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
        }
        .background(ink.screen)
        .accessibilityIdentifier("party-terminal-missed")
    }
}

/// 진행자가 방을 취소했어요 — 가운데 창(안드로이드 `CrewCancelledDialog`)
struct CrewCancelledDialogV3: View {
    let hostName: String
    let detail: String
    let onOk: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture {}
            VStack(spacing: 0) {
                PupSleepingV3(size: 150)
                Spacer().frame(height: 16)
                Text(hostName.isEmpty ? L("crew3_cancelled") : L("crew3_cancelled_by", hostName)).v3Text(22, ink.label, .extraBold)
                    .multilineTextAlignment(.center)
                if !detail.isEmpty {
                    Spacer().frame(height: 6)
                    Text(detail).v3Text(15, ink.sub).multilineTextAlignment(.center)
                }
                Spacer().frame(height: 22)
                PrimaryButton(title: L("common_confirm"), arrow: false, action: onOk)
            }
            .padding(.horizontal, 24).padding(.vertical, 28)
            .background(RoundedRectangle(cornerRadius: 30).fill(ink.card))
            .padding(.horizontal, 20)
        }
        .accessibilityIdentifier("party-terminal-closed")
    }
}

/// 진행자가 바뀌었다 — 몇 초 동안 위에(안드로이드 `HostHandoverBanner`)
struct HostHandoverBannerV3: View {
    let oldName: String
    let newName: String

    var body: some View {
        HStack(spacing: 14) {
            CrewPersonDot(key: newName, size: 40)
            Text(L("crew3_host_handover", oldName, newName)).v3Text(16, .white, .bold)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 22).fill(tvHex(0xFF1A2340)))
        .padding(.top, 70).padding(.horizontal, 12)
        .accessibilityIdentifier("crew3-host-handover")
    }
}

// MARK: - 시트(meet-11 메뉴 · 명단 · 확인 · 크루에 알리기)

enum CrewRoomMenuV3 { case course, roster, shoe, notify, cancel, leave }

/// 방 메뉴 — 진행자는 코스 · 방 취소, 모두 크루원 · 신발 · 알리기 · 나가기(안드로이드 `CrewRoomMenuSheet`)
struct CrewRoomMenuSheetV3: View {
    let host: Bool
    let hasCourse: Bool
    let canNotify: Bool
    let canShoe: Bool
    let onPick: (CrewRoomMenuV3) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RunSheetPanel(onClose: nil) {
            VStack(spacing: 0) {
                if host { row("point.topleft.down.to.point.bottomright.curvepath", L(hasCourse ? "crew3_menu_course" : "crew3_menu_course_add"), .course) }
                row("person.3", L("crew3_menu_roster"), .roster)
                if canShoe { row("figure.run", L("crew3_menu_shoe"), .shoe) }
                if canNotify { row("bell.badge", L("crew3_menu_notify"), .notify) }
                if host { row("xmark", L("crew3_cancel_room"), .cancel, danger: true) } else { row("rectangle.portrait.and.arrow.right", L("crew3_leave"), .leave) }
                Spacer().frame(height: 8)
            }
        }
    }

    private func row(_ icon: String, _ label: String, _ item: CrewRoomMenuV3, danger: Bool = false) -> some View {
        let ink = CrewV3Ink.of(scheme)
        let red = tvHex(0xFFE5484D)
        return Button { onPick(item) } label: {
            HStack(spacing: 18) {
                Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(danger ? red : ink.violetText)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(danger ? red.opacity(0.12) : ink.violetSoft))
                Text(label).v3Text(18, danger ? red : ink.label, .bold)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .frame(minHeight: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 들어온 사람 — 진행자는 출발 전 내보내기(안드로이드 `CrewRosterSheetV3`)
struct CrewRosterSheetV3: View {
    let people: [MeetPersonV3]
    let canKick: Bool
    let onKick: (MeetPersonV3) -> Void
    let onClose: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(AppModel.self) private var model: AppModel?
    /// 러너 레벨 배지(서버 0121) — 받기 전에도 줄은 그대로
    @State private var badges: [String: Int] = [:]

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let sorted = people.sorted { a, b in a.host != b.host ? a.host : (a.me && !b.me) }
        RunSheetPanel(onClose: nil) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("crew3_people_n", people.count)).v3Text(21, ink.label, .extraBold)
                Spacer().frame(height: 10)
                ScrollView {
                    VStack(spacing: 0) { ForEach(sorted) { line($0, ink) } }
                }
                .frame(maxHeight: 460)
                Spacer().frame(height: 12)
                PrimaryButton(title: L("common_confirm"), arrow: false, action: onClose)
            }
        }
        .task(id: people.map(\.id)) {
            let ids = people.map(\.id)
            badges = RunnerBadges.cached(ids)
            if let model { badges = await RunnerBadges.load(ids, service: model.service) }
        }
    }

    private func line(_ m: MeetPersonV3, _ ink: CrewV3Ink) -> some View {
        HStack(spacing: 0) {
            if m.me { PupFace(size: 42, ring: CrewV3.violet, ringWidth: 2) } else {
                CrewPersonDot(key: m.id, size: 42, border: m.ready ? tvHex(0xFF22A45D) : .white)
            }
            Spacer().frame(width: 14)
            Text(m.me ? L("crew3_me") : m.name).v3Text(17, ink.label, .bold).lineLimit(1)
            if m.host {
                Text(L("crew3_host")).v3Text(12, .white, .bold).padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Capsule().fill(CrewV3.violet)).padding(.leading, 8)
            }
            if let mark = runnerNameMark(badges[m.id.lowercased()]) {
                Text(mark).v3Text(12, ink.sub, .semibold).lineLimit(1).fixedSize().padding(.leading, 8)
            }
            Spacer(minLength: 0)
            if let goal = m.goalKm { Text(L("crew3_km", String(goal))).v3Number(18, ink.sub) }
            if m.ready { Text(L("crew3_ready")).v3Text(13, tvHex(0xFF1B8A4C), .bold).padding(.leading, 10) }
            if canKick && !m.me {
                Button { onKick(m) } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(ink.faint).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(m.name)
            }
        }
        .frame(minHeight: 62)
    }
}

/// 확인 시트 — 제목 · 한 줄 · 주 버튼(빨강이면 경고) · 그만두기(안드로이드 `CrewConfirmSheetV3`)
struct CrewConfirmSheetV3: View {
    let title: String
    let body_: String
    let confirm: String
    let danger: Bool
    let onConfirm: () -> Void
    let onDismiss: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        RunSheetPanel(onClose: nil) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).v3Text(21, ink.label, .extraBold)
                if !body_.isEmpty { Text(body_).v3Text(16, ink.sub).padding(.top, 8) }
                Spacer().frame(height: 22)
                if danger {
                    Button(action: onConfirm) {
                        Text(confirm).v3Text(17, .white, .bold).frame(maxWidth: .infinity, minHeight: 56)
                            .background(Capsule().fill(tvHex(0xFFE5484D)))
                    }
                    .buttonStyle(.plain)
                } else {
                    PrimaryButton(title: confirm, arrow: false, action: onConfirm)
                }
                CrewV3TextButtonV3(text: L("crew3_stay"), muted: true, action: onDismiss)
            }
        }
    }
}

/// 크루에 알리기 — 미리보기 한 장 → 크루 채팅에 보내기(안드로이드 `CrewNotifySheet` — `crew_chat_send`, 요청 번호로 한 번만)
struct CrewNotifySheetV3: View {
    @Environment(AppModel.self) private var model
    let crewId: String
    let crewName: String
    let waiting: Int
    let onOpenChat: (() -> Void)?
    let onClose: () -> Void
    @State private var phase = 0 // 0 보내기 전 · 1 보내는 중 · 2 보냄 · 3 실패
    @State private var clientId = UUID().uuidString

    var body: some View {
        let text = L("run_cr_notify_message", crewName, waiting)
        RunSheetPanel(onClose: nil) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("run_cr_notify_title")).runText(20, .extraBold, height: 1.3).foregroundStyle(RunTone.text)
                Text(L("run_crew_notify_body", crewName)).runText(15, .medium, height: 1.5).foregroundStyle(RunTone.label).padding(.top, 6)
                VStack(alignment: .leading, spacing: 6) {
                    Text(crewName).runText(14, .medium).foregroundStyle(RunTone.label).lineLimit(1)
                    Text(text).runText(15, .medium, height: 1.55).foregroundStyle(RunTone.text)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18).fill(StepUpColors.card))
                .padding(.top, 14)
                if phase == 2 { Text(L("run_cr_notify_sent")).runText(14, .bold).foregroundStyle(StepUpColors.success).padding(.top, 10) }
                if phase == 3 { Text(L("run_cr_send_failed")).runText(14, .bold).foregroundStyle(StepUpColors.live).padding(.top, 10) }
                Spacer().frame(height: 16)
                if phase == 2 {
                    if let onOpenChat { PrimaryButton(title: L("run_crew_open_chat"), arrow: false, action: { onClose(); onOpenChat() }) }
                    SecondaryButton(title: L("common_close"), action: onClose).padding(.top, 10)
                } else {
                    PrimaryButton(title: L("run_cr_notify_send"), state: phase == 1 ? .loading : .idle, arrow: false) { send(text) }
                    SecondaryButton(title: L("common_cancel"), enabled: phase != 1, action: onClose).padding(.top, 10)
                }
            }
        }
    }

    private func send(_ text: String) {
        guard phase != 1, phase != 2 else { return }
        phase = 1
        Task {
            do {
                _ = try await model.together.server.chatSend(crewId, clientId: clientId, body: text, image: nil)
                phase = 2
            } catch {
                phase = 3
            }
        }
    }
}

// MARK: - 끝 화면 · 진행자 바뀜(PartyStore 가 적는다)

/// 크루 방의 끝 화면
struct CrewTerminalV3: Equatable, Identifiable {
    enum Kind: Equatable { case missed, cancelled }
    let kind: Kind
    let crewId: String
    let title: String
    let hostName: String
    let detail: String
    let center: GeoPoint?
    let startsAt: Int64
    let others: [MeetPersonV3]
    var id: String { "\(kind)-\(crewId)-\(startsAt)" }
}

struct HostHandoverV3: Equatable {
    let oldName: String
    let newName: String
}

extension PartyStore {
    private static func meetCenter(_ row: PartyStateRow?) -> GeoPoint? {
        guard let lat = row?.meetLat, let lng = row?.meetLng else { return nil }
        return GeoPoint(lat: lat, lng: lng)
    }

    private static func people(_ row: PartyStateRow?) -> [MeetPersonV3] {
        (row?.people ?? []).map { MeetPersonV3(id: $0.userId, name: $0.name ?? "", ready: $0.isReady, me: $0.me, host: $0.host, goalKm: $0.goalKm) }
    }

    /// 놓친 출발(meet-16)
    func missedTerminal(_ row: PartyStateRow?) -> CrewTerminalV3? {
        guard let row, row.crewId != nil else { return nil }
        return CrewTerminalV3(kind: .missed, crewId: row.crewId ?? "", title: title, hostName: row.people.first(where: \.host)?.name ?? "",
                              detail: "", center: Self.meetCenter(row), startsAt: row.startsAt.flatMap(ServerTime.ms) ?? 0,
                              others: Self.people(row).filter { !$0.me })
    }

    /// 진행자가 방을 취소했다(meet-17) — 내가 진행자가 아니고 출발 전이었을 때만
    func markCancelled(_ row: PartyStateRow) {
        guard kind == .crew, let before = state, before.status == "LOBBY", !before.iAmHost else { return }
        let plan = before.planAt.flatMap(ServerTime.ms) ?? 0
        let detail = joinShownV3([crewMeetWhenText(plan), before.meetPlace ?? ""])
        terminal = CrewTerminalV3(kind: .cancelled, crewId: before.crewId ?? "", title: title,
                                  hostName: before.people.first(where: \.host)?.name ?? "", detail: detail, center: Self.meetCenter(before),
                                  startsAt: plan, others: [])
    }

    /// 앞 진행자가 나가 진행자가 바뀌었다(meet-18) — 5초 동안
    func noteHostChange(before: PartyStateRow?, now: PartyStateRow) {
        guard let before, before.id == now.id,
              let old = before.people.first(where: \.host), let next = now.people.first(where: \.host),
              old.userId != next.userId, !now.people.contains(where: { $0.userId == old.userId }) else { return }
        let change = HostHandoverV3(oldName: old.name ?? "", newName: next.name ?? "")
        handover = change
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            if self.handover == change { self.handover = nil }
        }
    }

    /// 진행자 — 한 사람 내보내기
    func kick(_ userId: String) async {
        guard let id = partyId, state?.iAmHost == true else { return }
        do {
            try await server.partyKick(id, userId: userId)
            await refresh()
        } catch {
            noticeKey = "crew_notice_failed"
        }
    }

    /// 진행자 — 출발 전 방 취소(party_finish 뒤 나온다 — 안드로이드 `cancelRoom`)
    func cancelRoom() async {
        guard let id = partyId, state?.iAmHost == true, state?.status == "LOBBY" else { return }
        do {
            try await server.partyFinish(id)
            await leave()
        } catch {
            noticeKey = "crew_notice_failed"
        }
    }
}

// MARK: - 서버 값을 붙인 만나서 방 · 현장 대기실

/// [PartyStore] 의 지금 크루 만나서 방 — 출발까지 30분 넘게 남으면 방 화면, 그 안이면 현장 대기실
struct CrewMeetLobbyV3Screen: View {
    @Environment(AppModel.self) private var model
    @State private var menu = false
    @State private var sheet: String?
    @State private var kickWho: MeetPersonV3?
    @State private var startAfterReady = false

    private var party: PartyStore { model.together }

    var body: some View {
        let state = party.state
        let now = party.now + party.offset
        let plan = state?.planAt.flatMap(ServerTime.ms) ?? 0
        let lobby = state?.status == "LOBBY"
        let site = plan <= 0 || plan - now <= siteLobbyMsV3 || !lobby
        ZStack(alignment: .top) {
            if site { siteView(state, now: now, plan: plan) } else { roomView(state, now: now, plan: plan) }
            if let change = party.handover { HostHandoverBannerV3(oldName: change.oldName, newName: change.newName).transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.25), value: party.handover)
        .sheet(isPresented: $menu) {
            CrewRoomMenuSheetV3(host: state?.iAmHost == true && lobby, hasCourse: (state?.courseName ?? "").isEmpty == false,
                                canNotify: true, canShoe: true) { item in
                menu = false
                switch item {
                case .course: sheet = "course"
                case .roster: sheet = "roster"
                case .shoe: sheet = "shoe"
                case .notify: sheet = "notify"
                case .cancel: sheet = "cancel"
                case .leave: sheet = "leave"
                }
            }
            .fitSheet()
        }
        .sheet(item: Binding(get: { sheet.map(SheetKey.init) }, set: { sheet = $0?.id })) { key in
            sheetView(key.id, state: state, plan: plan)
        }
        .onChange(of: party.state?.people.first(where: \.me)?.isReady) { _, ready in
            if startAfterReady, ready == true {
                startAfterReady = false
                Task { await party.hostStart() }
            }
        }
    }

    private struct SheetKey: Identifiable { let id: String }

    private func people(_ state: PartyStateRow?) -> [MeetPersonV3] {
        (state?.people ?? []).map { MeetPersonV3(id: $0.userId, name: $0.name ?? "", ready: $0.isReady, me: $0.me, host: $0.host, goalKm: $0.goalKm) }
    }

    private func center(_ state: PartyStateRow?) -> GeoPoint? {
        guard let lat = state?.meetLat, let lng = state?.meetLng else { return nil }
        return GeoPoint(lat: lat, lng: lng)
    }

    private func courseLine(_ state: PartyStateRow?) -> String? {
        guard let name = state?.courseName, !name.isEmpty else { return nil }
        return L("crew3_course_value", name, crewCourseKmText(state?.courseKm ?? 0))
    }

    private func roomView(_ state: PartyStateRow?, now: Int64, plan: Int64) -> some View {
        let list = people(state)
        let me = list.first(where: \.me)
        let others = list.filter { !$0.me }
        return CrewMeetRoomFrameV3(
            title: party.title.isEmpty ? (state?.name ?? "") : party.title, capacity: state?.capacity ?? 0,
            memberKeys: others.map(\.id) + (me.map { [$0.id] } ?? []), memberNames: others.sorted { $0.host && !$1.host }.map(\.name),
            memberCount: list.count, hostName: list.first(where: \.host)?.name ?? "", hostIsMe: state?.iAmHost == true, meIn: me != nil,
            center: center(state), meetPlace: state?.meetPlace, courseLine: courseLine(state), planAt: plan, now: now,
            onBack: { sheet = "leave" }, onCourse: nil, onPlace: { openMaps(state) }, onRoster: { sheet = "roster" },
            action: {
                if state?.iAmHost == true {
                    CrewV3IconButtonV3(systemImage: "ellipsis", label: L("crew3_menu"), filled: false) { menu = true }
                } else {
                    ShareLink(item: shareText(state, plan: plan)) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 20, weight: .semibold)).foregroundStyle(StepUpColors.label)
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel(L("crew3_share_link"))
                }
            },
            primary: {
                PrimaryButton(title: L("crew3_directions"), state: center(state) == nil && (state?.meetPlace ?? "").isEmpty ? .disabled : .idle) {
                    openMaps(state)
                }
                CrewV3TextButtonV3(text: L("crew3_leave"), muted: true) { sheet = "leave" }
            })
    }

    private func siteView(_ state: PartyStateRow?, now: Int64, plan: Int64) -> some View {
        let lobby = state?.status == "LOBBY"
        let myReady = state?.me?.isReady == true
        return CrewSiteLobbyV3Content(
            title: party.title.isEmpty ? (state?.name ?? "") : party.title, people: people(state), center: center(state),
            meetPlace: state?.meetPlace, leftMs: plan > 0 ? plan - now : 0, isHost: state?.iAmHost == true, myReady: myReady,
            canAct: lobby && !party.offline,
            onBack: { sheet = "leave" }, onMenu: { menu = true }, onRoster: { sheet = "roster" },
            onReady: { Task { await party.setReady(true) } }, onCancelReady: { Task { await party.setReady(false) } },
            onStart: {
                if myReady { Task { await party.hostStart() } } else {
                    startAfterReady = true
                    Task { await party.setReady(true) }
                }
            })
    }

    @ViewBuilder private func sheetView(_ id: String, state: PartyStateRow?, plan: Int64) -> some View {
        switch id {
        case "roster":
            CrewRosterSheetV3(people: people(state), canKick: state?.iAmHost == true && state?.status == "LOBBY",
                              onKick: { who in sheet = nil; kickWho = who; Task { await party.kick(who.id) } },
                              onClose: { sheet = nil })
                .fitSheet()
        case "leave":
            CrewConfirmSheetV3(title: L("crew3_leave_title"), body_: L(state?.iAmHost == true ? "crew3_leave_host_body" : "crew3_leave_body"),
                               confirm: L("crew3_leave"), danger: false,
                               onConfirm: { sheet = nil; Task { await party.leave() } }, onDismiss: { sheet = nil })
                .fitSheet()
        case "cancel":
            CrewConfirmSheetV3(title: L("crew3_cancel_title"), body_: joinShownV3([crewMeetWhenText(plan), state?.meetPlace ?? ""]),
                               confirm: L("crew3_cancel_room"), danger: true,
                               onConfirm: { sheet = nil; Task { await party.cancelRoom() } }, onDismiss: { sheet = nil })
                .fitSheet()
        case "notify":
            CrewNotifySheetV3(crewId: party.crewId, crewName: party.title, waiting: state?.people.count ?? 0,
                              onOpenChat: nil, onClose: { sheet = nil })
                .fitSheet()
        case "shoe":
            LobbyShoeSheet().environment(model)
        default:
            CourseChooseSheet(hasCourse: (state?.courseName ?? "").isEmpty == false).environment(model)
        }
    }

    private func shareText(_ state: PartyStateRow?, plan: Int64) -> String {
        [L("crew3_share_head", party.title), joinShownV3([crewMeetWhenText(plan), state?.meetPlace ?? ""])]
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// 만나는 곳 길찾기 — 지도 앱으로(좌표가 있으면 그 자리, 없으면 장소 이름으로)
    private func openMaps(_ state: PartyStateRow?) {
        let name = (state?.meetPlace ?? "").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let url: URL?
        if let lat = state?.meetLat, let lng = state?.meetLng {
            url = URL(string: "http://maps.apple.com/?ll=\(lat),\(lng)&q=\(name)")
        } else {
            url = URL(string: "http://maps.apple.com/?q=\(name)")
        }
        if let url { UIApplication.shared.open(url) }
    }
}

/// 크루 방 끝 화면 — 놓친 출발은 덮는 화면, 취소는 가운데 창
struct CrewTerminalV3View: View {
    @Environment(AppModel.self) private var model
    let terminal: CrewTerminalV3
    let onCrewHome: (String) -> Void

    var body: some View {
        let party = model.together
        switch terminal.kind {
        case .missed:
            let minutes = terminal.startsAt > 0 ? max(1, Int((RunController.nowMs() - terminal.startsAt) / 60_000)) : 0
            CrewMissedV3Content(title: terminal.title, center: terminal.center, minutesAgo: minutes, hostName: terminal.hostName,
                                others: terminal.others, onBack: { party.terminal = nil },
                                onSolo: { party.terminal = nil; LinkRouter.shared.open(.run) },
                                onCrewHome: { party.terminal = nil; onCrewHome(terminal.crewId) })
        case .cancelled:
            CrewCancelledDialogV3(hostName: terminal.hostName, detail: terminal.detail) { party.terminal = nil }
                .presentationBackground(.clear)
        }
    }
}

// MARK: - 들어가기 전 방 화면(meet-08 · 10)

/// 만나서 방 미리보기 그림 — 참가하기(꽉 찼거나 오늘 한 뒤 오늘 출발이면 막힘)(안드로이드 `CrewRoomPreviewContent`)
struct CrewRoomPreviewV3Content: View {
    let room: CrewRoomCardV3
    let crewName: String
    let crewPoint: GeoPoint?
    let now: Int64
    let doneToday: Bool
    var onBack: () -> Void = {}
    var onJoin: () -> Void = {}

    var body: some View {
        let startsToday = room.planAtMs > 0 && Calendar.current.isDateInToday(Date(timeIntervalSince1970: TimeInterval(room.planAtMs) / 1000))
        let blocked = room.full || (doneToday && startsToday)
        CrewMeetRoomFrameV3(
            title: crewName.isEmpty ? room.name : crewName, capacity: room.capacity, memberKeys: room.memberNames, memberNames: room.memberNames,
            memberCount: room.members, hostName: room.memberNames.first ?? "", hostIsMe: false, meIn: false,
            center: room.meetPoint ?? room.course?.points.first ?? crewPoint, meetPlace: room.meetPlace,
            courseLine: room.course.map { L("crew3_course_value", $0.name, crewCourseKmText($0.km)) }, planAt: room.planAtMs, now: now,
            onBack: onBack, action: { EmptyView() },
            primary: { PrimaryButton(title: L(room.full ? "crew3_room_full" : "crew3_join"), state: blocked ? .disabled : .idle, action: onJoin) })
    }
}

/// 방 화면 — 크루의 방 목록에서 찾아 보인다(10초마다 다시)
struct CrewRoomPreviewV3Screen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let crew: CrewRow
    let partyId: Int64
    @State private var rooms: PartyRoomsRow?
    @State private var failed = false

    var body: some View {
        let room = (rooms?.rooms ?? []).first { $0.id == partyId }.map(CrewRoomCardV3.of)
        Group {
            if let room {
                CrewRoomPreviewV3Content(room: room, crewName: crew.name, crewPoint: crew.point, now: RunController.nowMs(),
                                         doneToday: rooms?.doneToday == true, onBack: { dismiss() },
                                         onJoin: { Task { await model.together.openCrewRoom(crewId: crew.id, crewName: crew.name, partyId: partyId); dismiss() } })
            } else if rooms != nil || failed {
                VStack(spacing: 18) {
                    CrewV3TopBar(title: crew.name, onBack: { dismiss() }) { EmptyView() }
                    Spacer().frame(height: 60)
                    PupSleepingV3(size: 160)
                    Text(L(failed ? "crew5_rooms_failed" : "crew3_room_gone")).v3Text(20, StepUpColors.label, .extraBold)
                    Spacer()
                    PrimaryButton(title: L("common_confirm"), arrow: false) { dismiss() }.padding(16)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            while !Task.isCancelled {
                do { rooms = try await model.together.server.partyRooms(crew.id); failed = false } catch { if rooms == nil { failed = true } }
                try? await Task.sleep(nanoseconds: 10_000_000_000)
            }
        }
    }
}
