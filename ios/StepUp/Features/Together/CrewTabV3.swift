import SwiftUI
import UIKit

// 함께 뛰기 › 크루 탭(안드로이드 `community/CrewTabV3.kt` · `walk/CrewRoomListV3.kt` · `walk/CrewV3Kit.kt` 의 지도 · 자리 부품).
// - 크루가 없으면 크루 찾기(crew-01): 스댕이 띠 · 범위 칩(내 동네 근처 · 전국 · 모집 중) · 크루 줄 → "크루 만들기".
// - 크루가 있으면 내 크루(crew-07): 크루 머리(오른쪽 "다른 크루 찾기") · 예정 러닝(첫 방은 큰 카드) → "크루 달리기 열기".

/// 크루 탭의 "내 동네 근처" 반경(km — 안드로이드 `NEAR_RADIUS_KM`)
private let crewNearRadiusKm = 5.0

// MARK: - 방 한 칸(화면용)

/// 크루의 예정 러닝 한 칸 — 서버 `party_rooms` 의 방을 화면이 쓰는 값으로(안드로이드 `CrewRoom`)
struct CrewRoomCardV3: Equatable, Identifiable {
    let id: Int64
    let name: String
    let status: String
    let members: Int
    let capacity: Int
    let mine: Bool
    let kicked: Bool
    let remote: Bool
    let meetPlace: String?
    let meetPoint: GeoPoint?
    let course: RoomCourse?
    /// 출발 예정 시각(ms, 0 이면 없음)
    let planAtMs: Int64
    let memberNames: [String]

    var open: Bool { status == "LOBBY" }
    var full: Bool { members >= capacity }
    /// 들어가기 전에 방 화면을 보일까 — 만나서 방이고 아직 들어가지 않았다(안드로이드 `needsPreview`)
    var needsPreview: Bool { !remote && !mine }

    static func of(_ row: PartyRoomRow) -> CrewRoomCardV3 {
        let points = CourseRules.decode(row.courseTrack ?? "")
        let course: RoomCourse? = (row.courseName?.isEmpty == false)
            ? RoomCourse(name: row.courseName ?? "", km: row.courseKm ?? 0, points: points) : nil
        var meet: GeoPoint?
        if let lat = row.meetLat, let lng = row.meetLng { meet = GeoPoint(lat: lat, lng: lng) }
        return CrewRoomCardV3(
            id: row.id, name: row.name ?? "", status: row.status ?? "LOBBY", members: row.count, capacity: row.cap,
            mine: row.isMine, kicked: row.kicked ?? false, remote: row.isRemote, meetPlace: row.meetPlace, meetPoint: meet,
            course: course, planAtMs: row.planAt.flatMap(ServerTime.ms) ?? 0, memberNames: row.memberNames ?? [])
    }

    /// 큰 카드 · 줄의 순서 — 내가 들어간 방, 그다음 출발이 가까운 방(안드로이드 `upcomingRooms`)
    static func upcoming(_ rooms: [CrewRoomCardV3]) -> [CrewRoomCardV3] {
        rooms.filter { $0.open && !$0.kicked }.sorted { a, b in
            if a.mine != b.mine { return a.mine }
            let pa = a.planAtMs > 0 ? a.planAtMs : Int64.max
            let pb = b.planAtMs > 0 ? b.planAtMs : Int64.max
            if pa != pb { return pa < pb }
            return a.id > b.id
        }
    }
}

/// 안드로이드 `CrewRules.km` — 100 이상은 정수, 아니면 소수 한 자리(끝 0 은 뗌)
func crewKmText(_ value: Double) -> String {
    let v = max(0, value)
    if v >= 100 { return String(Int(v.rounded())) }
    let tenth = (v * 10).rounded() / 10
    if tenth == tenth.rounded() { return String(Int(tenth)) }
    return String(format: "%.1f", tenth)
}

/// 안드로이드 `courseKm` — 거의 정수면 정수, 아니면 소수 한 자리
func crewCourseKmText(_ km: Double) -> String {
    let frac = km.truncatingRemainder(dividingBy: 1)
    return (frac < 0.05 || frac > 0.95) ? String(format: "%.0f", km) : String(format: "%.1f", km)
}

/// 방 시각 글(안드로이드 `roomClock` · `roomDay` · `roomDayTime`)
enum CrewRoomTime {
    static var locale: Locale { Locale(identifier: Bundle.main.preferredLocalizations.first ?? "ko") }

