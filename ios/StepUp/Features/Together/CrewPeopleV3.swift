import SwiftUI
import Supabase

// 크루 관리 · 크루원 화면(안드로이드 `crew/CrewManageScreens.kt` · `CrewPeopleScreens.kt` · `home/CrewWeekScreens.kt` · `CrewMeetingScreens.kt` U3_*) —
// 크루 소개 고치기 · 모임 정보 고치기 · 가입 신청 · 크루원 명단 · 크루원 명함 · 주간 기록 · 모임 · 모임 참석자 · 크루 레벨.

// MARK: - 서버 줄

struct CrewApplicationV3Row: Decodable, Identifiable, Equatable, Sendable {
    let id: Int64
    var userId: String? = nil
    var name: String? = nil
    var phrases: [String]? = nil
    var message: String? = nil
    var createdAt: String? = nil
    enum CodingKeys: String, CodingKey {
        case id, name, phrases, message
        case userId = "user_id"
        case createdAt = "created_at"
    }
}

struct CrewPersonV3Row: Decodable, Equatable, Sendable {
    let userId: String
    var name: String? = nil
    var role: String? = nil
    var joinedAt: String? = nil
    var weekKm: Double? = nil
    enum CodingKeys: String, CodingKey {
        case name, role
        case userId = "user_id"
        case joinedAt = "joined_at"
        case weekKm = "week_km"
    }
}

struct CrewLevelV3Row: Decodable, Equatable, Sendable {
    var level: Int? = nil
    var weekKm: Double? = nil
    var weekRunners: Int? = nil
    var runKm: Double? = nil
    var nextLevelKm: Double? = nil
    var staminaBonus: Double? = nil
    var rewardBonus: Double? = nil
    enum CodingKeys: String, CodingKey {
        case level
        case weekKm = "week_km"
        case weekRunners = "week_runners"
        case runKm = "run_km"
        case nextLevelKm = "next_level_km"
        case staminaBonus = "stamina_bonus"
        case rewardBonus = "reward_bonus"
    }
}

struct CrewMeetingV3Row: Decodable, Equatable, Sendable {
    let id: Int64
    var title: String? = nil
    var body: String? = nil
    var place: String? = nil
    var lat: Double? = nil
    var lng: Double? = nil
    var distanceKm: Double? = nil
    var meetAt: String? = nil
    var capacity: Int? = nil
    var hostName: String? = nil
    var attendees: Int? = nil
    var myResponse: String? = nil
    var open: Bool? = nil
    enum CodingKeys: String, CodingKey {
        case id, title, body, place, lat, lng, capacity, attendees, open
        case distanceKm = "distance_km"
        case meetAt = "meet_at"
        case hostName = "host_name"
        case myResponse = "my_response"
    }
}

struct CrewAttendeeV3Row: Decodable, Identifiable, Equatable, Sendable {
    let userId: String
    var name: String? = nil
    var host: Bool? = nil
    var owner: Bool? = nil
    var id: String { userId }
    enum CodingKeys: String, CodingKey {
        case name, host, owner
        case userId = "user_id"
    }
}

struct CrewWeekFullV3Row: Decodable, Equatable, Sendable {
    var goalKm: Int? = nil
    var km: Double? = nil
    var runners: Int? = nil
    var days: [Double?]? = nil
    var members: [CrewWeekMemberV3Row]? = nil
    enum CodingKeys: String, CodingKey {
        case km, runners, days, members
        case goalKm = "goal_km"
    }
}

extension TogetherServer {
    func crewUpdateProfile(_ crewId: String, name: String, tagline: String, leaderNote: String, imageBg: Int) async throws {
        try await callVoid("crew_update_profile", [
            "p_crew": .string(crewId), "p_name": .string(name), "p_tagline": .string(tagline), "p_leader_note": .string(leaderNote),
            "p_image_bg": .integer(imageBg), "p_image_action": .string("KEEP"), "p_image": .null,
        ])
    }

