import MapKit
import SwiftUI

// 크루 달리기 열기 — 만나서(안드로이드 `walk/CrewOpenV3.kt` crewopen-03 · meet-01 장소 · 02 코스 · 03 그리기 · 04 달력 · 05 시각 · 07 열었어요).
// 지도 위 정원만큼 빈 자리 · 장소 · 코스 / 언제(오늘 · 내일 · 주말 · 다른 날) · 시각 · 정원 → "크루 달리기 열기" → 열었어요(공유 · 방으로 가기).

/// 기본 출발 시각 — 지금 + 15분을 다음 정각 · 30분으로(안드로이드 `defaultPlanAt`)
func crewDefaultPlanAt(now: Int64 = RunController.nowMs()) -> Int64 {
    let calendar = Calendar.current
    var date = Date(timeIntervalSince1970: TimeInterval(now + 15 * 60_000) / 1000)
    date = calendar.date(bySetting: .second, value: 0, of: date) ?? date
    let minute = calendar.component(.minute, from: date)
    if minute != 0 && minute != 30 {
        if minute < 30 {
            date = calendar.date(byAdding: .minute, value: 30 - minute, to: date) ?? date
        } else {
            date = calendar.date(byAdding: .minute, value: 60 - minute, to: date) ?? date
        }
    }
    return Int64(date.timeIntervalSince1970 * 1000)
}

/// 날짜 배번 셋째 칸 — 내일 다음의 가장 가까운 주말(안드로이드 `weekendAfterTomorrow`)
func crewWeekendAfterTomorrow(_ today: Date) -> Date {
    let calendar = Calendar.current
    for d in 2...8 {
        if let day = calendar.date(byAdding: .day, value: d, to: today), calendar.isDateInWeekend(day) { return day }
    }
    return calendar.date(byAdding: .day, value: 2, to: today) ?? today
}