    static func clock(_ ms: Int64) -> String {
        guard ms > 0 else { return "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
    }

    /// "오늘" · "내일" · "토요일"(이번 주) · "12/9 수"
    static func day(_ ms: Int64) -> String {
        guard ms > 0 else { return "" }
        let calendar = Calendar.current
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000)
        let diff = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: date)).day ?? 0
        if diff == 0 { return L("crew3_today") }
        if diff == 1 { return L("crew3_tomorrow") }
        let f = DateFormatter()
        f.locale = locale
        if diff > 0 && diff < 7 {
            f.dateFormat = "EEEE"
            return f.string(from: date)
        }
        let parts = calendar.dateComponents([.month, .day], from: date)
        f.dateFormat = "EEE"
        return "\(L("crew3_month_day", parts.month ?? 1, parts.day ?? 1)) \(f.string(from: date))"
    }

    static func dayTime(_ ms: Int64) -> String { ms > 0 ? L("crew3_day_time", day(ms), clock(ms)) : "" }

    /// 방 한 줄 설명 — 랜선이면 "각자 있는 곳에서 같은 시각에", 만나서면 만나는 곳 · 코스
    static func sub(_ room: CrewRoomCardV3) -> String {
        if room.remote { return L("crew3_mode_remote_sub") }
        var parts: [String] = []
        if let place = room.meetPlace, !place.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(place) }
        if let course = room.course { parts.append(L("crew3_course_value", course.name, crewCourseKmText(course.km))) }
        let line = joinShownV3(parts)
        return line.isEmpty ? L("crew3_mode_meet_short") : line
    }
}

/// 속성 나열(안드로이드 `joinShown` — 한 · 영 ", " · 일 「、」 · 중 「，」)
func joinShownV3(_ parts: [String]) -> String {
    let lang = Bundle.main.preferredLocalizations.first ?? "ko"
    let sep = lang.hasPrefix("ja") ? "、" : (lang.hasPrefix("zh") ? "，" : ", ")
    return parts.filter { !$0.isEmpty }.joined(separator: sep)
}

extension View {
    /// 안드로이드 `v3Number` — 숫자 글꼴 · 굵게 · 줄 높이 1.05
    func v3Number(_ size: CGFloat, _ color: Color) -> some View {
        stepUpText(StepUpTextStyle(size: size, weight: .bold, trackingEm: 0, lineHeight: 1.05, isNumber: true, italic: false))
            .foregroundStyle(color)
    }
}

// MARK: - 지도 · 자리(안드로이드 CrewV3Kit)

/// 한국 전체(랜선 방 지도 — 안드로이드 `KoreaSpan`)
let crewKoreaSpan: [GeoPoint] = [GeoPoint(lat: 38.2, lng: 126.1), GeoPoint(lat: 34.7, lng: 129.4)]

/// 지도 — 가운데 [center] 둘레 [spanMeters](또는 [focus] 가 다 들어오게). 자리를 모르면 옅은 바탕. 어두운 테마는 38% 덮음(안드로이드 `CrewV3Map`)
struct CrewV3MapBox<Overlay: View>: View {
    let center: GeoPoint?
    var spanMeters: Double = 700
    var focus: [GeoPoint]?
    var dim = false
    var route: [GeoPoint] = []
    /// 맞춘 뒤 더 당겨 보기(안드로이드 `StepUpMap(magnify)`)
    var magnify: Double = 1
    /// 맞출 때 가장자리(pt) — 앱 지도는 40 으로 맞추므로 그보다 작으면 그만큼 당긴다(안드로이드 전국 지도는 거의 가장자리 없이 맞춘다)
    var edge: CGFloat = 40
    /// 지도 좌표로 그릴 것(내 자리 · 사람) — 지도의 투영을 받는다
    var projected: ((CrewMapProjection) -> AnyView)? = nil
    @ViewBuilder var overlay: () -> Overlay
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let raw: [GeoPoint] = focus ?? (center.map { crewRangeSpan($0, meters: spanMeters) } ?? [])
        GeometryReader { geo in
            let points: [GeoPoint] = CrewMapProjection.shrink(raw, by: magnify * edgeFactor(geo.size))
            ZStack {
                (ink.dark ? tvHex(0xFF1A2233) : tvHex(0xFFEDEBE4))
                if !points.isEmpty {
                    mapLayer(points: points, size: geo.size)
                    if ink.dark || dim { Color.black.opacity(dim ? 0.45 : 0.38) }
                    if let projected { projected(CrewMapProjection(focus: points, size: geo.size)) }
                }
                overlay()
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .clipped()
    }

    /// 가장자리 [edge] 로 맞춘 것과 같게 — 40 으로 맞추는 지도에 넘길 네모를 줄이는 배율
    private func edgeFactor(_ size: CGSize) -> Double {
        guard edge < 40, size.width > 80, size.height > 80 else { return 1 }
        let w = Double((size.width - 2 * edge) / (size.width - 80))
        let h = Double((size.height - 2 * edge) / (size.height - 80))
        return max(1, min(w, h))
    }

    @ViewBuilder private func mapLayer(points: [GeoPoint], size: CGSize) -> some View {
        if let provider = CrewMapShot.provider {
            if let image = provider(points, route, size) {
                Image(uiImage: image).resizable().frame(width: size.width, height: size.height)
            }
        } else {
            StepUpTileMap(focus: points, content: TileMapContent(route: route, pins: [], routeColor: UIColor(CrewV3.violet)))
                .allowsHitTesting(false)
        }
    }
}

/// 캡처가 정하는 지도 그림(앱에서는 nil — 진짜 지도)
@MainActor
enum CrewMapShot {
    static var provider: ((_ focus: [GeoPoint], _ route: [GeoPoint], _ size: CGSize) -> UIImage?)?
}

/// 지도의 투영 — [focus] 를 가장자리 40pt 안에 맞춘 연속 배율(앱 `StepUpTileMap.fit` 의 setVisibleMapRect 와 같은 식)
struct CrewMapProjection {
    /// 줌 0(256 칸) 세계 좌표 한 칸이 화면 몇 pt 인가
    let scale: Double
    let mid: CGPoint
    let size: CGSize

