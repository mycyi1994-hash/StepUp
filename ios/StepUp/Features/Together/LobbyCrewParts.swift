import MapKit
import SwiftUI

/// 크루 대기실의 코스 · 신발 줄 — 진행자는 코스를 정하고 · 바꾸고 · 뺀다(안드로이드 `CrewRooms` 코스 시트 · `CrewCourseDraw`),
/// 모두 크루 러닝에 신을 신발을 고른다(`party_pick_shoe`).
struct LobbyCrewRows: View {
    @Environment(AppModel.self) private var model
    let state: PartyStateRow

    @State private var choosingCourse = false
    @State private var choosingShoe = false

    private var party: PartyStore { model.together }

    var body: some View {
        TogetherCard {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("crew5_courses_current")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                    Text(courseText).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                }
                Spacer(minLength: 8)
                if state.iAmHost {
                    Button(L(hasCourse ? "crew5_course_change_title" : "crew5_course_set")) { choosingCourse = true }
                        .stepUpText(StepUpType.smallButton)
                        .buttonStyle(.bordered)
                        .tint(StepUpColors.primary)
                        .disabled(party.busy)
                }
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("crew5_lobby_shoe")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                    Text(shoeText).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                }
                Spacer(minLength: 8)
                Button(L("run_free_check_change")) { choosingShoe = true }
                    .stepUpText(StepUpType.smallButton)
                    .buttonStyle(.bordered)
                    .tint(StepUpColors.primary)
            }
        }
        .sheet(isPresented: $choosingCourse) {
            CourseChooseSheet(hasCourse: hasCourse)
        }
        .sheet(isPresented: $choosingShoe) {
            LobbyShoeSheet()
        }
    }

    private var hasCourse: Bool { !(state.courseName ?? "").isEmpty }

    private var courseText: String {
        guard let name = state.courseName, !name.isEmpty else { return L("crew5_course_free") }
        return L("crew3_course_value", name, String(format: "%.1f", state.courseKm ?? 0))
    }

    private var shoeText: String {
        if let name = party.pickedShoeName { return name }
        if let worn = model.run.home.shoe { return RunShoeText.name(worn) }
        return "—"
    }
}

/// 코스 고르기 — 코스 없이(빼기) · 지도에서 직접 그리기 · 공유 코스
struct CourseChooseSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let hasCourse: Bool

    @State private var shared: [CourseRow] = []
    @State private var loading = true
    @State private var failed = false
    @State private var drawing = false
    @State private var sending = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(L("crew5_course_change_note"))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                    Button { drawing = true } label: {
                        row(L("crew5_courses_draw"), L("crew5_courses_draw_body"), "scribble.variable")
                    }
                    if hasCourse {
                        Button { apply(nil) } label: {
                            row(L("crew5_course_remove"), L("crew5_course_free_sub"), "xmark.circle")
                        }
                    }
                }
                Section(L("crew5_courses_shared")) {
                    if loading {
                        Text(L("crew5_courses_loading")).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                    } else if failed {
                        Text(L("crew5_courses_shared_failed")).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    ForEach(shared) { course in
                        Button {
                            if let room = RoomCourse.of(course) { apply(room) }
                        } label: {
                            row(course.name, L("crew5_courses_item_km", String(format: "%.1f", course.distanceKm)), "map")
                        }
                        .disabled(RoomCourse.of(course) == nil)
                    }
                }
            }
            .disabled(sending)
            .navigationTitle(L("crew5_courses_header"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("common_cancel")) { dismiss() } }
            }
            .navigationDestination(isPresented: $drawing) {
                CourseDrawView { course in apply(course) }
            }
            .task {
                do {
                    shared = try await model.together.server.sharedCourses()
                } catch {
                    failed = true
                }
                loading = false
            }
        }
    }

    private func row(_ title: String, _ sub: String, _ icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(StepUpColors.primary).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                Text(sub).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
    }

    private func apply(_ course: RoomCourse?) {
        sending = true
        Task {
            let ok = await model.together.setCourse(course)
            sending = false
            if ok { dismiss() }
        }
    }
}

