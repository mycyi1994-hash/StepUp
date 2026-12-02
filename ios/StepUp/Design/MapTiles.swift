import CoreImage
import MapKit
import SwiftUI
import UIKit

/// 지도 타일 — 안드로이드 `ui/components/MapTiles.kt` 와 같은 출처(MapTiler streets-v2 256 래스터, 키가 없으면 OSM 공용 타일)와
/// 같은 밝은 색 처리(`BrightMapFilter` — 땅의 누런 기만 덜어 흰 바탕 · 초록 공원 · 파란 물). 모든 지도가 이것을 깐다.
///
/// 쓰는 법: SwiftUI `Map` 에는 깔 수 없어 `StepUpTileMap`(MKMapView 를 감싼 것)을 쓴다. 출처 글은 `MapTiles.attribution`.
enum MapTiles {
    static let tileSize = 256
    static let minZoom = 3
    static let maxZoom = 18

    /// MapTiler 공개 키(Info.plist `StepUpMapTilerKey` ← xcconfig `STEPUP_MAPTILER_KEY`)
    static let key: String = ((Bundle.main.object(forInfoDictionaryKey: "StepUpMapTilerKey") as? String) ?? "")
        .trimmingCharacters(in: .whitespaces)

    static var configured: Bool { !key.isEmpty && !key.hasPrefix("$(") }

    /// 타일 주소 — 안드로이드 `MAPTILER_URL` · `OSM_URL` 과 같다
    static func url(z: Int, x: Int, y: Int) -> URL? {
        if configured {
            return URL(string: "https://api.maptiler.com/maps/streets-v2/256/\(z)/\(x)/\(y).png?key=\(key)")
        }
        return URL(string: "https://tile.openstreetmap.org/\(z)/\(x)/\(y).png")
    }

    /// 지도 위에 적을 출처(두 서비스 모두 요구한다)
    static var attribution: String {
        configured ? "© MapTiler © OpenStreetMap contributors" : "© OpenStreetMap contributors"
    }

    /// 앱을 알아볼 수 있는 User-Agent(안드로이드 `StepUp/<판> (Android; +https://stepupcrew.com)`)
    static let userAgent: String = {
        let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0"
        return "StepUp/\(version) (iOS; +https://stepupcrew.com)"
    }()

    /// 안드로이드 `BrightMapFilter` 의 색 행렬(행 R · G · B, 열 R G B A 더함 — 더함은 0..255 단위)
    static let bright: [[CGFloat]] = [
        [1.0311, -0.0567, -0.0060, 0, 7.65],
        [-0.0165, 1.0128, -0.0060, 0, 7.65],
        [-0.0165, -0.0567, 1.1197, 0, 7.65],
    ]

    private static let context = CIContext(options: [.useSoftwareRenderer: false])

    /// 받은 PNG 에 밝은 색 처리를 입힌다 — 실패하면 원본 그대로
    static func brighten(_ data: Data) -> Data {
        guard let input = CIImage(data: data) else { return data }
        let filter = CIFilter(name: "CIColorMatrix")!
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(CIVector(x: bright[0][0], y: bright[0][1], z: bright[0][2], w: 0), forKey: "inputRVector")
        filter.setValue(CIVector(x: bright[1][0], y: bright[1][1], z: bright[1][2], w: 0), forKey: "inputGVector")
        filter.setValue(CIVector(x: bright[2][0], y: bright[2][1], z: bright[2][2], w: 0), forKey: "inputBVector")
        filter.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        filter.setValue(CIVector(x: bright[0][4] / 255, y: bright[1][4] / 255, z: bright[2][4] / 255, w: 0), forKey: "inputBiasVector")
        guard let output = filter.outputImage,
              let cg = context.createCGImage(output, from: input.extent),
              let png = UIImage(cgImage: cg).pngData() else { return data }
        return png
    }
}