/// 만나서 정하기 그림(안드로이드 `CrewMeetSetupContent`)
struct CrewMeetSetupV3Content: View {
    let placeName: String?
    let courseLine: String?
    let day: Date
    let minuteOfDay: Int
    let capacity: Int
    let center: GeoPoint?
    let busy: Bool
    let problem: String?
    var today: Date = Date()
    var onBack: () -> Void = {}
    var onPlace: () -> Void = {}
    var onCourse: () -> Void = {}
    var onDay: (Date) -> Void = { _ in }
    var onCalendar: () -> Void = {}
    var onTime: () -> Void = {}
    var onCapacity: (Int) -> Void = { _ in }
    var onOpen: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    private var planAt: Int64 {
        let start = Calendar.current.startOfDay(for: day)
        return Int64(start.timeIntervalSince1970 * 1000) + Int64(minuteOfDay) * 60_000
    }

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let past = planAt < RunController.nowMs() - 5 * 60_000
        VStack(spacing: 0) {
            CrewV3TopBar(title: L("crew3_mode_meet"), onBack: onBack) { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    CrewV3Card {
                        CrewV3MapBox(center: center, spanMeters: 650) {
                            ZStack(alignment: .topTrailing) {
                                CrewSeatRing(capacity: capacity, taken: []).padding(.vertical, 10)
                                CrewMapPill(text: L("crew3_capacity_upto", capacity), accent: true).padding(14)
                            }
                        }
                        .frame(height: min(420, max(220, UIScreen.main.bounds.height * 0.42)))
                        Rectangle().fill(ink.line).frame(height: 1)
                        CrewV3Rows(rows: [
                            CrewV3RowItem(id: "crew3-meet-place", label: L("crew3_row_place"), value: placeName ?? L("crew3_pick"), onClick: onPlace),
                            CrewV3RowItem(id: "crew3-meet-course", label: L("crew3_row_course"), value: courseLine ?? L("crew3_course_none"), onClick: onCourse),
                        ])
                    }
                    CrewV3Label(text: L("crew3_row_when"))
                    dayBibs
                    Spacer().frame(height: 12)
                    HStack(spacing: 10) {
                        Button(action: onTime) {
                            CrewV3Card {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(L("crew3_row_time")).v3Text(15, ink.sub, .semibold)
                                    timeValue(ink)
                                }
                                .padding(.horizontal, 20).padding(.vertical, 16)
                            }
                        }
                        .buttonStyle(.plain)
                        CrewV3Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L("crew3_row_capacity")).v3Text(15, ink.sub, .semibold)
                                stepper(ink)
                            }
                            .padding(.horizontal, 20).padding(.vertical, 16)
                        }
                    }
                    if past { Text(L("crew3_time_past")).v3Text(14, StepUpColors.live, .semibold).padding(.top, 10).padding(.leading, 4) }
                    if let problem { Text(L(problem)).v3Text(14, StepUpColors.live, .semibold).padding(.top, 10).padding(.leading, 4) }
                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, 16)
            }
            PrimaryButton(title: L("crew3_open_submit"), state: busy ? .loading : (placeName == nil || past ? .disabled : .idle), action: onOpen)
                .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
        }
        .background(ink.screen)
        .accessibilityIdentifier("crew3-meet")
    }

    private var dayBibs: some View {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let weekend = crewWeekendAfterTomorrow(today)
        let custom = !calendar.isDate(day, inSameDayAs: today) && !calendar.isDate(day, inSameDayAs: tomorrow)
            && !calendar.isDate(day, inSameDayAs: weekend)
        return HStack(spacing: 10) {
            CrewBibV3(top: L("crew3_today"), bottom: monthDay(today), selected: calendar.isDate(day, inSameDayAs: today)) { onDay(today) }
            CrewBibV3(top: L("crew3_tomorrow"), bottom: monthDay(tomorrow), selected: calendar.isDate(day, inSameDayAs: tomorrow)) { onDay(tomorrow) }
            CrewBibV3(top: weekday(weekend), bottom: monthDay(weekend), selected: calendar.isDate(day, inSameDayAs: weekend)) { onDay(weekend) }
            CrewBibV3(top: custom ? monthDay(day) : L("crew3_other_day"), bottom: custom ? weekday(day) : L("crew3_calendar"),
                      selected: custom, action: onCalendar)
        }
    }

    private func monthDay(_ date: Date) -> String {
        let p = Calendar.current.dateComponents([.month, .day], from: date)
        return L("crew3_month_day", p.month ?? 1, p.day ?? 1)
    }

    private func weekday(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = CrewRoomTime.locale
        f.dateFormat = "EEE"
        return f.string(from: date)
    }

    /// "8:30 오후" — 큰 숫자 · 작은 오전 / 오후
    private func timeValue(_ ink: CrewV3Ink) -> some View {
        let h = minuteOfDay / 60, m = minuteOfDay % 60
        let h12 = h % 12 == 0 ? 12 : h % 12
        let full = crewTimeOfDay(minuteOfDay)
        let ampm = full.replacingOccurrences(of: String(format: "%d:%02d", h12, m), with: "").trimmingCharacters(in: .whitespaces)
        return HStack(alignment: .bottom, spacing: 6) {
            Text(String(format: "%d:%02d", h12, m)).v3Number(32, ink.label)
            Text(ampm).v3Text(16, ink.label, .bold).padding(.bottom, 2)
        }
    }

    private func stepper(_ ink: CrewV3Ink) -> some View {
        HStack(spacing: 0) {
            stepButton("minus", enabled: capacity > 2) { onCapacity(capacity - 1) }
            Text(String(capacity)).v3Number(30, ink.label).frame(maxWidth: .infinity)
            stepButton("plus", enabled: capacity < 20) { onCapacity(capacity + 1) }
        }
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        let ink = CrewV3Ink.of(scheme)
        return Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .bold)).foregroundStyle(enabled ? ink.violetText : ink.faint)
                .frame(width: 44, height: 44).background(Circle().fill(ink.violetSoft))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// 열었어요(meet-07) — 정원만큼 빈 자리 · "○○에 알렸어요" · 장소 · 코스 · 언제 · 정원 → 공유 · 방으로 가기