    init(focus: [GeoPoint], size: CGSize) {
        self.size = size
        let ws = focus.map(CrewMapProjection.world)
        let minX = ws.map(\.x).min() ?? 0, maxX = ws.map(\.x).max() ?? 0
        let minY = ws.map(\.y).min() ?? 0, maxY = ws.map(\.y).max() ?? 0
        mid = CGPoint(x: (minX + maxX) / 2, y: (minY + maxY) / 2)
        let w = Double(max(1, size.width - 80)), h = Double(max(1, size.height - 80))
        let rw = Double(maxX - minX), rh = Double(maxY - minY)
        var fit = Double.greatestFiniteMagnitude
        if rw > 0 { fit = min(fit, w / rw) }
        if rh > 0 { fit = min(fit, h / rh) }
        scale = fit == .greatestFiniteMagnitude ? pow(2, 15) : fit
    }

    static func world(_ p: GeoPoint) -> CGPoint {
        let s = sin(p.lat * .pi / 180)
        let x: Double = (p.lng + 180) / 360 * 256
        let y: Double = (0.5 - log((1 + s) / (1 - s)) / (4 * Double.pi)) * 256
        return CGPoint(x: x, y: y)
    }

    func screen(_ p: GeoPoint) -> CGPoint {
        let w = CrewMapProjection.world(p)
        let k = CGFloat(scale)
        let x: CGFloat = (w.x - mid.x) * k + size.width / 2
        let y: CGFloat = (w.y - mid.y) * k + size.height / 2
        return CGPoint(x: x, y: y)
    }

    /// 가운데로 [factor] 만큼 줄인 네모(더 당겨 보기)
    static func shrink(_ points: [GeoPoint], by factor: Double) -> [GeoPoint] {
        guard factor > 1, points.count >= 2 else { return points }
        let lats = points.map(\.lat), lngs = points.map(\.lng)
        let cLat = ((lats.max() ?? 0) + (lats.min() ?? 0)) / 2, cLng = ((lngs.max() ?? 0) + (lngs.min() ?? 0)) / 2
        return points.map { GeoPoint(lat: cLat + ($0.lat - cLat) / factor, lng: cLng + ($0.lng - cLng) / factor) }
    }
}

/// 가운데 둘레 [meters] — 동서 두 점(안드로이드 `rangeSpan`)
func crewRangeSpan(_ center: GeoPoint, meters: Double) -> [GeoPoint] {
    let dLng = meters / (111_320.0 * max(0.01, cos(center.lat * .pi / 180)))
    return [GeoPoint(lat: center.lat, lng: center.lng + dLng), GeoPoint(lat: center.lat, lng: center.lng - dLng)]
}

/// 빈 자리 — 옅은 보라 동그라미 · 점선 테두리(안드로이드 `EmptySeat`)
private struct CrewEmptySeat: View {
    let size: CGFloat
    let ink: CrewV3Ink

    var body: some View {
        ZStack {
            Circle().fill(ink.seat.opacity(ink.dark ? 0.9 : 0.95)).padding(1)
            Circle().inset(by: 1.5).stroke(ink.violet, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
        }
        .frame(width: size, height: size)
    }
}

/// 만나는 곳 둘레의 자리 — 보라 원 위에 정원만큼, 들어온 사람은 얼굴 · 남은 자리는 점선 · 가운데 스댕이(안드로이드 `SeatRing`)
struct CrewSeatRing: View {
    let capacity: Int
    let taken: [String]
    var meIn = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        GeometryReader { geo in
            let side: CGFloat = min(geo.size.width, geo.size.height)
            ZStack {
                ringDisc(side: side, ink: ink)
                seats(side: side, ink: ink)
                PupFace(size: side * 0.26, ring: ink.violet, ringWidth: 4)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func ringDisc(side: CGFloat, ink: CrewV3Ink) -> some View {
        let ring: CGFloat = side * 0.86
        return Circle().fill(ink.violet.opacity(ink.dark ? 0.22 : 0.16))
            .overlay(Circle().inset(by: 0.75).stroke(ink.violet.opacity(0.55), lineWidth: 1.5))
            .frame(width: ring, height: ring)
    }

    private func seats(side: CGFloat, ink: CrewV3Ink) -> some View {
        let count: Int = min(20, max(2, capacity))
        let radius: CGFloat = side * 0.86 / 2 * 0.74
        let circumference: CGFloat = 2 * .pi * radius
        let seat: CGFloat = min(44, max(24, circumference / CGFloat(count) * 0.72))
        let people = Array(taken.prefix(count))
        return ZStack {
            ForEach(0..<count, id: \.self) { i in
                let angle: Double = -Double.pi / 2 + 2 * Double.pi * (Double(i) + 0.6) / Double(count)
                seatView(index: i, people: people, size: seat, ink: ink)
                    .offset(x: radius * CGFloat(cos(angle)), y: radius * CGFloat(sin(angle)))
            }
        }
    }

    @ViewBuilder private func seatView(index: Int, people: [String], size: CGFloat, ink: CrewV3Ink) -> some View {
        if index >= people.count {
            CrewEmptySeat(size: size, ink: ink)
        } else if meIn && index == people.count - 1 {
            PupFace(size: size, ring: ink.violet, ringWidth: 2)
        } else {
            CrewPersonDot(key: people[index], size: size)
        }
    }
}

/// 지도 위 작은 알약 — 흰 바탕(어두우면 남색)(안드로이드 `MapPill`)
struct CrewMapPill: View {
    let text: String
    var accent = false
    var pin = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        HStack(spacing: 8) {
            if pin {
                CrewPlaceIcon(color: CrewV3.violet, size: 20)
            }
            Text(text).v3Text(14, accent ? ink.violetText : ink.label, .bold).lineLimit(1)
        }
        .padding(.leading, pin ? 6 : 14)
        .padding(.trailing, 14)
        .padding(.vertical, 6)
        .background(Capsule().fill(ink.dark ? tvHex(0xEE0F1829) : Color.white))
    }
}

/// 머티리얼 Place(물방울 핀) 모양 아이콘 — 24 칸 안 7 ~ 17 폭 핀 · 가운데 구멍
struct CrewPlaceIcon: View {
    let color: Color
    var size: CGFloat = 20

