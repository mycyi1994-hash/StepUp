import SwiftUI

/// 상자 열기(안드로이드 `UnboxingStage` — 전달본 키프레임 그대로). 그림 좌표 390 × 420, 2,000ms(동작 줄이기면 200ms 사라지고 나타남).
/// 뚜껑: 140 ~ 500ms 들림 · 500 ~ 800ms 옆으로. 신발: 450 ~ 1,030ms 솟음 · 1,180 ~ 1,700ms 내려앉음. 상자: 920 ~ 1,500ms 오른쪽으로 빠짐.
struct UnboxingStage: View {
    @Environment(\.colorScheme) private var scheme
    let shoe: ServerSneaker
    let kind: DrawKind
    let start: Date
    let reduced: Bool
    /// 캡처 — 한 순간(밀리초)
    var frozenAt: Double?

    static let openingMs = 2_000.0
    static let reducedMs = 200.0
    private static let img = 1254.0
    private static let artW = 390.0
    private static let artH = 420.0
    private static let boxScale = 0.266
    private static let shoeScale = 0.249

    private struct Pose { var x: Double, y: Double, scale: Double, rotation: Double, alpha: Double = 1 }

    private static func bezier(_ x: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
        // 3차 베지어(0,0 → 1,1) — x 로 t 를 찾고 y 를 돌려준다
        var lo = 0.0, hi = 1.0, t = x
        for _ in 0..<30 {
            t = (lo + hi) / 2
            let bx = 3 * (1 - t) * (1 - t) * t * x1 + 3 * (1 - t) * t * t * x2 + t * t * t
            if bx < x { lo = t } else { hi = t }
        }
        return 3 * (1 - t) * (1 - t) * t * y1 + 3 * (1 - t) * t * t * y2 + t * t * t
    }

    private static func move(_ x: Double) -> Double { bezier(x, 0.77, 0, 0.175, 1) }
    private static func enter(_ x: Double) -> Double { bezier(x, 0.23, 1, 0.32, 1) }

    private static func phase(_ t: Double, _ from: Double, _ to: Double, _ easing: (Double) -> Double) -> Double {
        easing(min(1, max(0, (t - from) / (to - from))))
    }

    private func boxPose(_ t: Double, _ fade: Double) -> Pose {
        if reduced && frozenAt == nil { return Pose(x: 195, y: 330, scale: Self.boxScale, rotation: 0, alpha: 1 - fade) }
        let slide = Self.phase(t, 920, 1_500, Self.move)
        return Pose(x: 195 + 440 * slide, y: 330 + 25 * slide, scale: Self.boxScale - 0.02 * slide, rotation: 5 * slide)
    }

    private func lidPose(_ t: Double, _ fade: Double) -> Pose {
        if reduced && frozenAt == nil { return Pose(x: 195, y: 222, scale: Self.boxScale, rotation: 0, alpha: 1 - fade) }
        let lift = Self.phase(t, 140, 500, Self.move)
        let away = Self.phase(t, 500, 800, Self.move)
        return Pose(x: 195 + 50 * lift + 424 * away, y: 222 - 87 * lift + 18 * away, scale: Self.boxScale, rotation: 8 * lift + 5 * away)
    }

    private func shoePose(_ t: Double, _ fade: Double) -> Pose {
        if reduced && frozenAt == nil { return Pose(x: 195, y: 255, scale: Self.shoeScale, rotation: 0, alpha: fade) }
        let rise = Self.phase(t, 450, 1_030, Self.move)
        let land = Self.phase(t, 1_180, 1_700, Self.move)
        return Pose(x: 195, y: 362 - 219.3 * rise + 112.3 * land, scale: 0.209 + 0.038 * rise + 0.002 * land, rotation: -4 * rise + 4 * land)
    }

    private func shoeMask(_ t: Double) -> Double {
        reduced && frozenAt == nil ? Self.artH : 310 + 110 * Self.phase(t, 917, 1_170, Self.enter)
    }

