import CoreLocation
import MapKit
import SwiftUI

extension GeoPoint {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lng) }
}

/// 달리는 중 지도(안드로이드 `LiveRouteMap(follow = true)`) — 지금 자리를 따라가고, 경로를 선으로, 두 손가락으로 확대 · 축소.
/// 한 손가락 끌기는 지도가 받지 않는다(지금 자리 따라가기가 그대로 — 안드로이드 `pinchZoom`). 기본 거리는 가까이(안드로이드 30% 확대).
struct RunLiveMap: View {
    let track: [TrackPoint]
    let here: GeoPoint?

    /// 카메라 거리(m) — 두 손가락으로 바꾼 값을 러닝 동안 지킨다
    @State private var distance: CLLocationDistance = RunLiveMap.defaultDistance
    @State private var position: MapCameraPosition = .automatic

    static let defaultDistance: CLLocationDistance = 650
    static let minDistance: CLLocationDistance = 200
    static let maxDistance: CLLocationDistance = 8_000

    var body: some View {
        Map(position: $position, interactionModes: [.zoom]) {
            if track.count >= 2 {
                MapPolyline(coordinates: track.map(\.geo.coordinate))
                    .stroke(StepUpColors.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if let here {
                Annotation("", coordinate: here.coordinate) {
                    Circle()
                        .fill(StepUpColors.primary)
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(Color.white, lineWidth: 3))
                        .shadow(radius: 3)
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .onMapCameraChange(frequency: .onEnd) { context in
            distance = min(Self.maxDistance, max(Self.minDistance, context.camera.distance))
        }
        .onAppear { follow() }
        .onChange(of: here) { _, _ in follow() }
        .accessibilityHidden(true)
    }

    private func follow() {
        guard let center = here ?? track.last?.geo else { return }
        position = .camera(MapCamera(centerCoordinate: center.coordinate, distance: distance))
    }
}

/// 지난 러닝의 경로 — 경로 전체가 보이게
struct RunRouteMap: View {
    let track: [TrackPoint]

    var body: some View {
        Map(initialPosition: .automatic, interactionModes: [.zoom, .pan]) {
            if track.count >= 2 {
                MapPolyline(coordinates: track.map(\.geo.coordinate))
                    .stroke(StepUpColors.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if let first = track.first {
                Annotation("", coordinate: first.geo.coordinate) {
                    Circle().fill(StepUpColors.success).frame(width: 12, height: 12).overlay(Circle().stroke(Color.white, lineWidth: 2))
                }
            }
            if let last = track.last, track.count >= 2 {
                Annotation("", coordinate: last.geo.coordinate) {
                    Circle().fill(StepUpColors.live).frame(width: 12, height: 12).overlay(Circle().stroke(Color.white, lineWidth: 2))
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
    }
}