    func crewUpdateRunning(_ crewId: String, area: String, lat: Double?, lng: Double?, meetDays: Int, meetTime: Int?, distance: String?,
                           moods: [String]) async throws {
        try await callVoid("crew_update_running", [
            "p_crew": .string(crewId), "p_area": .string(area), "p_lat": lat.map { .double($0) } ?? .null, "p_lng": lng.map { .double($0) } ?? .null,
            "p_meet_days": .integer(meetDays), "p_meet_time": meetTime.map { .integer($0) } ?? .null,
            "p_distance": distance.map { .string($0) } ?? .null, "p_moods": .array(moods.map { .string($0) }),
        ])
    }

    func crewPendingApplications(_ crewId: String) async throws -> [CrewApplicationV3Row] {
        try await call { client in try await client.rpc("crew_pending_applications", params: ["p_crew": AnyJSON.string(crewId)]).execute().value }
    }

    func crewApplicationDecide(_ id: Int64, approve: Bool) async throws {
        try await callVoid("crew_application_decide", ["p_application": .integer(Int(id)), "p_approve": .bool(approve)])
    }

    func crewPerson(_ crewId: String, userId: String) async throws -> CrewPersonV3Row {
        try await call { client in
            try await client.rpc("crew_person", params: ["p_crew": AnyJSON.string(crewId), "p_user": .string(userId)]).execute().value
        }
    }

    func crewLevel(_ crewId: String) async throws -> CrewLevelV3Row {
        try await call { client in try await client.rpc("crew_level", params: ["p_crew": AnyJSON.string(crewId)]).execute().value }
    }

    func crewMeeting(_ id: Int64) async throws -> CrewMeetingV3Row {
        try await call { client in try await client.rpc("crew_meeting", params: ["p_post": AnyJSON.integer(Int(id))]).execute().value }
    }

    func crewMeetingRespond(_ id: Int64, attend: Bool) async throws {
        try await callVoid("crew_meeting_respond", ["p_post": .integer(Int(id)), "p_attend": .bool(attend)])
    }

    func crewMeetingAttendees(_ id: Int64) async throws -> [CrewAttendeeV3Row] {
        try await call { client in try await client.rpc("crew_meeting_attendees", params: ["p_post": AnyJSON.integer(Int(id))]).execute().value }
    }

    func crewWeekFull(_ crewId: String) async throws -> CrewWeekFullV3Row {
        try await call { client in
            try await client.rpc("crew_week", params: ["p_crew": AnyJSON.string(crewId), "p_week": AnyJSON.null]).execute().value
        }
    }
}

// MARK: - 공통 틀