    var body: some View {
        TimelineView(.animation(paused: frozenAt != nil)) { timeline in
            let end = reduced ? Self.reducedMs : Self.openingMs
            let t = frozenAt ?? min(end, timeline.date.timeIntervalSince(start) * 1000)
            let fade = reduced && frozenAt == nil ? min(1, max(0, t / Self.reducedMs)) : 0
            GeometryReader { proxy in
                let unit: Double = Double(proxy.size.width) / Self.artW
                ZStack(alignment: .topLeading) {
                    glow(unit: unit, t: t, fade: fade)
                    layer(image: "draw_box_body", unit: unit, base: Self.boxScale, anchorY: 957.4, pose: boxPose(t, fade))
                    layer(view: AnyView(ShoeImage(shoe, trim: false)), unit: unit, base: Self.shoeScale, anchorY: Self.img / 2, pose: shoePose(t, fade))
                        .mask(alignment: .topLeading) {
                            Rectangle().frame(width: proxy.size.width, height: max(0, shoeMask(t) * unit))
                        }
                    layer(image: "draw_box_body", unit: unit, base: Self.boxScale, anchorY: 957.4, pose: boxPose(t, fade), frontRim: true)
                    layer(image: kind == .premium ? "draw_box_lid_premium" : "draw_box_lid", unit: unit, base: Self.boxScale, anchorY: 551.9,
                          pose: lidPose(t, fade))
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .clipped()
            }
            .aspectRatio(Self.artW / Self.artH, contentMode: .fit)
        }
        .accessibilityHidden(true)
    }

    /// 상자 뒤의 푸른 빛 · 바닥 그림자
    private func glow(unit: Double, t: Double, fade: Double) -> some View {
        Canvas { ctx, _ in
            let c = CGPoint(x: 195 * unit, y: 250 * unit)
            let r = 170 * unit
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .radialGradient(
                Gradient(colors: [ShoePalette.rgb(0x0754FF, 0.5), ShoePalette.rgb(0x48D9FA, 0.125), .clear]), center: c, startRadius: 0, endRadius: r))
            soft(&ctx, CGPoint(x: 195 * unit, y: 372 * unit), 300 * unit, 44 * unit, scheme == .dark ? 0.5 : 0.25)
            let box = boxPose(t, fade)
            soft(&ctx, CGPoint(x: box.x * unit, y: 329 * unit), 290 * unit, 62 * unit, 0.40 * box.alpha)
            let land = reduced && frozenAt == nil ? fade : Self.phase(t, 1_170, 1_750, Self.move)
            let width = (0.968 - 0.062 * (reduced && frozenAt == nil ? 1 : land)) * 320
            let height = (0.561 - 0.155 * (reduced && frozenAt == nil ? 1 : land)) * 64
            soft(&ctx, CGPoint(x: 195 * unit, y: 351 * unit), width * unit, height * unit, 0.13 + 0.62 * land)
        }
    }

    private func soft(_ ctx: inout GraphicsContext, _ center: CGPoint, _ width: Double, _ height: Double, _ alpha: Double) {
        guard alpha > 0, width > 0, height > 0 else { return }
        var layer = ctx
        layer.translateBy(x: center.x, y: center.y)
        layer.scaleBy(x: 1, y: height / width)
        let r = width / 2
        layer.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)), with: .radialGradient(
            Gradient(colors: [.black.opacity(min(1, alpha)), .clear]), center: .zero, startRadius: 0, endRadius: r))
    }

    /// 전달본 좌표의 한 겹 — 정사각 그림을 base 배율로 두고, 앵커를 pose 위치에 맞춰 옮기고 · 돌리고 · 키운다
    private func layer(image: String? = nil, view: AnyView? = nil, unit: Double, base: Double, anchorY: Double, pose: Pose,
                       frontRim: Bool = false) -> some View {
        let side = unit * Self.img * base
        let anchor = UnitPoint(x: 0.5, y: anchorY / Self.img)
        return Group {
            if let image, let ui = BundleImage.named(image) {
                Image(uiImage: ui).resizable().scaledToFit()
            } else if let view {
                view
            } else {
                Color.clear
            }
        }
        .frame(width: side, height: side)
        .clipShape(FrontRim(on: frontRim))
        .scaleEffect(pose.scale / base, anchor: anchor)
        .rotationEffect(.degrees(pose.rotation), anchor: anchor)
        .opacity(pose.alpha)
        .offset(x: pose.x * unit - 0.5 * side, y: pose.y * unit - anchorY / Self.img * side)
    }

    /// 상자 몸통의 앞면만(뚜껑 자리 아래) — 올라오는 신발의 아래쪽을 가린다
    private struct FrontRim: Shape {
        let on: Bool
        func path(in rect: CGRect) -> Path {
            guard on else { return Path(rect) }
            var p = Path()
            let w = rect.width, h = rect.height
            p.move(to: CGPoint(x: 0, y: h * 578 / 1254))
            p.addLine(to: CGPoint(x: w * 976 / 1254, y: h * 710 / 1254))
            p.addLine(to: CGPoint(x: w, y: h * 504 / 1254))
            p.addLine(to: CGPoint(x: w, y: h))
            p.addLine(to: CGPoint(x: 0, y: h))
            p.closeSubpath()
            return p
        }
    }
}