    var body: some View {
        CrewPlaceShape().fill(color, style: FillStyle(eoFill: true))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Material `Icons.Rounded.Place` 윤곽(24 칸 기준) — 둥근 머리 · 아래 뾰족 · 2.5 반지름 구멍
struct CrewPlaceShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * s, y: rect.minY + y * s) }
        var path = Path()
        path.move(to: pt(12, 22))
        path.addCurve(to: pt(5, 9), control1: pt(9, 18.5), control2: pt(5, 13.5))
        path.addCurve(to: pt(12, 2), control1: pt(5, 5.134), control2: pt(8.134, 2))
        path.addCurve(to: pt(19, 9), control1: pt(15.866, 2), control2: pt(19, 5.134))
        path.addCurve(to: pt(12, 22), control1: pt(19, 13.5), control2: pt(15, 18.5))
        path.closeSubpath()
        path.addEllipse(in: CGRect(x: rect.minX + 9.5 * s, y: rect.minY + 6.5 * s, width: 5 * s, height: 5 * s))
        return path
    }
}

/// 지도 위 보라 인원 칩 "4/10" — 아래 진한 보라 두께(안드로이드 `CountChip`)
struct CrewCountChip: View {
    let text: String

    var body: some View {
        Text(text).v3Number(18, .white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 14).fill(CrewV3.violet))
            .padding(.bottom, 3)
            .background(RoundedRectangle(cornerRadius: 14).fill(CrewV3.violetDeep))
    }
}

// MARK: - 예정 러닝(안드로이드 CrewRoomListV3)

/// 큰 카드(crew-07 첫 칸) — 지도 위 자리 · 인원, 아래 시각 · 한 줄
struct CrewRoomBigCardV3: View {
    let room: CrewRoomCardV3
    let crewPoint: GeoPoint?
    let onOpen: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let mapHeight: CGFloat = min(340, max(190, UIScreen.main.bounds.height * 0.34))
        Button(action: onOpen) {
            CrewV3Card {
                mapPart.frame(maxWidth: .infinity).frame(height: mapHeight)
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(CrewRoomTime.dayTime(room.planAtMs)).v3Text(26, ink.label, .extraBold, 1.2).lineLimit(1)
                        Text(CrewRoomTime.sub(room)).v3Text(16, ink.sub, .medium).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 17, weight: .semibold)).foregroundStyle(ink.faint)
                        .frame(width: 24, height: 24)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("crew-room-\(room.id)")
    }

    private var mapPart: some View {
        let center: GeoPoint? = room.meetPoint ?? room.course?.points.first ?? crewPoint
        return CrewV3MapBox(center: center, spanMeters: 650, focus: room.remote ? crewKoreaSpan : nil, edge: room.remote ? 12 : 40) {
            ZStack(alignment: .topLeading) {
                if room.remote {
                    HStack(spacing: -10) {
                        ForEach(Array(room.memberNames.prefix(4).enumerated()), id: \.offset) { _, key in CrewPersonDot(key: key, size: 44) }
                        PupFace(size: 62)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    CrewSeatRing(capacity: room.capacity, taken: room.memberNames)
                        .padding(.vertical, 8)
                }
                CrewMapPill(text: L(room.remote ? "crew3_mode_remote_short" : "crew3_mode_meet_short"), accent: true, pin: true)
                    .padding(14)
                CrewCountChip(text: room.remote ? String(room.members) : L("crew3_count_short", room.members, room.capacity))
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
    }
}

/// 방 한 줄(crew-07 아래 목록) — 시각 · 날 · 이름 · 한 줄 · 얼굴 · 인원
struct CrewRoomLineV3: View {
    let room: CrewRoomCardV3
    let onOpen: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        Button(action: onOpen) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(CrewRoomTime.clock(room.planAtMs)).v3Number(24, ink.label)
                    Text(CrewRoomTime.day(room.planAtMs)).v3Text(14, ink.sub).lineLimit(1)
                }
                .frame(width: 78, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    titleLine(ink)
                    Text(CrewRoomTime.sub(room)).v3Text(14, ink.sub).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 8)
                let faces = Array(room.memberNames.prefix(3))
                if !faces.isEmpty { CrewFaceStack(keys: faces, size: 30, max: 3) }
                Spacer().frame(width: 8)
                Text(room.remote ? String(room.members) : L("crew3_count_short", room.members, room.capacity)).v3Number(16, ink.sub)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(minHeight: 82)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(room.name)
        .accessibilityIdentifier("crew-room-\(room.id)")
    }

    private func titleLine(_ ink: CrewV3Ink) -> some View {
        let title: String = room.remote ? L("crew3_mode_remote") : (room.name.isEmpty ? L("crew3_mode_meet") : room.name)
        return HStack(spacing: 6) {
            Text(title).v3Text(18, ink.label, .extraBold).lineLimit(1)
            if room.mine {
                Text(L("crew3_in_room")).v3Text(12, ink.violetText, .bold)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Capsule().fill(ink.violetSoft))
            }
        }
    }
}