/// 크루 화면 한 장 — 머리 · 넘기는 내용 · 아래 버튼(안드로이드 `CrewV3Page`)
struct CrewV3PageV3<Content: View, Bottom: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var content: () -> Content
    @ViewBuilder var bottom: () -> Bottom
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            CrewV3TopBar(title: title, onBack: onBack) { EmptyView() }
            ScrollView { VStack(alignment: .leading, spacing: 0) { content() }.padding(.horizontal, 16).padding(.bottom, 12) }
            VStack(spacing: 6) { bottom() }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
        }
        .background(ink.screen)
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// 이름 · 글 칸(흰 카드 안)
private struct CrewFieldV3: View {
    let label: String
    @Binding var text: String
    let max: Int
    var lines = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(alignment: .leading, spacing: 6) {
            CrewV3Label(text: label)
            CrewV3Card {
                TextField("", text: Binding(get: { text }, set: { text = String($0.prefix(max)) }), axis: lines ? .vertical : .horizontal)
                    .font(StepUpFont.sans(17, .medium)).foregroundStyle(ink.label)
                    .padding(18)
                    .frame(minHeight: lines ? 110 : 56, alignment: .topLeading)
            }
            Text("\(text.count)/\(max)").v3Text(13, ink.faint).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

// MARK: - 크루 소개 고치기 · 모임 정보 고치기

struct CrewEditProfileV3: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String
    @State private var name = ""
    @State private var tagline = ""
    @State private var note = ""
    @State private var bg = 0
    @State private var busy = false
    @State private var failed = false
    @State private var loaded = false

    var body: some View {
        CrewV3PageV3(title: L("crew_manage_profile"), onBack: { dismiss() }) {
            HStack(spacing: 12) {
                ForEach(0..<4, id: \.self) { i in
                    Button { bg = i } label: {
                        CrewEmblem(monogram: name, color: CrewV3.emblem(i), size: 60)
                            .overlay(RoundedRectangle(cornerRadius: 17).stroke(i == bg ? CrewV3.violet : .clear, lineWidth: 3).padding(-4))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 12)
            CrewFieldV3(label: L("crew_field_name"), text: $name, max: 20)
            CrewFieldV3(label: L("crew_field_tagline"), text: $tagline, max: 40)
            CrewFieldV3(label: L("crew_field_note"), text: $note, max: 200, lines: true)
            if failed { Text(L("crew_notice_failed")).v3Text(14, StepUpColors.live, .semibold).padding(.top, 8) }
        } bottom: {
            PrimaryButton(title: L("crew_edit_profile_save"), state: busy ? .loading : (name.trimmingCharacters(in: .whitespaces).isEmpty ? .disabled : .idle),
                          arrow: false) { save() }
        }
        .task {
            guard !loaded, let card = try? await model.together.server.crewCard(crewId) else { return }
            loaded = true
            name = card.name; tagline = card.tagline ?? ""; note = card.leaderNote ?? ""; bg = card.bg
        }
    }

    private func save() {
        busy = true; failed = false
        Task {
            do {
                try await model.together.server.crewUpdateProfile(crewId, name: name.trimmingCharacters(in: .whitespaces), tagline: tagline,
                                                                  leaderNote: note, imageBg: bg)
                await feed.refreshCrews()
                dismiss()
            } catch { failed = true }
            busy = false
        }
    }
}

struct CrewEditRunningV3: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let crewId: String
    @State private var area = ""
    @State private var point: GeoPoint?
    @State private var days = 0
    @State private var minute: Int?
    @State private var distance: String?
    @State private var moods: [String] = []
    @State private var busy = false
    @State private var failed = false
    @State private var loaded = false
    @State private var picking = false
    @Environment(\.colorScheme) private var scheme

    private let dayKeys = ["crew_day_mon", "crew_day_tue", "crew_day_wed", "crew_day_thu", "crew_day_fri", "crew_day_sat", "crew_day_sun"]
    private let distances = ["D1_3", "D3_5", "D5P"]
    private let moodCodes = ["WALK_FIRST", "EASY", "RECORD", "BEGINNER", "EXPERIENCED"]

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        CrewV3PageV3(title: L("crew_manage_running"), onBack: { dismiss() }) {
            CrewV3Label(text: L("crew_field_area"))
            CrewV3Card {
                CrewV3Rows(rows: [CrewV3RowItem(id: "area", label: L("crew_field_area"), value: area.isEmpty ? L("crew3_pick") : area,
                                                onClick: { picking = true })])
            }
            CrewV3Label(text: L("crew_field_schedule"))
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    chip(L(dayKeys[i]), on: days & (1 << i) != 0, ink: ink) { days ^= (1 << i) }
                }
            }
            if days != 0 {
                DatePicker("", selection: Binding(get: {
                    Calendar.current.date(byAdding: .minute, value: minute ?? 19 * 60, to: Calendar.current.startOfDay(for: Date())) ?? Date()
                }, set: { d in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                    minute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                }), displayedComponents: .hourAndMinute).labelsHidden().padding(.top, 8)
            }
            CrewV3Label(text: L("crew_field_distance"))
            HStack(spacing: 8) {
                ForEach(distances, id: \.self) { code in
                    chip(CrewWordsV3.distance(code) ?? code, on: distance == code, ink: ink) { distance = distance == code ? nil : code }
                }
            }
            CrewV3Label(text: L("crew_field_mood"))
            CrewFlowLayoutV3(spacing: 8) {
                ForEach(moodCodes, id: \.self) { code in
                    chip(CrewWordsV3.moodLong(code) ?? code, on: moods.contains(code), ink: ink) {
                        if let i = moods.firstIndex(of: code) { moods.remove(at: i) } else { moods.append(code) }
                    }
                }
            }
            if failed { Text(L("crew_notice_failed")).v3Text(14, StepUpColors.live, .semibold).padding(.top, 8) }
        } bottom: {
            PrimaryButton(title: L("crew_edit_running_save"), state: busy ? .loading : .idle, arrow: false) { save() }
        }
        .task {
            guard !loaded, let card = try? await model.together.server.crewCard(crewId) else { return }
            loaded = true
            area = card.area ?? ""; point = card.point; days = card.meetDays ?? 0; minute = card.meetTime
            distance = card.runDistance; moods = card.moods ?? []
        }
        .fullScreenCover(isPresented: $picking) {
            CrewPlacePickV3(near: point, onPick: { place in area = place.name; point = place.point; picking = false }, onBack: { picking = false })
        }
    }

    private func chip(_ text: String, on: Bool, ink: CrewV3Ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).v3Text(15, on ? .white : ink.label, .bold).lineLimit(1)
                .padding(.horizontal, 14).frame(minHeight: 42)
                .background(Capsule().fill(on ? ink.violet : ink.card))
                .overlay(Capsule().inset(by: 0.5).stroke(on ? .clear : ink.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func save() {
        busy = true; failed = false
        Task {
            do {
                try await model.together.server.crewUpdateRunning(crewId, area: area, lat: point?.lat, lng: point?.lng, meetDays: days,
                                                                  meetTime: days == 0 ? nil : (minute ?? 19 * 60), distance: distance, moods: moods)
                dismiss()
            } catch { failed = true }
            busy = false
        }
    }
}

// MARK: - 가입 신청 · 크루원

struct CrewRequestsV3: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String
    @State private var rows: [CrewApplicationV3Row]?
    @State private var failed = false
    @State private var busy: Int64?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        CrewV3PageV3(title: L("crew_requests_title"), onBack: { dismiss() }) {
            if let rows {
                if rows.isEmpty {
                    VStack(spacing: 12) {
                        PupSleepingV3(size: 140)
                        Text(L("crew_requests_empty_title")).v3Text(20, ink.label, .extraBold)
                        Text(L("crew_requests_empty_body")).v3Text(15, ink.sub).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text(L("crew_requests_heading", rows.count)).v3Text(15, ink.sub, .bold).padding(.top, 12).padding(.bottom, 8)
                    VStack(spacing: 12) { ForEach(rows) { card($0, ink) } }
                }
            } else if failed {
                RetryRow(titleKey: "crew_requests_failed") { Task { await load() } }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
            }
        } bottom: { EmptyView() }
        .task { await load() }
    }

    private func card(_ row: CrewApplicationV3Row, _ ink: CrewV3Ink) -> some View {
        CrewV3Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    CrewPersonDot(key: row.userId ?? "\(row.id)", size: 44)
                    Text(row.name ?? "").v3Text(18, ink.label, .extraBold)
                }
                let words = (row.phrases ?? []) + [row.message ?? ""].filter { !$0.isEmpty }
                if !words.isEmpty { Text(words.joined(separator: "\n")).v3Text(15, ink.label, .medium, 1.5) }
                HStack(spacing: 10) {
                    SecondaryButton(title: L("crew_review_decline"), enabled: busy == nil) { decide(row, approve: false) }
                    PrimaryButton(title: L("crew_review_approve"), state: busy == row.id ? .loading : .idle, arrow: false) { decide(row, approve: true) }
                }
            }
            .padding(18)
        }
    }

    private func load() async {
        do { rows = try await model.together.server.crewPendingApplications(crewId); failed = false } catch { if rows == nil { failed = true } }
    }

    private func decide(_ row: CrewApplicationV3Row, approve: Bool) {
        busy = row.id
        Task {
            do { try await model.together.server.crewApplicationDecide(row.id, approve: approve) } catch { feed.noticeKey = "crew_notice_failed" }
            busy = nil
            await load()
            await feed.refreshCrews()
        }
    }
}

