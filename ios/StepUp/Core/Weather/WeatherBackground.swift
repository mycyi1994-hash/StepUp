import CoreLocation
import Foundation
import Observation
import SwiftUI

// 날씨 풍경(안드로이드 `data/weather/WeatherBackground.kt` · `WeatherClient.kt` · `ui/background/WeatherEffect.kt`).
// 설정 › 소리, 진동, 동작의 "날씨에 맞춰 홈 풍경 바꾸기"(`AccountPrefs.Key.weatherBackground`, 기본 끔)를 켠 사람만 지금 날씨를 묻는다.
// 안드로이드 스토어 판에서 이 효과가 보이는 곳은 번개러닝 상세의 사진 포스터(`FlashPoster` — 사진 위 비 · 눈)뿐이다.
// 그 화면은 [CurrentWeatherLayer] 를 사진 위에 얹는다.

/// 사진 위 날씨 효과
enum Weather: Equatable, Sendable { case clear, rain, snow, dust }

enum WeatherSource {
    /// WMO 날씨 코드(Open-Meteo weather_code) → 효과. 이슬비 · 비 · 소나기 · 뇌우 = 비, 눈 · 눈 소나기 = 눈
    static func fromWmo(_ code: Int?) -> Weather {
        guard let code else { return .clear }
        switch code {
        case 51...67, 80...82, 95...99: return .rain
        case 71...77, 85, 86: return .snow
        default: return .clear
        }
    }

    /// 보내는 좌표는 소수 한 자리(약 10km)로 줄인다(안드로이드 `WeatherScenes.coarse` — kotlin round 는 반올림 짝수)
    static func coarse(_ value: Double) -> Double { (value * 10).rounded(.toNearestOrEven) / 10 }

    /// Open-Meteo 요청 주소(안드로이드 `WeatherClient.report` 와 같은 질의)
    static func url(lat: Double, lng: Double) -> URL? {
        URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(coarse(lat))&longitude=\(coarse(lng))"
            + "&current=weather_code,is_day&daily=sunset&timezone=auto&forecast_days=1&timeformat=unixtime")
    }

    /// 응답의 WMO 코드만 — 모르면 nil
    static func parseCode(_ data: Data) -> Int? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = object["current"] as? [String: Any] else { return nil }
        return (current["weather_code"] as? NSNumber)?.intValue
    }
}

/// 지금 날씨 — 위치 권한이 있을 때 기기에 남은 마지막 위치만 읽고(새로 GPS 를 켜지 않는다) 30분에 한 번까지 묻는다. 실패하면 이전 값
@MainActor
@Observable
final class WeatherBackground {
    static let shared = WeatherBackground()
    static let refreshSeconds: TimeInterval = 30 * 60

    private(set) var weatherCode: Int?
    @ObservationIgnored private var fetchedAt: Date?
    @ObservationIgnored private var running = false

    var weather: Weather { WeatherSource.fromWmo(weatherCode) }

    var enabled: Bool { AccountPrefs.bool(AccountPrefs.Key.weatherBackground, default: false) }

    func refresh(now: Date = Date()) async {
        guard enabled, !running else { return }
        if weatherCode != nil, let fetchedAt, now.timeIntervalSince(fetchedAt) < Self.refreshSeconds { return }
        let manager = CLLocationManager()
        let status = manager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways, let location = manager.location,
              let url = WeatherSource.url(lat: location.coordinate.latitude, lng: location.coordinate.longitude) else { return }
        running = true
        defer { running = false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        guard let answer = try? await URLSession.shared.data(for: request),
              let http = answer.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              enabled else { return }
        fetchedAt = now
        weatherCode = WeatherSource.parseCode(answer.0)
    }

    /// 설정을 끄면 받아 둔 날씨를 버린다
    func clear() {
        weatherCode = nil
        fetchedAt = nil
    }
}

/// 사진 위에 얹는 지금 날씨 효과 — 설정을 켠 사람만, 처음 보일 때 날씨를 묻는다(안드로이드는 러닝 탭에 올 때 묻는다 — 보일 곳이 없으면 묻지 않게)
struct CurrentWeatherLayer: View {
    @State private var store = WeatherBackground.shared

    var body: some View {
        WeatherLayer(weather: store.enabled ? store.weather : .clear)
            .task { await store.refresh() }
            .allowsHitTesting(false)
    }
}

/// 날씨 효과 그림(안드로이드 `WeatherLayer` — 같은 식 · 같은 수). 동작 줄이기면 멈춘 한 장면(1.7초)
struct WeatherLayer: View {
    let weather: Weather
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @AppStorage(AccountPrefs.Key.reducedMotion) private var reduced = false

    var body: some View {
        if weather != .clear {
            if reduced || systemReduce {
                Canvas { context, size in WeatherPaint.draw(weather, t: 1.7, in: &context, size: size) }
            } else {
                TimelineView(.animation) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
                    Canvas { context, size in WeatherPaint.draw(weather, t: t, in: &context, size: size) }
                }
            }
        }
    }
}