/// 예정 러닝 — 큰 카드 하나와 나머지 줄(안드로이드 `CrewUpcomingRooms`)
struct CrewUpcomingRoomsV3: View {
    let rooms: [CrewRoomCardV3]
    let crewPoint: GeoPoint?
    let onOpen: (CrewRoomCardV3) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let list = CrewRoomCardV3.upcoming(rooms)
        if let first = list.first {
            VStack(spacing: 14) {
                CrewRoomBigCardV3(room: first, crewPoint: crewPoint) { onOpen(first) }
                let rest = Array(list.dropFirst())
                if !rest.isEmpty {
                    CrewV3Card {
                        ForEach(Array(rest.enumerated()), id: \.element.id) { i, room in
                            if i > 0 { Rectangle().fill(ink.line).frame(height: 1).padding(.horizontal, 20) }
                            CrewRoomLineV3(room: room) { onOpen(room) }
                        }
                    }
                }
            }
        }
    }
}

/// 열린 방이 없을 때 — 스댕이와 한 줄(안드로이드 `CrewNoRooms`)
struct CrewNoRoomsV3: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        CrewV3Card {
            ZStack {
                TrackScene().frame(maxWidth: .infinity).frame(height: 180).clipped()
                PupFace(size: 96, ring: .white, ringWidth: 4)
            }
            .frame(height: 180)
            Text(L("crew3_no_rooms")).v3Text(18, ink.label, .bold)
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
        }
        .accessibilityIdentifier("crew-rooms-empty")
    }
}

// MARK: - 내 크루(crew-07)