/// 크루원 명단(U3_크루_크루원명단) — 크루장 · 이번 주 거리, 누르면 명함
struct CrewMembersV3: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let crewId: String
    let onPerson: (String) -> Void
    @State private var rows: [CrewMemberRow]?
    @State private var failed = false
    /// 러너 레벨 배지(서버 0121) — 받기 전에도 줄은 그대로
    @State private var badges: [String: Int] = [:]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        CrewV3PageV3(title: L("crew_detail_members"), onBack: { dismiss() }) {
            if let rows {
                Text(L("crew_members_heading", rows.count)).v3Text(15, ink.sub, .bold).padding(.top, 12).padding(.bottom, 8)
                CrewV3Card {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, m in
                        if i > 0 { Rectangle().fill(ink.line).frame(height: 1).padding(.horizontal, 20) }
                        Button { onPerson(m.userId) } label: {
                            HStack(spacing: 14) {
                                CrewPersonDot(key: m.userId, size: 46)
                                Text(m.name ?? "").v3Text(17, ink.label, .bold).lineLimit(1)
                                if m.role == "OWNER" {
                                    Text(L("crew3_leader")).v3Text(12, .white, .bold).padding(.horizontal, 8).padding(.vertical, 2)
                                        .background(Capsule().fill(CrewV3.violet))
                                }
                                if let mark = runnerNameMark(badges[m.userId.lowercased()]) {
                                    Text(mark).v3Text(12, ink.sub, .semibold).lineLimit(1).fixedSize()
                                }
                                Spacer(minLength: 0)
                                Text(L("crew3_km", crewKmText(m.weekKm ?? 0))).v3Number(18, ink.sub)
                                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(ink.faint)
                            }
                            .padding(.horizontal, 20).padding(.vertical, 10).frame(minHeight: 70).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if failed {
                RetryRow(titleKey: "crew_notice_failed") { Task { await load() } }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
            }
        } bottom: { EmptyView() }
        .task { await load() }
    }

    private func load() async {
        do { rows = try await model.together.server.crewRoster(crewId); failed = false } catch { if rows == nil { failed = true } }
        if let ids = rows?.map(\.userId) {
            badges = RunnerBadges.cached(ids)
            badges = await RunnerBadges.load(ids, service: model.service)
        }
    }
}

/// 크루원 명함(U3_크루_크루원프로필) — 이름 · 크루장 · 함께한 날 · 이번 주 거리, 크루장은 크루장 넘기기 · 내보내기
struct CrewPersonV3: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String
    let userId: String
    @State private var person: CrewPersonV3Row?
    @State private var ask: String?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let iOwn = feed.crew(crewId)?.isOwner == true && userId != model.together.server.currentUserID
        CrewV3PageV3(title: L("crew_member_title"), onBack: { dismiss() }) {
            if let person {
                VStack(spacing: 12) {
                    CrewPersonDot(key: person.userId, size: 96, borderWidth: 4)
                    HStack(spacing: 8) {
                        Text(person.name ?? "").v3Text(26, ink.label, .extraBold)
                        if person.role == "OWNER" {
                            Text(L("crew3_leader")).v3Text(13, .white, .bold).padding(.horizontal, 9).padding(.vertical, 3)
                                .background(Capsule().fill(CrewV3.violet))
                        }
                    }
                    if let joined = person.joinedAt.flatMap(ServerTime.ms) {
                        Text(L("crew_member_since", TogetherTime.dateTime(joined))).v3Text(15, ink.sub)
                    }
                }
                .frame(maxWidth: .infinity).padding(.top, 20)
                CrewV3Card {
                    Text((person.weekKm ?? 0) > 0 ? L("crew_member_week_km", crewKmText(person.weekKm ?? 0)) : L("crew_member_week_none"))
                        .v3Text(17, ink.label, .bold).padding(20)
                }
                .padding(.top, 20)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
            }
        } bottom: {
            if iOwn, person?.role != "OWNER" {
                SecondaryButton(title: L("crew_member_make_leader")) { ask = "leader" }
                Button { ask = "remove" } label: {
                    Text(L("crew_member_remove")).v3Text(16, tvHex(0xFFE5484D), .bold).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .task { person = try? await model.together.server.crewPerson(crewId, userId: userId) }
        .confirmationDialog(L(ask == "leader" ? "crew_member_make_leader" : "crew_member_remove"),
                            isPresented: Binding(get: { ask != nil }, set: { if !$0 { ask = nil } }), titleVisibility: .visible) {
            Button(L(ask == "leader" ? "crew_member_make_leader" : "crew_member_remove"), role: .destructive) {
                let what = ask
                Task {
                    if what == "leader" { try? await model.together.server.crewTransferOwner(crewId, userId: userId) }
                    else { try? await model.together.server.crewRemoveMember(crewId, userId: userId) }
                    await feed.refreshCrews()
                    dismiss()
                }
            }
            Button(L("common_cancel"), role: .cancel) {}
        }
    }
}

// MARK: - 주간 기록 · 모임 · 참석자 · 레벨

/// 이번 주 기록(U3_크루_주간기록) — 거리 / 목표 · 요일 막대 · 크루원
struct CrewWeekV3: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let crewId: String
    let onPerson: (String) -> Void
    @State private var week: CrewWeekFullV3Row?
    @Environment(\.colorScheme) private var scheme
    private let dayKeys = ["crew_day_mon", "crew_day_tue", "crew_day_wed", "crew_day_thu", "crew_day_fri", "crew_day_sat", "crew_day_sun"]

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        CrewV3PageV3(title: L("crewhome_week"), onBack: { dismiss() }) {
            if let week {
                let km = week.km ?? 0
                CrewStatsV3(cells: [(crewKmText(km), L("crew3_stat_week_km")), (String(week.runners ?? 0), L("crew3_stat_week_runners"))]
                            + (crewGoalPercent(goalKm: week.goalKm, doneKm: km).map { [("\($0)%", L("crew3_stat_goal"))] } ?? []))
                    .padding(.top, 12)
                CrewV3Card { bars(week.days ?? [], ink).padding(20) }.padding(.top, 14)
                let members = (week.members ?? []).sorted { ($0.km ?? 0) > ($1.km ?? 0) }
                if !members.isEmpty {
                    CrewV3Label(text: L("crewhome_week_members"))
                    CrewV3Card {
                        CrewV3Rows(rows: members.map { m in
                            CrewV3RowItem(id: m.userId, label: m.name ?? "", value: L("crew3_km", crewKmText(m.km ?? 0)), onClick: { onPerson(m.userId) })
                        })
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
            }
        } bottom: { EmptyView() }
        .task { week = try? await model.together.server.crewWeekFull(crewId) }
    }

    private func bars(_ days: [Double?], _ ink: CrewV3Ink) -> some View {
        let values: [Double] = (0..<7).map { i in i < days.count ? (days[i] ?? 0) : 0 }
        let top = max(1, values.max() ?? 1)
        return HStack(alignment: .bottom, spacing: 10) {
            ForEach(0..<7, id: \.self) { i in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 6).fill(values[i] > 0 ? ink.violet : ink.line)
                        .frame(height: max(6, 120 * values[i] / top))
                    Text(L(dayKeys[i])).v3Text(13, ink.sub)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 150, alignment: .bottom)
    }
}

/// 모임(U3_크루_모임) — 제목 · 언제 · 어디 · 거리 · 정원 · 본문 · 참석자 → 참석 / 불참
struct CrewMeetingV3: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let meetingId: Int64
    let onAttendees: () -> Void
    @State private var meeting: CrewMeetingV3Row?
    @State private var busy = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        CrewV3PageV3(title: L("crewhome_meeting_bar"), onBack: { dismiss() }) {
            if let meeting {
                Text(meeting.title ?? "").v3Text(26, ink.label, .extraBold, 1.3).padding(.top, 12)
                CrewV3Card {
                    CrewV3Rows(rows: rows(meeting))
                }
                .padding(.top, 14)
                if let body = meeting.body, !body.isEmpty {
                    CrewV3Card { Text(body).v3Text(16, ink.label, .medium, 1.55).padding(20) }.padding(.top, 14)
                }
                CrewFacesCardV3(keys: [], title: L("crewhome_meeting_attendees", meeting.attendees ?? 0), sub: nil, onClick: onAttendees)
                    .padding(.top, 14)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
            }
        } bottom: {
            if let meeting, meeting.open != false {
                let yes = meeting.myResponse == "YES"
                PrimaryButton(title: L(yes ? "crewhome_meeting_state_yes" : "crewhome_meeting_yes"), state: busy ? .loading : .idle, arrow: false) {
                    respond(true)
                }
                CrewV3TextButtonV3(text: L("crewhome_meeting_no"), muted: true) { respond(false) }
            }
        }
        .task { await load() }
    }

    private func rows(_ m: CrewMeetingV3Row) -> [CrewV3RowItem] {
        var rows: [CrewV3RowItem] = []
        if let at = m.meetAt.flatMap(ServerTime.ms) { rows.append(CrewV3RowItem(id: "w", label: L("crew3_row_when"), value: crewMeetWhenText(at))) }
        if let place = m.place, !place.isEmpty { rows.append(CrewV3RowItem(id: "p", label: L("crew3_row_place"), value: place)) }
        if let km = m.distanceKm, km > 0 { rows.append(CrewV3RowItem(id: "d", label: L("crewhome_meeting_distance"), value: "\(crewKmText(km))km")) }
        if let cap = m.capacity, cap > 0 {
            rows.append(CrewV3RowItem(id: "c", label: L("crewhome_meeting_capacity"), value: L("crew3_count_of", m.attendees ?? 0, cap)))
        }
        return rows
    }

    private func load() async { meeting = try? await model.together.server.crewMeeting(meetingId) }

    private func respond(_ attend: Bool) {
        busy = true
        Task {
            try? await model.together.server.crewMeetingRespond(meetingId, attend: attend)
            await load()
            busy = false
        }
    }
}