/// 그리는 식(안드로이드 `drawRain` · `drawSnow` · `drawDust`) — 시안 카드 폭 361 기준 배율
enum WeatherPaint {
    static func rnd(_ i: Int, _ k: Int) -> Double {
        let x = sin(Double(i) * 127.1 + Double(k) * 311.7) * 43758.5453
        return x - floor(x)
    }

    static func rgba(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> Color {
        Color(red: r / 255, green: g / 255, blue: b / 255, opacity: min(1, max(0, a)))
    }

    static func draw(_ weather: Weather, t: Double, in context: inout GraphicsContext, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        switch weather {
        case .rain: rain(t, &context, size)
        case .snow: snow(t, &context, size)
        case .dust: dust(t, &context, size)
        case .clear: break
        }
    }

    private static func count(_ base: Int, _ size: CGSize) -> Int {
        let unit = Double(size.width) / 361
        return Int((Double(base) * (Double(size.height) / unit) / 340).rounded())
    }

    private static func positiveMod(_ a: Double, _ b: Double) -> Double {
        let r = a.truncatingRemainder(dividingBy: b)
        return r < 0 ? r + b : r
    }

    private static func rain(_ t: Double, _ context: inout GraphicsContext, _ size: CGSize) {
        let w = Double(size.width), h = Double(size.height), s = w / 361
        let full = Path(CGRect(origin: .zero, size: size))
        context.fill(full, with: .color(rgba(8, 14, 28, 0.16)))
        context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h * 0.5)),
                     with: .linearGradient(Gradient(colors: [rgba(170, 180, 200, 0.12), .clear]),
                                           startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.5)))
        for i in 0..<count(230, size) {
            let z = rnd(i, 1)
            let len = (10 + z * 28) * s
            let span = h + len + 40 * s
            let sp = (1.3 + z * 1.1) * h
            let y = positiveMod(rnd(i, 3) * span + t * sp, span) - len
            let x = rnd(i, 2) * (w + 60 * s) - 30 * s + (h - y) * 0.21 - h * 0.105
            var path = Path()
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x - len * 0.21, y: y + len))
            context.stroke(path, with: .color(rgba(214, 226, 248, 0.2 + z * 0.42)),
                           style: StrokeStyle(lineWidth: (0.55 + z * 0.95) * s, lineCap: .round))
        }
    }

    private static func snow(_ t: Double, _ context: inout GraphicsContext, _ size: CGSize) {
        let w = Double(size.width), h = Double(size.height), s = w / 361
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(rgba(225, 232, 244, 0.07)))
        for i in 0..<count(140, size) {
            let z = rnd(i, 1)
            let r = (0.7 + z * z * 3) * s
            let span = h + 4 * r
            let sp = (14 + z * 46) * s
            let y = positiveMod(rnd(i, 3) * span + t * sp, span) - 2 * r
            let x = rnd(i, 2) * w + sin(t * (0.5 + z * 0.7) + Double(i)) * (5 + z * 10) * s
            let alpha = 0.45 + z * 0.5
            if r > 2.2 * s {
                let big = r * 1.6
                let rect = CGRect(x: x - big, y: y - big, width: big * 2, height: big * 2)
                context.fill(Path(ellipseIn: rect),
                             with: .radialGradient(Gradient(colors: [rgba(255, 255, 255, alpha), .clear]),
                                                   center: CGPoint(x: x, y: y), startRadius: 0, endRadius: big))
            } else {
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                             with: .color(rgba(255, 255, 255, alpha)))
            }
        }
    }

    private static func dust(_ t: Double, _ context: inout GraphicsContext, _ size: CGSize) {
        let w = Double(size.width), h = Double(size.height), s = w / 361
        context.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(stops: [
                         .init(color: rgba(196, 182, 152, 0.46), location: 0),
                         .init(color: rgba(184, 172, 146, 0.30), location: 0.55),
                         .init(color: rgba(170, 160, 138, 0.20), location: 1),
                     ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        for i in 0..<7 {
            let rr = (110 + rnd(i, 4) * 120) * s
            let span = w + 2 * rr
            let x = positiveMod(rnd(i, 6) * span + t * (6 + rnd(i, 5) * 10) * s, span) - rr
            let y = rnd(i, 7) * h * 0.8
            context.fill(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)),
                         with: .radialGradient(Gradient(colors: [rgba(206, 192, 160, 0.10 + rnd(i, 8) * 0.08), .clear]),
                                               center: CGPoint(x: x, y: y), startRadius: 0, endRadius: rr))
        }
        for i in 0..<count(90, size) {
            let z = rnd(i, 1)
            let r = (0.5 + z * 0.8) * s
            let span = w + 10 * s
            let x = positiveMod(rnd(i, 2) * span + t * (5 + z * 12) * s, span) - 5 * s
            let y = rnd(i, 3) * h + sin(t * 0.8 + Double(i * 2)) * 4 * s
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(rgba(232, 222, 196, 0.22 + z * 0.3)))
        }
    }
}