/// 내 크루 — 크루 머리 · 예정 러닝 · "크루 달리기 열기"(안드로이드 `CrewTabMine`)
struct CrewTabMineV3: View {
    let crewName: String
    let crewBg: Int
    let members: Int
    let multi: Bool
    /// nil 이면 아직 읽는 중
    let rooms: [CrewRoomCardV3]?
    let roomsFailed: Bool
    let doneToday: Bool
    let crewPoint: GeoPoint?
    let onHome: () -> Void
    let onChoose: () -> Void
    let onFind: () -> Void
    let onOpenRun: () -> Void
    let onOpenRoom: (CrewRoomCardV3) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    head(ink)
                    roomsPart(ink)
                    if doneToday {
                        Text(L("crew5_rooms_done_today")).v3Text(14, ink.sub)
                            .padding(.top, 12).padding(.leading, 4)
                    }
                    Spacer().frame(height: 12)
                }
                .padding(.horizontal, 16)
            }
            PrimaryButton(title: L("crew3_open_title"), action: onOpenRun)
                .accessibilityIdentifier("crew3-tab-open-run")
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
        .accessibilityIdentifier("crew3-tab-mine")
    }

    private func head(_ ink: CrewV3Ink) -> some View {
        HStack(spacing: 0) {
            Button(action: onHome) {
                HStack(spacing: 14) {
                    CrewEmblem(monogram: crewName, color: CrewV3.emblem(crewBg), size: 52)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(crewName).v3Text(20, ink.label, .extraBold).lineLimit(1)
                        Text(L("crew3_members_n", members)).v3Text(15, ink.sub)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("crew3-tab-home")
            if multi {
                Button(action: onChoose) {
                    Image(systemName: "chevron.down").font(.system(size: 17, weight: .semibold)).foregroundStyle(ink.sub)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("crew3_crew_pick_title"))
            }
            Button(action: onFind) {
                Text(L("crew3_find_other")).v3Text(16, ink.violetText, .extraBold)
                    .padding(.horizontal, 6).padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("crew3-tab-find")
        }
        .padding(.vertical, 14)
    }

    @ViewBuilder private func roomsPart(_ ink: CrewV3Ink) -> some View {
        if let rooms {
            if CrewRoomCardV3.upcoming(rooms).isEmpty {
                CrewNoRoomsV3()
            } else {
                CrewUpcomingRoomsV3(rooms: rooms, crewPoint: crewPoint, onOpen: onOpenRoom)
            }
        } else if roomsFailed {
            Text(L("crew5_rooms_failed")).v3Text(16, ink.sub).padding(.top, 24)
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
        }
    }
}

// MARK: - 크루 찾기(crew-01)

/// 크루 찾기 한 줄에 쓰는 값
struct CrewFindItemV3: Identifiable, Equatable {
    let id: String
    let name: String
    let bg: Int
    let area: String?
    let members: Int
    let weekKm: Double
    let recruiting: Bool
    let full: Bool
    let applied: Bool

    static func of(_ row: CrewRow) -> CrewFindItemV3 {
        CrewFindItemV3(id: row.id, name: row.name, bg: row.bg, area: row.area, members: row.members, weekKm: row.weekKm ?? 0,
                       recruiting: row.recruiting ?? false, full: row.isFull, applied: row.isRequested)
    }
}

/// 크루 찾기 — 띠 · 범위 칩 · 크루 줄 · "크루 만들기"(안드로이드 `CrewTabFind`)
struct CrewTabFindV3: View {
    let crews: [CrewFindItemV3]
    let loading: Bool
    let failed: Bool
    let area: String?
    let near: Bool
    let recruitingOnly: Bool
    let onNear: () -> Void
    let onNationwide: () -> Void
    let onRecruiting: () -> Void
    let onOpen: (String) -> Void
    let onCreate: () -> Void
    let onMine: (() -> Void)?
    let onRetry: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    top(ink)
                    CrewFindBannerV3()
                    Spacer().frame(height: 14)
                    chips(ink)
                    Spacer().frame(height: 14)
                    listPart(ink)
                    Spacer().frame(height: 12)
                }
                .padding(.horizontal, 16)
            }
            PrimaryButton(title: L("crew3_make"), action: onCreate)
                .accessibilityIdentifier("crew3-tab-create")
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
        .accessibilityIdentifier("crew3-tab-find")
    }

    @ViewBuilder private func top(_ ink: CrewV3Ink) -> some View {
        if let onMine {
            HStack {
                Spacer()
                Button(action: onMine) {
                    Text(L("crew3_my_crew")).v3Text(16, ink.violetText, .extraBold)
                        .padding(.horizontal, 6).padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 6)
        } else {
            Spacer().frame(height: 14)
        }
    }

    private func chips(_ ink: CrewV3Ink) -> some View {
        HStack(spacing: 8) {
            CrewFilterChipV3(label: L("crew3_near", area ?? L("crew3_here")), on: near, pin: true, action: onNear)
            CrewFilterChipV3(label: L("crew3_nationwide"), on: !near, action: onNationwide)
            CrewFilterChipV3(label: L("crew3_recruiting"), on: recruitingOnly, action: onRecruiting)
        }
    }

    @ViewBuilder private func listPart(_ ink: CrewV3Ink) -> some View {
        if loading {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 48)
        } else if failed {
            Button(action: onRetry) {
                CrewV3Card { Text(L("crew3_find_failed")).v3Text(17, ink.label, .bold).padding(22) }
            }
            .buttonStyle(.plain)
        } else if crews.isEmpty {
            CrewV3Card {
                Text(L(near ? "crew3_find_empty_near" : "crew3_find_empty")).v3Text(17, ink.label, .bold).padding(22)
            }
        } else {
            CrewV3Card {
                ForEach(Array(crews.enumerated()), id: \.element.id) { i, card in
                    if i > 0 { Rectangle().fill(ink.line).frame(height: 1).padding(.horizontal, 20) }
                    CrewFindRowV3(card: card) { onOpen(card.id) }
                }
            }
        }
    }
}

/// 크루 찾기 띠 — 트랙 그림 위 한 줄 · 스댕이 · 크루원 얼굴(안드로이드 `FindBanner`)
struct CrewFindBannerV3: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        ZStack(alignment: .topLeading) {
            TrackScene().frame(maxWidth: .infinity).frame(height: 176).clipped()
            Text(L("crew3_find_banner")).v3Text(23, tvHex(0xFF10192C), .extraBold, 1.35)
                .padding(.leading, 22).padding(.top, 20)
            HStack(spacing: 0) {
                CrewPersonDot(key: "a", size: 50).offset(x: 14)
                CrewPersonDot(key: "b", size: 50).offset(x: 8)
                PupFace(size: 86, ring: .white, ringWidth: 4)
                CrewPersonDot(key: "c", size: 50).offset(x: -8)
            }
            .padding(.trailing, 6).padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            if ink.dark { Color.black.opacity(0.05) }
        }
        .frame(height: 176)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }
}