struct CrewOpenedV3Content: View {
    let crewName: String
    let placeName: String?
    let courseLine: String?
    let planAt: Int64
    let capacity: Int
    let shareText: String
    var onClose: () -> Void = {}
    var onRoom: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            CrewV3TopBar(title: "", close: true, onBack: onClose) { EmptyView() }
            ScrollView {
                VStack(spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        CrewSeatRing(capacity: capacity, taken: [])
                        CrewMapPill(text: L("crew3_waiting_crew"), accent: true).padding(.top, 18)
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .padding(.horizontal, 8)
                    Spacer().frame(height: 12)
                    Text(L("crew3_opened_title", crewName)).v3Text(25, ink.label, .extraBold, 1.3).multilineTextAlignment(.center)
                    Spacer().frame(height: 18)
                    CrewV3Card { CrewV3Rows(rows: rows) }
                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, 16)
            }
            VStack(spacing: 6) {
                ShareLink(item: shareText) {
                    HStack {
                        Text(L("crew3_share_link")).stepUpText(StepUpType.button)
                        Spacer()
                        ZStack {
                            Circle().fill(Color.white)
                            Image(systemName: "arrow.right").font(.system(size: 17, weight: .bold)).foregroundStyle(StepUpColors.primary)
                        }
                        .frame(width: 40, height: 40)
                    }
                    .foregroundStyle(StepUpColors.onPrimary)
                    .padding(.leading, 24).padding(.trailing, 7)
                    .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                    .background(Capsule().fill(StepUpColors.primary))
                }
                CrewV3TextButtonV3(text: L("crew3_go_room"), action: onRoom)
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
        }
        .background(ink.screen)
        .accessibilityIdentifier("crew3-opened")
    }

    private var rows: [CrewV3RowItem] {
        var rows: [CrewV3RowItem] = []
        if let placeName { rows.append(CrewV3RowItem(id: "p", label: L("crew3_row_place"), value: placeName)) }
        rows.append(CrewV3RowItem(id: "c", label: L("crew3_row_course"), value: courseLine ?? L("crew3_course_none")))
        rows.append(CrewV3RowItem(id: "w", label: L("crew3_row_when"), value: crewMeetWhenText(planAt)))
        rows.append(CrewV3RowItem(id: "n", label: L("crew3_row_capacity"), value: L("crew3_people_n", capacity)))
        return rows
    }
}

/// 장소 고르기(meet-01) — 찾기 · 지도를 눌러 고른다(가운데 "여기서 만나요" 핀)
struct CrewPlacePickV3: View {
    let near: GeoPoint?
    let onPick: (StoryPlace) -> Void
    let onBack: () -> Void
    @State private var query = ""
    @State private var results: [StoryPlace] = []
    @State private var picked: StoryPlace?
    @State private var centered: StoryPlace?
    @State private var center: GeoPoint?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        ZStack(alignment: .top) {
            CrewPanMapV3(start: near ?? GeoPoint(lat: 37.5665, lng: 126.9780)) { point in
                center = point
                picked = nil
                Task {
                    let found = await PlaceSearch.nameAt(point)
                    if center == point { centered = found ?? StoryPlace(name: L("crew3_place_here"), address: "", lat: point.lat, lng: point.lng) }
                }
            }
            .overlay {
                // 가운데 핀 — 지도를 움직여 고른다(안드로이드 "여기서 만나요" 알약 + 핀)
                VStack(spacing: 0) {
                    CrewMapPill(text: L("crew3_place_here"), accent: true)
                    CrewPlaceIcon(color: CrewV3.violet, size: 46)
                }
                .offset(y: -22)
                .allowsHitTesting(false)
            }
            .ignoresSafeArea()
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button(action: onBack) {
                        Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(ink.label)
                            .frame(width: 52, height: 52).background(Circle().fill(ink.card))
                    }
                    .buttonStyle(.plain)
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(ink.sub)
                        TextField(L("crew3_place_search"), text: $query).font(StepUpFont.sans(16, .medium)).submitLabel(.search)
                            .onSubmit { Task { results = await PlaceSearch.search(query, near: near) ?? [] } }
                    }
                    .padding(.horizontal, 18).frame(height: 52).background(Capsule().fill(ink.card))
                }
                if !results.isEmpty {
                    CrewV3Card {
                        ForEach(Array(results.prefix(6).enumerated()), id: \.offset) { i, place in
                            if i > 0 { Rectangle().fill(ink.line).frame(height: 1) }
                            Button { picked = place; results = [] } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.name).v3Text(16, ink.label, .bold)
                                    Text(place.address).v3Text(13, ink.sub).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18).padding(.vertical, 10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(12)
            VStack {
                Spacer()
                if let picked = picked ?? centered {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(picked.name).v3Text(20, ink.label, .extraBold)
                        if !picked.address.isEmpty { Text(picked.address).v3Text(14, ink.sub) }
                        PrimaryButton(title: L("crew3_place_pick"), arrow: false) { onPick(picked) }
                    }
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 26).fill(ink.card))
                    .padding(12)
                }
            }
        }
        .accessibilityIdentifier("crew3-place")
    }
}

