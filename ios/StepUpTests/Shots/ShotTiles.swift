import SwiftUI
import UIKit
@testable import StepUp

/// 캡처용 지도 — 앱과 같은 MapTiler 타일(`MapTiles.url` · `MapTiles.brighten`)을 그 자리에서 받아 한 장으로 붙이고 경로를 그린다.
/// MKMapView 의 타일 겹은 캡처(drawHierarchy) 전에 다 오지 않고, MKMapSnapshotter 는 타일 겹을 그리지 않아서다.
/// 타일을 못 받으면(오프라인 · 키 없음) 옅은 바탕만.
enum ShotTiles {
    private static var cache: [String: UIImage] = [:]

    /// [size](pt) 칸에 [track] 이 다 들어오는(또는 [center] 를 가운데로 [zoom] 의) 지도 그림
    static func image(track: [GeoPoint], center: GeoPoint? = nil, zoom fixedZoom: Int? = nil, size: CGSize,
                      route: UIColor = UIColor(red: 0x2F / 255, green: 0x6B / 255, blue: 1, alpha: 1),
                      pins: Bool = true, here: GeoPoint? = nil, fit: [GeoPoint]? = nil, peers: [RunMapPeer] = [],
                      arrow: Bool = false) -> UIImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let baseScale: CGFloat = 2
        let pxW = size.width * baseScale, pxH = size.height * baseScale
        // [fit] — 이 점들이 다 들어오게(안드로이드 `followFrame` — 지금 자리 + 같이 달리는 사람 + 그 거울 점)
        let pts = fit ?? (track.isEmpty ? (center.map { [$0] } ?? []) : track)
        guard !pts.isEmpty else { return nil }
        // 경로가 다 들어오는 가장 큰 줌(가장자리 7% — 안드로이드 결과 지도처럼 길이 칸의 8할 남짓)
        func world(_ p: GeoPoint, _ z: Int) -> CGPoint {
            let n = pow(2.0, Double(z)) * 256
            let x = (p.lng + 180) / 360 * n
            let s = sin(p.lat * .pi / 180)
            let y = (0.5 - log((1 + s) / (1 - s)) / (4 * .pi)) * n
            return CGPoint(x: x, y: y)
        }
        var zoom = fixedZoom ?? 17
        if fixedZoom == nil {
            while zoom > 3 {
                let ws = pts.map { world($0, zoom) }
                let w = (ws.map(\.x).max()! - ws.map(\.x).min()!) * baseScale / 2
                let h = (ws.map(\.y).max()! - ws.map(\.y).min()!) * baseScale / 2
                if w * 2 <= pxW * 0.86 && h * 2 <= pxH * 0.86 { break }
                zoom -= 1
            }
        }
        let ws = pts.map { world($0, zoom) }
        // 정수 줌 사이는 타일을 크게 그려 맞춘다(안드로이드 `TilePlan.of(magnify =)`) — 길이 칸의 86% 까지
        var mag: CGFloat = 1
        if fixedZoom == nil, pts.count >= 2 {
            let w = max(1, ws.map(\.x).max()! - ws.map(\.x).min()!)
            let h = max(1, ws.map(\.y).max()! - ws.map(\.y).min()!)
            mag = min(1.99, max(1, min(pxW * 0.86 / (w * baseScale), pxH * 0.86 / (h * baseScale))))
        }
        let scale = baseScale * mag
        let mid: CGPoint = center.map { world($0, zoom) }
            ?? CGPoint(x: (ws.map(\.x).max()! + ws.map(\.x).min()!) / 2, y: (ws.map(\.y).max()! + ws.map(\.y).min()!) / 2)
        // 타일 한 칸 256 을 화면 2배로 — 1 world px = scale 화면 px
        let originX = mid.x - pxW / scale / 2, originY = mid.y - pxH / scale / 2
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: pxW, height: pxH), format: format)
        return renderer.image { ctx in
            UIColor(red: 0.925, green: 0.933, blue: 0.945, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))
            let firstX = Int(floor(originX / 256)), lastX = Int(floor((originX + pxW / scale) / 256))
            let firstY = Int(floor(originY / 256)), lastY = Int(floor((originY + pxH / scale) / 256))
            for tx in firstX...lastX {
                for ty in firstY...lastY {
                    guard let tile = tile(z: zoom, x: tx, y: ty) else { continue }
                    let rect = CGRect(x: (CGFloat(tx) * 256 - originX) * scale, y: (CGFloat(ty) * 256 - originY) * scale,
                                      width: 256 * scale, height: 256 * scale)
                    tile.draw(in: rect)
                }
            }
            let screen = { (p: GeoPoint) -> CGPoint in
                let w = world(p, zoom)
                return CGPoint(x: (w.x - originX) * scale, y: (w.y - originY) * scale)
            }
            if track.count >= 2 {
                let path = UIBezierPath()
                for (i, p) in track.enumerated() { i == 0 ? path.move(to: screen(p)) : path.addLine(to: screen(p)) }
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                UIColor(white: 1, alpha: 0.6).setStroke()
                path.lineWidth = 9 * baseScale
                path.stroke()
                route.setStroke()
                path.lineWidth = 5.5 * baseScale
                path.stroke()
            }
            if pins, track.count >= 2, let first = track.first, let last = track.last {
                // 끝 — 파란 원 · 흰 테두리 · 흰 화살표(안드로이드 RouteMarkers.Pin)
                let e = screen(last)
                let endRect = CGRect(x: e.x - 14 * baseScale, y: e.y - 14 * baseScale, width: 28 * baseScale, height: 28 * baseScale)
                UIColor.white.setFill()
                UIBezierPath(ovalIn: endRect.insetBy(dx: -2.5 * baseScale, dy: -2.5 * baseScale)).fill()
                route.setFill()
                UIBezierPath(ovalIn: endRect).fill()
                let arrow = UIBezierPath()
                arrow.move(to: CGPoint(x: e.x + 6 * baseScale, y: e.y - 6 * baseScale))
                arrow.addLine(to: CGPoint(x: e.x - 7 * baseScale, y: e.y - 1 * baseScale))
                arrow.addLine(to: CGPoint(x: e.x - 1 * baseScale, y: e.y + 1 * baseScale))
                arrow.addLine(to: CGPoint(x: e.x + 1 * baseScale, y: e.y + 7 * baseScale))
                arrow.close()
                UIColor.white.setFill()
                arrow.fill()
                // 출발 — 남색 점 · 파란 테두리, 끝 위에
                let s = screen(first)
                let dot = UIBezierPath(ovalIn: CGRect(x: s.x - 10 * baseScale, y: s.y - 10 * baseScale, width: 20 * baseScale, height: 20 * baseScale))
                UIColor(red: 0x1B / 255, green: 0x24 / 255, blue: 0x40 / 255, alpha: 1).setFill()
                dot.fill()
                route.setStroke()
                dot.lineWidth = 4 * baseScale
                dot.stroke()
            }
            for peer in peers {
                // 크루원 — 흰 테두리 15 · 남색 13 · 흰 첫 글자(안드로이드 `crewPins`)
                let p = screen(peer.point)
                UIColor(red: 0xF5 / 255, green: 0xF8 / 255, blue: 1, alpha: 1).setFill()
                UIBezierPath(ovalIn: CGRect(x: p.x - 15 * baseScale, y: p.y - 15 * baseScale, width: 30 * baseScale, height: 30 * baseScale)).fill()
                UIColor(red: 0x20 / 255, green: 0x3E / 255, blue: 0x60 / 255, alpha: 1).setFill()
                UIBezierPath(ovalIn: CGRect(x: p.x - 13 * baseScale, y: p.y - 13 * baseScale, width: 26 * baseScale, height: 26 * baseScale)).fill()
                let text = RunMapPeer.initial(peer.name) as NSString
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11 * baseScale, weight: .bold), .foregroundColor: UIColor.white]
                let ts = text.size(withAttributes: attrs)
                text.draw(at: CGPoint(x: p.x - ts.width / 2, y: p.y - ts.height / 2), withAttributes: attrs)
            }
            if arrow, let here {
                // 모임 러닝 — 지금 자리에 파란 원 · 흰 화살표(안드로이드 RouteMarkers.Pin 의 끝)
                let e = screen(here)
                let endRect = CGRect(x: e.x - 14 * baseScale, y: e.y - 14 * baseScale, width: 28 * baseScale, height: 28 * baseScale)
                UIColor.white.setFill()
                UIBezierPath(ovalIn: endRect.insetBy(dx: -2.5 * baseScale, dy: -2.5 * baseScale)).fill()
                route.setFill()
                UIBezierPath(ovalIn: endRect).fill()
                let head = UIBezierPath()
                head.move(to: CGPoint(x: e.x + 6 * baseScale, y: e.y - 6 * baseScale))
                head.addLine(to: CGPoint(x: e.x - 7 * baseScale, y: e.y - 1 * baseScale))
                head.addLine(to: CGPoint(x: e.x - 1 * baseScale, y: e.y + 1 * baseScale))
                head.addLine(to: CGPoint(x: e.x + 1 * baseScale, y: e.y + 7 * baseScale))
                head.close()
                UIColor.white.setFill()
                head.fill()
            } else if let here {
                let h = screen(here)
                UIColor.white.setFill()
                UIBezierPath(ovalIn: CGRect(x: h.x - 11 * baseScale, y: h.y - 11 * baseScale, width: 22 * baseScale, height: 22 * baseScale)).fill()
                route.setFill()
                UIBezierPath(ovalIn: CGRect(x: h.x - 8 * baseScale, y: h.y - 8 * baseScale, width: 16 * baseScale, height: 16 * baseScale)).fill()
            }
        }
    }

    /// 타일 한 장 — 앱과 같은 주소 · 같은 밝은 색. 못 받으면 nil
    private static func tile(z: Int, x: Int, y: Int) -> UIImage? {
        let key = "\(z)/\(x)/\(y)"
        if let hit = cache[key] { return hit }
        guard let url = MapTiles.url(z: z, x: x, y: y) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue(MapTiles.userAgent, forHTTPHeaderField: "User-Agent")
        let done = DispatchSemaphore(value: 0)
        var result: Data?
        URLSession.shared.dataTask(with: request) { data, response, _ in
            if (response as? HTTPURLResponse)?.statusCode == 200 { result = data }
            done.signal()
        }.resume()
        _ = done.wait(timeout: .now() + 12)
        guard let data = result, let image = UIImage(data: MapTiles.brighten(data)) else { return nil }
        cache[key] = image
        return image
    }
}

/// 캡처용 지도 칸 — 칸 크기를 읽어 그 크기의 지도 그림을 깐다
struct ShotTileMapView: View {
    let track: [GeoPoint]
    var center: GeoPoint? = nil
    var zoom: Int? = nil
    var pins = true
    var here: GeoPoint? = nil
    var fit: [GeoPoint]? = nil
    var peers: [RunMapPeer] = []
    var arrow = false

    var body: some View {
        GeometryReader { proxy in
            if let image = ShotTiles.image(track: track, center: center, zoom: zoom, size: proxy.size, pins: pins, here: here,
                                           fit: fit, peers: peers, arrow: arrow) {
                Image(uiImage: image).resizable().frame(width: proxy.size.width, height: proxy.size.height)
                    .overlay { MapAttribution() }
            } else {
                Color(white: 0.92)
            }
        }
    }
}