/// 범위 칩 — 켜면 남색(어두우면 보라) · 흰 글(안드로이드 `FilterChip`)
struct CrewFilterChipV3: View {
    let label: String
    let on: Bool
    var pin = false
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let fill: Color = on ? (ink.dark ? ink.violet : tvHex(0xFF10192C)) : ink.card
        let text: Color = on ? .white : ink.label
        Button(action: action) {
            HStack(spacing: 6) {
                if pin { CrewPlaceIcon(color: text, size: 18) }
                Text(label).v3Text(15, text, .bold).lineLimit(1)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Capsule().fill(fill))
            .overlay(Capsule().inset(by: 0.5).stroke(on ? Color.clear : ink.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 크루 한 줄 — 크루 색 첫 글자 · 이름 · 모집 중 · 동네 · 크루원 · 이번 주 거리 · 얼굴(안드로이드 `CrewFindRow`)
struct CrewFindRowV3: View {
    let card: CrewFindItemV3
    let onClick: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        Button(action: onClick) {
            HStack(spacing: 0) {
                CrewEmblem(monogram: card.name, color: CrewV3.emblem(card.bg), size: 56)
                Spacer().frame(width: 16)
                VStack(alignment: .leading, spacing: 4) {
                    nameLine(ink)
                    Text(subLine).v3Text(14, ink.sub).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 8)
                VStack(alignment: .trailing, spacing: 6) {
                    let faces = (0..<min(3, card.members)).map { "\(card.id)-\($0)" }
                    CrewFaceStack(keys: faces, size: 28, max: 3)
                    Text(String(card.members)).v3Text(13, ink.sub, .bold)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(minHeight: 96)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("crew-card-\(card.id)")
    }

    private var subLine: String {
        var parts: [String] = []
        if let area = card.area, !area.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(area) }
        parts.append(L("crew3_members_n", card.members))
        if card.weekKm >= 0.1 { parts.append(L("crew3_week_km", crewKmText(card.weekKm))) }
        return joinShownV3(parts)
    }

    private func nameLine(_ ink: CrewV3Ink) -> some View {
        HStack(spacing: 8) {
            Text(card.name).v3Text(18, ink.label, .extraBold).lineLimit(1)
            if card.recruiting && !card.full {
                Text(L("crew3_recruiting")).v3Text(12, ink.violetText, .bold)
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(Capsule().fill(ink.violetSoft))
            }
            if card.applied {
                Text(L("crew3_applied")).v3Text(12, ink.sub, .bold)
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(Capsule().fill(ink.line))
            }
        }
    }
}

// MARK: - 크루 고르기 시트

/// 어느 크루와 달릴까요 — 크루가 여럿일 때(안드로이드 `CrewChoiceSheet`)
struct CrewChoiceSheetV3: View {
    let crews: [CrewRow]
    let selected: String
    let onPick: (String) -> Void
    @State private var chosen: String = ""
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        RunSheetPanel(onClose: nil) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("crew3_crew_pick_title")).v3Text(21, ink.label, .extraBold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(height: 14)
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(crews) { crew in choiceRow(crew, ink) }
                    }
                }
                .frame(maxHeight: 420)
                Spacer().frame(height: 16)
                PrimaryButton(title: L("crew3_crew_pick")) { onPick(chosen.isEmpty ? selected : chosen) }
            }
        }
        .onAppear { chosen = selected }
    }