/// 모임 참석자(U3_크루_모임참석자)
struct CrewAttendeesV3: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let meetingId: Int64
    @State private var rows: [CrewAttendeeV3Row]?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        CrewV3PageV3(title: L("crewhome_attendees_title", rows?.count ?? 0), onBack: { dismiss() }) {
            if let rows {
                if rows.isEmpty {
                    Text(L("crewhome_attendees_empty")).v3Text(16, ink.sub).padding(.top, 40)
                } else {
                    CrewV3Card {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, a in
                            if i > 0 { Rectangle().fill(ink.line).frame(height: 1).padding(.horizontal, 20) }
                            HStack(spacing: 14) {
                                CrewPersonDot(key: a.userId, size: 44)
                                Text(a.name ?? "").v3Text(17, ink.label, .bold)
                                if a.host == true {
                                    Text(L(a.owner == true ? "crewhome_attendees_host_owner" : "crewhome_attendees_host")).v3Text(12, .white, .bold)
                                        .padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(CrewV3.violet))
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 20).frame(minHeight: 66)
                        }
                    }
                    .padding(.top, 12)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
            }
        } bottom: { EmptyView() }
        .task { rows = (try? await model.together.server.crewMeetingAttendees(meetingId)) ?? [] }
    }
}

/// 크루 레벨(U3_크루_레벨) — 레벨 · 다음 레벨까지 · 이번 주 · 보너스
struct CrewLevelV3: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let crewId: String
    @State private var row: CrewLevelV3Row?
    @State private var failed = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        CrewV3PageV3(title: L("crew_level_title"), onBack: { dismiss() }) {
            if let row {
                VStack(spacing: 10) {
                    Text(L("crew_level_value", row.level ?? 1)).v3Number(56, CrewV3.violet)
                    if let run = row.runKm, let next = row.nextLevelKm, next > 0 {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(ink.line)
                                Capsule().fill(CrewV3.violet).frame(width: geo.size.width * min(1, max(0, run / next)))
                            }
                        }
                        .frame(height: 10)
                        Text("\(crewKmText(run)) / \(crewKmText(next))km").v3Text(15, ink.sub)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 22).fill(ink.card))
                .padding(.top, 12)
                Text((row.weekRunners ?? 0) > 0 ? L("crew_level_week", row.weekRunners ?? 0, crewKmText(row.weekKm ?? 0)) : L("crew_level_week_none"))
                    .v3Text(15, ink.sub).padding(.top, 14)
                Text(L("crew_level_about")).v3Text(15, ink.label, .medium, 1.55).padding(.top, 14)
            } else if failed {
                VStack(spacing: 8) {
                    Text(L("crew_level_error_title")).v3Text(20, ink.label, .extraBold)
                    Text(L("crew_level_error_body")).v3Text(15, ink.sub)
                }
                .padding(.top, 60)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
            }
        } bottom: {
            if failed { PrimaryButton(title: L("crew_level_retry"), arrow: false) { Task { await load() } } }
        }
        .task { await load() }
    }

    private func load() async {
        do { row = try await model.together.server.crewLevel(crewId); failed = false } catch { failed = true }
    }
}