/// 지도에서 코스 그리기 — 누른 곳을 차례로 잇는다(점 사이 곧은 줄 · 300점 · 100km)
struct CourseDrawView: View {
    @Environment(AppModel.self) private var model
    let onUse: (RoomCourse) -> Void

    @State private var points: [GeoPoint] = []
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)

    var body: some View {
        let km = CourseRules.pathKm(points)
        VStack(spacing: 0) {
            MapReader { proxy in
                Map(position: $position) {
                    if points.count >= 2 {
                        MapPolyline(coordinates: points.map(\.coordinate))
                            .stroke(StepUpColors.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    }
                    ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                        Annotation("", coordinate: point.coordinate) {
                            Circle()
                                .fill(index == 0 ? Color.white : StepUpColors.primary)
                                .frame(width: index == 0 ? 14 : 10, height: index == 0 ? 14 : 10)
                                .overlay(Circle().stroke(StepUpColors.primary, lineWidth: 2))
                        }
                    }
                }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
                .onTapGesture { location in
                    guard points.count < CourseRules.drawMaxPoints, let coordinate = proxy.convert(location, from: .local) else { return }
                    points.append(GeoPoint(lat: coordinate.latitude, lng: coordinate.longitude))
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(L("crew5_draw_hint")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                Text(L("crew5_draw_summary", String(format: "%.2f", km), points.count))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                if km > CourseRules.kmMax {
                    Text(L("crew5_draw_too_long", Int(CourseRules.kmMax))).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.live)
                } else if points.count >= CourseRules.drawMaxPoints {
                    Text(L("crew5_draw_too_many", CourseRules.drawMaxPoints)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.live)
                }
                HStack(spacing: 8) {
                    Button(L("crew5_draw_undo")) { if !points.isEmpty { points.removeLast() } }
                        .disabled(points.isEmpty)
                    Button(L("crew5_draw_loop")) {
                        if points.count >= 2, let first = points.first, first != points.last { points.append(first) }
                    }
                    .disabled(points.count < 2)
                    Button(L("crew5_draw_clear")) { points = [] }
                        .disabled(points.isEmpty)
                }
                .stepUpText(StepUpType.smallButton)
                .buttonStyle(.bordered)
                PrimaryButton(title: L("crew5_draw_use"), state: CourseRules.drawnUsable(points) ? .idle : .disabled, arrow: false) {
                    onUse(RoomCourse.drawn(name: L("crew5_draw_name"), points: points))
                }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.vertical, 12)
            .background(StepUpColors.background)
        }
        .navigationTitle(L("crew5_draw_header"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 크루 러닝에 신을 신발 — 내 신발 가운데 하나(서버가 내 것 · 앱 안 신발인지 다시 본다)
struct LobbyShoeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var shoes: [RunShoe]?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if failed {
                    RetryRow(titleKey: "crew_notice_failed") { Task { await load() } }
                } else if shoes == nil {
                    ProgressView().frame(maxWidth: .infinity)
                }
                ForEach(shoes ?? [], id: \.id) { shoe in
                    Button {
                        Task {
                            await model.together.pickShoe(shoe.equipped ? nil : shoe.id, name: RunShoeText.name(shoe))
                            dismiss()
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(RunShoeText.name(shoe)).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                                Text("Lv.\(shoe.level), \(Int(shoe.durability.rounded()))%")
                                    .stepUpText(StepUpType.caption)
                                    .foregroundStyle(StepUpColors.secondaryLabel)
                            }
                            Spacer()
                            if picked(shoe) {
                                Image(systemName: "checkmark").foregroundStyle(StepUpColors.primary)
                            }
                        }
                    }
                    .accessibilityAddTraits(picked(shoe) ? .isSelected : [])
                }
            }
            .navigationTitle(L("crew5_shoes_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("common_cancel")) { dismiss() } }
            }
            .task { await load() }
        }
    }

    private func picked(_ shoe: RunShoe) -> Bool {
        if let id = model.together.pickedShoeId { return id == shoe.id }
        return shoe.equipped
    }

    private func load() async {
        failed = false
        if let list = await model.run.home.api.shoes() {
            shoes = list
        } else {
            failed = true
        }
    }
}