    private func choiceRow(_ crew: CrewRow, _ ink: CrewV3Ink) -> some View {
        let on = crew.id == (chosen.isEmpty ? selected : chosen)
        let shape = RoundedRectangle(cornerRadius: 22)
        return Button { chosen = crew.id } label: {
            HStack(spacing: 16) {
                CrewEmblem(monogram: crew.name, color: CrewV3.emblem(crew.bg), size: 50)
                VStack(alignment: .leading, spacing: 0) {
                    Text(crew.name).v3Text(18, ink.label, .extraBold).lineLimit(1)
                    Text(L("crew3_members_n", crew.members)).v3Text(14, ink.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if on {
                    Circle().fill(ink.violet).frame(width: 30, height: 30)
                        .overlay(Circle().fill(Color.white).frame(width: 12, height: 12))
                } else {
                    Circle().stroke(ink.line, lineWidth: 2).frame(width: 30, height: 30)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(shape.fill(on ? ink.violetSoft : ink.card))
            .overlay(shape.inset(by: on ? 1 : 0.5).stroke(on ? ink.violet : ink.line, lineWidth: on ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - 서버를 붙인 크루 칸

/// 함께 뛰기 탭의 "크루" 칸 — 내 크루가 있으면 내 크루, 없거나 "다른 크루 찾기"면 크루 찾기(안드로이드 `CrewTabV3`)
struct CrewTabV3: View {
    @Environment(AppModel.self) private var model
    let feed: TogetherFeed
    /// 함께 뛰기 머리의 찾기 글
    var query: String = ""
    let onOpenCrew: (String) -> Void
    let onOpenCrewHome: (String) -> Void
    let onCreate: () -> Void
    let onOpenRun: (CrewRow) -> Void
    let onOpenRoom: (CrewRow, CrewRoomCardV3) -> Void

    @State private var picked: String?
    @State private var finding = false
    @State private var near = false
    @State private var recruitingOnly = false
    @State private var choosing = false
    @State private var rooms: PartyRoomsRow?
    @State private var roomsFailed = false
    @State private var locator = StoryLocator()
    /// 지금 자리의 동네 이름(MapTiler 역지오코딩 — "○○ 근처")
    @State private var hereName: String?

    private var mine: [CrewRow] { feed.myCrews }
    private var crew: CrewRow? { mine.first { $0.id == picked } ?? mine.first }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Group {
            if let crew, !finding, !searching {
                CrewTabMineV3(
                    crewName: crew.name, crewBg: crew.bg, members: crew.members, multi: mine.count > 1,
                    rooms: rooms.map { ($0.rooms ?? []).map(CrewRoomCardV3.of) }, roomsFailed: roomsFailed,
                    doneToday: rooms?.doneToday == true, crewPoint: crew.point,
                    onHome: { onOpenCrewHome(crew.id) }, onChoose: { choosing = true }, onFind: { finding = true },
                    onOpenRun: { onOpenRun(crew) }, onOpenRoom: { onOpenRoom(crew, $0) })
                    .task(id: crew.id) { await roomLoop(crew.id) }
            } else {
                CrewTabFindV3(
                    crews: findList, loading: feed.crews.isEmpty && (feed.crewsLoad == .loading || feed.crewsLoad == .idle),
                    failed: feed.crewsLoad == .failed && feed.crews.isEmpty, area: hereName, near: near, recruitingOnly: recruitingOnly,
                    onNear: { near = true; locator.ask(); locator.start() }, onNationwide: { near = false },
                    onRecruiting: { recruitingOnly.toggle() }, onOpen: onOpenCrew, onCreate: onCreate,
                    onMine: (crew != nil && !searching) ? { finding = false } : nil,
                    onRetry: { Task { await feed.refreshCrews() } })
            }
        }
        .onAppear { locator.start() }
        .task(id: locator.here) {
            if let here = locator.here, let name = await PlaceSearch.areaName(here), !name.isEmpty { hereName = name }
        }
        .sheet(isPresented: $choosing) {
            CrewChoiceSheetV3(crews: mine, selected: crew?.id ?? "") { id in
                picked = id
                choosing = false
            }
            .runSheetChrome()
            .presentationDetents([.medium, .large])
        }
    }

    /// 찾는 중이면 내 크루도 함께 — 아니면 가입 전 크루만. 근처면 내 자리에서 5km 안
    private var findList: [CrewFindItemV3] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let here = locator.here
        return feed.crews
            .filter { searching || !$0.isJoined }
            .filter { row in
                q.isEmpty || row.name.localizedCaseInsensitiveContains(q) || (row.area ?? "").localizedCaseInsensitiveContains(q)
                    || (row.tagline ?? "").localizedCaseInsensitiveContains(q)
            }
            .filter { row in
                guard near, let here, let point = row.point else { return true }
                return haversineMeters(here, point) <= crewNearRadiusKm * 1000
            }
            .filter { !recruitingOnly || (($0.recruiting ?? false) && !$0.isFull) }
            .map(CrewFindItemV3.of)
    }

    /// 보이는 동안 10초마다 다시 읽는다(인원이 바뀐다)
    private func roomLoop(_ id: String) async {
        rooms = nil
        roomsFailed = false
        while !Task.isCancelled {
            do {
                rooms = try await model.together.server.partyRooms(id)
                roomsFailed = false
            } catch {
                if rooms == nil { roomsFailed = true }
            }
            try? await Task.sleep(nanoseconds: 10_000_000_000)
        }
    }
}

// MARK: - 크루 화면의 얼굴(안드로이드 `walk/CrewV3Kit` 의 `PersonDot` · `FaceStack` — 크루 얼굴 색 일곱)

private let crewFaceColors: [UInt32] = [0xFFFFD6BE, 0xFFCFE0FF, 0xFFCDEFD9, 0xFFFFE3A3, 0xFFF6D0EC, 0xFFDCD3FF, 0xFFFFCFCF]

/// 크루 얼굴 색 — 열쇠(앞뒤 빈칸 뗌)의 Java hashCode 로(안드로이드 `CrewV3.face`)
func crewFaceColor(_ key: String) -> Color {
    let n = Int64(crewFaceColors.count)
    let h = Int64(javaHash(key.trimmingCharacters(in: .whitespaces)))
    return tvHex(crewFaceColors[Int(((h % n) + n) % n)])
}

/// 크루원 한 사람 — 색 동그라미에 사람 모양(안드로이드 크루 `PersonDot`)
struct CrewPersonDot: View {
    let key: String
    let size: CGFloat
    var border: Color = .white
    var borderWidth: CGFloat = 2

    var body: some View {
        Circle().fill(border).frame(width: size, height: size)
            .overlay(
                Circle().fill(crewFaceColor(key)).padding(borderWidth)
                    .overlay(alignment: .bottom) {
                        Image(systemName: "person.fill").font(.system(size: size * 0.6)).foregroundStyle(.white).offset(y: size * 0.06)
                    }
                    .clipShape(Circle().inset(by: borderWidth))
            )
            .accessibilityHidden(true)
    }
}

/// 겹친 얼굴 줄 — 앞 [max] 명(안드로이드 크루 `FaceStack` — 겹침 28%)
struct CrewFaceStack: View {
    let keys: [String]
    let size: CGFloat
    var max: Int = 4

    var body: some View {
        let shown = Array(keys.prefix(max))
        let step: CGFloat = size * 0.72
        ZStack(alignment: .leading) {
            ForEach(Array(shown.enumerated()), id: \.offset) { i, key in
                CrewPersonDot(key: key, size: size).offset(x: step * CGFloat(i))
            }
        }
        .frame(width: shown.isEmpty ? 0 : size + step * CGFloat(shown.count - 1), height: size, alignment: .leading)
        .accessibilityHidden(true)
    }
}
