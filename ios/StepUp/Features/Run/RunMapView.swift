import CoreLocation
import MapKit
import SwiftUI

extension GeoPoint {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lng) }
}

/// 러닝 지도 한 장(안드로이드 `LiveRouteMap`) — MapTiler 타일(`StepUpTileOverlay` — 안드로이드와 같은 타일 · 밝은 색) 위에 경로 선(흰 테두리 + 색),
/// 출발 점 · 끝 화살표(Pin) 또는 지금 자리(Live). [follow] 면 지금 자리를 따라가고 두 손가락 확대만, 아니면 경로 전체가 보이게.
struct RunTileMap: UIViewRepresentable {
    enum Markers: Equatable { case live, pin, head }

    var track: [GeoPoint]
    var here: GeoPoint?
    var follow: Bool
    var markers: Markers
    var routeColor: UIColor = UIColor(Color(argb: 0xFF2F6BFF))
    var outline: UIColor = UIColor(white: 1, alpha: 0.6)
    var interactive = false
    /// 고른 코스(안드로이드 `LiveRouteMap(course =)` — 옅은 점선 안내 선, 경로 아래)
    var course: [GeoPoint] = []
    /// 같이 달리는 사람(안드로이드 `others` · `crewPins` — 남색 동그라미 + 이름 첫 글자)
    var others: [RunMapPeer] = []

    /// 따라갈 때 화면 폭으로 보일 거리(m) — 안드로이드 기본 줌 + 30%
    static let followSpan: CLLocationDistance = 650

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.addOverlay(StepUpTileOverlay(), level: .aboveLabels)
        map.delegate = context.coordinator
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        // 따라가는 지도는 두 손가락 확대만(한 손가락 끌기는 지도가 받지 않는다 — 안드로이드 pinchZoom)
        map.isScrollEnabled = interactive
        map.isZoomEnabled = follow || interactive
        context.coordinator.span = Self.followSpan
        update(map, context.coordinator, first: true)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        update(map, context.coordinator, first: false)
    }

    private func update(_ map: MKMapView, _ c: Coordinator, first: Bool) {
        c.routeColor = routeColor
        c.outline = outline
        if c.lastTrack != track || c.lastHere != here || c.lastMarkers != markers || c.lastCourse != course || c.lastOthers != others {
            c.lastTrack = track
            c.lastHere = here
            c.lastMarkers = markers
            c.lastCourse = course
            c.lastOthers = others
            map.removeOverlays(map.overlays.filter { $0 is MKPolyline })
            map.removeAnnotations(map.annotations)
            if course.count >= 2 {
                let coords = course.map(\.coordinate)
                map.addOverlay(CourseGuide(coordinates: coords, count: coords.count), level: .aboveLabels)
            }
            if track.count >= 2 {
                let coords = track.map(\.coordinate)
                let back = RouteLine(coordinates: coords, count: coords.count)
                back.outline = true
                map.addOverlay(back, level: .aboveLabels)
                map.addOverlay(RouteLine(coordinates: coords, count: coords.count), level: .aboveLabels)
            }
            switch markers {
            case .pin:
                if let start = track.first { map.addAnnotation(RunMark(kind: .start, coordinate: start.coordinate)) }
                if let end = track.last, track.count >= 2 { map.addAnnotation(RunMark(kind: .end, coordinate: end.coordinate)) }
            case .live:
                if let point = here ?? track.last { map.addAnnotation(RunMark(kind: .here, coordinate: point.coordinate)) }
            case .head:
                if let point = here ?? track.last { map.addAnnotation(RunMark(kind: .end, coordinate: point.coordinate)) }
            }
            for peer in others {
                map.addAnnotation(RunMark(kind: .peer(RunMapPeer.initial(peer.name)), coordinate: peer.point.coordinate))
            }
        }
        if follow {
            guard let center = here ?? track.last else { return }
            if first { c.span = Self.followSpan }
            // 같이 달리는 사람도 함께 들어오게(안드로이드 `followFrame` — 지금 자리는 가운데, 곁의 점이 들어오는 만큼 넓힌다)
            let here = CLLocation(latitude: center.lat, longitude: center.lng)
            let far = others.map { here.distance(from: CLLocation(latitude: $0.point.lat, longitude: $0.point.lng)) }.max() ?? 0
            let span = max(c.span, far > 0 ? far * 2.4 + 80 : 0)
            map.setRegion(MKCoordinateRegion(center: center.coordinate, latitudinalMeters: span, longitudinalMeters: span), animated: !first)
        } else if first || c.fitted != track.count + course.count {
            c.fitted = track.count + course.count
            var rect = MKMapRect.null
            for point in track + course {
                let p = MKMapPoint(point.coordinate)
                rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 1, height: 1))
            }
            if !rect.isNull {
                map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 36, left: 36, bottom: 36, right: 36), animated: false)
            }
        }
    }

    final class RouteLine: MKPolyline { var outline = false }
    final class CourseGuide: MKPolyline {}

    final class RunMark: NSObject, MKAnnotation {
        enum Kind { case start, end, here, peer(String) }
        let kind: Kind
        let coordinate: CLLocationCoordinate2D
        init(kind: Kind, coordinate: CLLocationCoordinate2D) {
            self.kind = kind
            self.coordinate = coordinate
        }
    }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate {
        var lastTrack: [GeoPoint] = []
        var lastHere: GeoPoint?
        var lastMarkers: Markers?
        var lastCourse: [GeoPoint] = []
        var lastOthers: [RunMapPeer] = []
        var fitted = -1
        var span: CLLocationDistance = RunTileMap.followSpan
        var routeColor = UIColor.systemBlue
        var outline = UIColor.white

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            // 두 손가락으로 바꾼 배율을 러닝 동안 지킨다(기본의 0.25 ~ 3배)
            let meters = mapView.region.span.latitudeDelta * 111_000
            span = min(RunTileMap.followSpan * 3, max(RunTileMap.followSpan / 4, meters))
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tiles = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: tiles) }
            if let guide = overlay as? CourseGuide {
                let r = MKPolylineRenderer(polyline: guide)
                r.strokeColor = UIColor(red: 0xB9 / 255, green: 0xCC / 255, blue: 0xEB / 255, alpha: 0.55)
                r.lineWidth = 4
                r.lineDashPattern = [10, 8]
                r.lineCap = .round
                r.lineJoin = .round
                return r
            }
            if let line = overlay as? RouteLine {
                let r = MKPolylineRenderer(polyline: line)
                r.strokeColor = line.outline ? outline : routeColor
                r.lineWidth = line.outline ? 9 : 5.5
                r.lineCap = .round
                r.lineJoin = .round
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let mark = annotation as? RunMark else { return nil }
            let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
            let host: UIView
            switch mark.kind {
            case .start:
                host = UIHostingController(rootView: Circle().fill(Color(argb: 0xFF1B2440)).frame(width: 20, height: 20)
                    .overlay(Circle().stroke(Color(uiColor: routeColor), lineWidth: 4)).frame(width: 28, height: 28)).view
            case .end:
                host = UIHostingController(rootView: ZStack {
                    Circle().fill(Color(uiColor: routeColor)).overlay(Circle().stroke(Color.white, lineWidth: 2.5))
                    Image(systemName: "location.north.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.white).rotationEffect(.degrees(-45))
                }.frame(width: 30, height: 30)).view
            case .here:
                host = UIHostingController(rootView: Circle().fill(Color(uiColor: routeColor)).frame(width: 16, height: 16)
                    .overlay(Circle().stroke(Color.white, lineWidth: 3)).shadow(radius: 3).frame(width: 28, height: 28)).view
            case .peer(let initial):
                host = UIHostingController(rootView: RunMapPeerDot(initial: initial)).view
            }
            host.backgroundColor = .clear
            host.frame = CGRect(x: 0, y: 0, width: 30, height: 30)
            view.frame = host.frame
            view.addSubview(host)
            return view
        }
    }
}