/// MapTiler 타일 겹 — 받아서 밝게 하고 메모리에 둔다(같은 타일을 다시 받지 않는다)
final class StepUpTileOverlay: MKTileOverlay {
    private let cache = NSCache<NSString, NSData>()
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = ["User-Agent": MapTiles.userAgent]
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.urlCache = URLCache(memoryCapacity: 8 * 1024 * 1024, diskCapacity: 64 * 1024 * 1024)
        return URLSession(configuration: config)
    }()

    init() {
        super.init(urlTemplate: nil)
        canReplaceMapContent = true
        minimumZ = MapTiles.minZoom
        maximumZ = MapTiles.maxZoom
        tileSize = CGSize(width: MapTiles.tileSize, height: MapTiles.tileSize)
        cache.totalCostLimit = 24 * 1024 * 1024
    }

    override func url(forTilePath path: MKTileOverlayPath) -> URL {
        MapTiles.url(z: path.z, x: path.x, y: path.y) ?? URL(string: "about:blank")!
    }

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        let key = "\(path.z)/\(path.x)/\(path.y)" as NSString
        if let hit = cache.object(forKey: key) {
            result(hit as Data, nil)
            return
        }
        let task = session.dataTask(with: url(forTilePath: path)) { [weak self] data, response, error in
            guard let data, (response as? HTTPURLResponse)?.statusCode == 200 else {
                result(nil, error ?? URLError(.badServerResponse))
                return
            }
            let bright = MapTiles.brighten(data)
            self?.cache.setObject(bright as NSData, forKey: key, cost: bright.count)
            result(bright, nil)
        }
        task.resume()
    }
}

/// 지도에 그릴 것 — 선 · 핀
struct TileMapContent: Equatable {
    var route: [GeoPoint] = []
    var pins: [GeoPoint] = []
    var routeColor: UIColor = UIColor(StepUpColors.primary)
}

/// MapTiler 타일을 깐 지도(SwiftUI). [focus] 가 화면에 다 들어오게 맞춘다. [interactive] 면 끌고 확대한다
struct StepUpTileMap: UIViewRepresentable {
    var focus: [GeoPoint]
    var content = TileMapContent()
    var interactive = false
    /// 점이 하나뿐일 때 화면 폭으로 보일 거리(m)
    var singleSpan: CLLocationDistance = 800
    var onTap: ((GeoPoint) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.addOverlay(StepUpTileOverlay(), level: .aboveLabels)
        map.delegate = context.coordinator
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = false
        map.isScrollEnabled = interactive
        map.isZoomEnabled = interactive
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        map.addGestureRecognizer(tap)
        context.coordinator.fit(map, focus: focus)
        context.coordinator.draw(map, content)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        if coordinator.lastFocus != focus { coordinator.fit(map, focus: focus) }
        if coordinator.lastContent != content { coordinator.draw(map, content) }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: StepUpTileMap
        var lastFocus: [GeoPoint] = []
        var lastContent = TileMapContent()

        init(_ parent: StepUpTileMap) { self.parent = parent }

        func fit(_ map: MKMapView, focus: [GeoPoint]) {
            lastFocus = focus
            guard let first = focus.first else { return }
            if focus.count == 1 {
                map.setRegion(MKCoordinateRegion(center: first.coordinate, latitudinalMeters: parent.singleSpan,
                                                 longitudinalMeters: parent.singleSpan), animated: false)
                return
            }
            var rect = MKMapRect.null
            for point in focus {
                let p = MKMapPoint(point.coordinate)
                rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 1, height: 1))
            }
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 40, left: 40, bottom: 40, right: 40), animated: false)
        }

        func draw(_ map: MKMapView, _ content: TileMapContent) {
            lastContent = content
            map.removeOverlays(map.overlays.filter { $0 is MKPolyline })
            map.removeAnnotations(map.annotations)
            if content.route.count >= 2 {
                let line = MKPolyline(coordinates: content.route.map(\.coordinate), count: content.route.count)
                map.addOverlay(line, level: .aboveLabels)
            }
            for pin in content.pins {
                let annotation = MKPointAnnotation()
                annotation.coordinate = pin.coordinate
                map.addAnnotation(annotation)
            }
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let map = gesture.view as? MKMapView, let onTap = parent.onTap else { return }
            let coordinate = map.convert(gesture.location(in: map), toCoordinateFrom: map)
            onTap(GeoPoint(lat: coordinate.latitude, lng: coordinate.longitude))
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tiles = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: tiles) }
            if let line = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: line)
                renderer.strokeColor = lastContent.routeColor
                renderer.lineWidth = 5
                renderer.lineCap = .round
                renderer.lineJoin = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            // 안드로이드 Icons.Filled.LocationOn(40, primary)
            let view = MKAnnotationView(annotation: annotation, reuseIdentifier: "pin")
            let config = UIImage.SymbolConfiguration(pointSize: 34, weight: .regular)
            view.image = UIImage(systemName: "mappin.circle.fill", withConfiguration: config)?
                .withTintColor(UIColor(StepUpColors.primary), renderingMode: .alwaysOriginal)
            view.centerOffset = CGPoint(x: 0, y: -11)
            return view
        }
    }
}