/// 코스 고르기(meet-02 · 03) — 지도에서 직접 그리기 · 공유 코스 · 코스 없이
struct CrewCoursePickV3: View {
    @Environment(AppModel.self) private var model
    let onPick: (RoomCourse?) -> Void
    let onBack: () -> Void
    @State private var shared: [CourseRow] = []
    @State private var drawing = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            CrewV3TopBar(title: L("crew3_row_course"), onBack: onBack) { EmptyView() }
            ScrollView {
                VStack(spacing: 0) {
                    CrewV3Card {
                        CrewV3Rows(rows: [
                            CrewV3RowItem(id: "draw", label: L("crew3_course_draw"), value: "", onClick: { drawing = true }),
                            CrewV3RowItem(id: "none", label: L("crew3_course_none"), value: "", onClick: { onPick(nil) }),
                        ])
                    }
                    if !shared.isEmpty {
                        CrewV3Label(text: L("crew3_course_crew"))
                        CrewV3Card {
                            CrewV3Rows(rows: shared.compactMap { row in
                                guard let course = RoomCourse.of(row) else { return nil }
                                return CrewV3RowItem(id: "c\(row.id)", label: course.name, value: "\(crewCourseKmText(course.km))km", onClick: { onPick(course) })
                            })
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .background(ink.screen)
        .task { shared = (try? await model.together.server.sharedCourses()) ?? [] }
        .fullScreenCover(isPresented: $drawing) {
            NavigationStack { CourseDrawView { course in drawing = false; onPick(course) } }
        }
    }
}


/// 움직이는 지도 — 손으로 끌고 확대하고, 멈출 때마다 가운데 자리를 알린다(안드로이드 `StepUpMap(interactive, onViewport)` — 가운데 고정 핀 고르기)
struct CrewPanMapV3: UIViewRepresentable {
    let start: GeoPoint
    var spanMeters: CLLocationDistance = 800
    let onCenter: (GeoPoint) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCenter: onCenter) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.addOverlay(StepUpTileOverlay(), level: .aboveLabels)
        map.delegate = context.coordinator
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.setRegion(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: start.lat, longitude: start.lng),
                                         latitudinalMeters: spanMeters, longitudinalMeters: spanMeters), animated: false)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.onCenter = onCenter
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var onCenter: (GeoPoint) -> Void
        init(onCenter: @escaping (GeoPoint) -> Void) { self.onCenter = onCenter }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tiles = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: tiles) }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            let c = mapView.centerCoordinate
            onCenter(GeoPoint(lat: c.latitude, lng: c.longitude))
        }
    }
}