/// 지도 출처(안드로이드 `RouteMapLive` — 왼쪽 아래 8 · Silver 75%). 타일 서비스가 요구한다
struct MapAttribution: View {
    var body: some View {
        Text(MapTiles.attribution).font(.system(size: 8)).foregroundStyle(StepUpColors.pair(light: 0xFF68686D, dark: 0xFFA7AFBC).opacity(0.75))
            .lineLimit(1)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 달리는 중 지도(안드로이드 `LiveRouteMap(follow = true)`) — 지금 자리를 따라가고, 두 손가락으로 확대 · 축소
struct RunLiveMap: View {
    let track: [TrackPoint]
    let here: GeoPoint?
    var course: [GeoPoint] = []
    /// 모임 러닝 — 같이 달리는 사람 · 끝 화살표(안드로이드 `crewLiveMap` — RouteMarkers.Pin · crewPins)
    var others: [RunMapPeer] = []
    var group = false

    var body: some View {
        RunTileMap(track: track.map(\.geo), here: here, follow: true, markers: group ? .head : .live, course: course, others: others)
            .overlay { MapAttribution() }
            .accessibilityHidden(true)
    }
}

/// 지난 러닝의 경로 — 경로 전체가 보이게
struct RunRouteMap: View {
    let track: [TrackPoint]

    var body: some View {
        RunTileMap(track: track.map(\.geo), here: nil, follow: false, markers: .pin, interactive: true)
            .overlay { MapAttribution() }
    }
}

/// 지도 위 같이 달리는 사람 한 명
struct RunMapPeer: Equatable {
    var point: GeoPoint
    var name: String

    /// 이름 첫 글자(이모지처럼 두 단위 글자도 반으로 자르지 않는다)
    static func initial(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces).first.map(String.init) ?? "?"
    }
}

/// 크루원 표시(안드로이드 `crewPins` — 흰 테두리 15 · 남색 13 · 흰 굵은 첫 글자 11)
struct RunMapPeerDot: View {
    let initial: String

    var body: some View {
        Circle().fill(Color(argb: 0xFF203E60)).frame(width: 26, height: 26)
            .overlay(Text(initial).font(.system(size: 11, weight: .bold)).foregroundStyle(.white))
            .padding(2).background(Circle().fill(Color(argb: 0xFFF5F8FF)))
            .frame(width: 30, height: 30)
    }
}
