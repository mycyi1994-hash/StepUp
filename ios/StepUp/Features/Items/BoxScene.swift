import SwiftUI

/// 상자 장면의 한 때(안드로이드 `BoxPhase`)
enum BoxPhase: Equatable {
    /// 눌러서 열기
    case ready
    /// 서버가 결과를 확인하는 중
    case opening
    /// 결과를 아직 모른다 — busy 면 확인하는 중, 아니면 "결과 다시 확인"
    case checking(busy: Bool, unknown: Bool)
    /// 열지 못했다(기회는 그대로)
    case stopped(String)
    /// 받은 신발 — canMore 면 "하나 더 열기"
    case result(ServerSneaker, name: String, canMore: Bool)
}

private enum BoxSceneColor {
    static let top = ShoePalette.rgb(0x1C1450)
    static let bottom = ShoePalette.rgb(0x110B30)
    static let glow = ShoePalette.rgb(0x7B5CFF)
    static let fullGreen = ShoePalette.rgb(0x14B88A)
}

/// 아이템 탭의 상자 열기(안드로이드 `BoxOpenScene` — items-06 · 07): 짙은 보라 바탕에 도는 빛줄기, 가운데 상자(또는 받은 신발 카드), 아래 안내 · 버튼
struct BoxOpenScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kind: DrawKind
    let left: Int
    let phase: BoxPhase
    let onOpen: () -> Void
    let onCheck: () -> Void
    let onMore: () -> Void
    let onClose: () -> Void
    /// 캡처는 멈춘 그림으로
    var still = false

    private var waiting: Bool {
        if phase == .opening { return true }
        if case .checking(let busy, _) = phase { return busy }
        return false
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still || reduceMotion)) { context in
            let t: Double = still || reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            let spin: Double = Self.spin(t)
            // 1.6초 위아래(−6 ~ 6) · 흔들림 90ms(−3 ~ 3도)
            let bob: Double = phase == .ready ? Self.wave(t, period: 1.6, amplitude: 6) : 0
            let shake: Double = waiting ? Self.wave(t, period: 0.09, amplitude: 3) : 0
            ZStack {
                LinearGradient(colors: [BoxSceneColor.top, BoxSceneColor.bottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                rays(spin).ignoresSafeArea()
                GeometryReader { proxy in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        if case .result(let shoe, let name, _) = phase {
                            resultCard(shoe, name).frame(width: min(320, proxy.size.width * 0.66))
                        } else {
                            Button(action: onOpen) {
                                BoxArt(kind: kind)
                                    .frame(width: min(380, proxy.size.width * 0.78))
                                    .offset(y: bob)
                                    .rotationEffect(.degrees(shake))
                            }
                            .buttonStyle(.plain)
                            .disabled(phase != .ready)
                            .accessibilityIdentifier("bag-box-tap")
                            Spacer().frame(height: 36)
                            sceneText
                        }
                        Spacer(minLength: 0)
                        bottom
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                }
            }
        }
        .accessibilityIdentifier("bag-box-scene")
    }

    @ViewBuilder private var sceneText: some View {
        switch phase {
        case .ready:
            Text(L("iv3_tap_open")).ui(21, .bold).foregroundStyle(.white)
        case .opening:
            VStack(spacing: 12) {
                ProgressView().tint(.white).controlSize(.large)
                Text(L("draw_blue_request_head")).ui(18, .bold).foregroundStyle(.white)
            }
        case .checking(let busy, let unknown):
            VStack(spacing: 0) {
                if busy { ProgressView().tint(.white).controlSize(.large).padding(.bottom, 12) }
                Text(L(unknown ? "dv3_check_unknown_head" : "dv2_check_head")).ui(19, .bold).foregroundStyle(.white).multilineTextAlignment(.center)
                Text(L("draw_blue_check_sub")).ui(15, .regular).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).padding(.top, 6)
            }
        case .stopped(let reason):
            VStack(spacing: 6) {
                Text(L("dv2_stop_title")).ui(19, .bold).foregroundStyle(.white).multilineTextAlignment(.center)
                Text(reason).ui(15, .regular).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
                    .accessibilityIdentifier("bag-box-stop")
            }
        case .result:
            EmptyView()
        }
    }

    @ViewBuilder private var bottom: some View {
        switch phase {
        case .ready:
            Text(L("iv3_box_of", L(kind == .premium ? "boxes_premium" : "boxes_normal"), max(1, left)))
                .ui(16, .medium).foregroundStyle(.white.opacity(0.72)).padding(.bottom, 28)
        case .opening:
            Spacer().frame(height: 56)
        case .checking(let busy, _):
            buttons(right: busy ? nil : (L("dv2_check_again"), onCheck))
        case .stopped:
            buttons(right: nil)
        case .result(_, _, let canMore):
            buttons(right: canMore ? (L("iv3_open_more"), onMore) : nil)
        }
    }

    /// 왼쪽 유리(닫기), 오른쪽 흰 바탕(주 행동). 오른쪽이 없으면 왼쪽이 다 차지한다
    private func buttons(right: (String, () -> Void)?) -> some View {
        GeometryReader { proxy in
            let w = proxy.size.width - 12
            HStack(spacing: 12) {
                pill(L("dv2_close"), glass: true, action: onClose).frame(width: right == nil ? proxy.size.width : w * 0.42)
                    .accessibilityIdentifier("bag-box-close")
                if let right {
                    pill(right.0, glass: false, action: right.1).frame(width: w * 0.58).accessibilityIdentifier("bag-box-more")
                }
            }
        }
        .frame(height: 56)
        .padding(.bottom, 12)
    }

    private func pill(_ text: String, glass: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).ui(17, .bold).foregroundStyle(glass ? Color.white : ShoePalette.rgb(0x1E4ED8)).lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Capsule().fill(glass ? Color.white.opacity(0.14) : Color.white))
        }
        .buttonStyle(.plain)
    }

    /// 받은 신발 카드 — 파란 줄무늬 카드에 신발 · 이름 · "내 보유 신발에 추가됐어요."
    private func resultCard(_ shoe: ServerSneaker, _ name: String) -> some View {
        ZStack {
            LinearGradient(colors: [ShoePalette.rgb(0x3B6DF6), ShoePalette.rgb(0x1E4ED8)], startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                var x = -size.height
                while x < size.width {
                    var line = Path()
                    line.move(to: CGPoint(x: x, y: size.height))
                    line.addLine(to: CGPoint(x: x + size.height, y: 0))
                    ctx.stroke(line, with: .color(.white.opacity(0.07)), lineWidth: 13)
                    x += 30
                }
            }
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ShoeImage(shoe, trim: false).aspectRatio(1.35, contentMode: .fit).scaleEffect(1.35).padding(.horizontal, 6)
                Spacer().frame(height: 14)
                Text(name).ui(22, .extraBold).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2)
                    .accessibilityIdentifier("bag-box-result-name")
                Text(L("dv2_result_added")).ui(15, .regular).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center)
                    .padding(.top, 4)
                Spacer(minLength: 0)
            }
            .padding(16)
        }
        .aspectRatio(0.76, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 30))
        .overlay(RoundedRectangle(cornerRadius: 30).stroke(Color.white.opacity(0.22), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bag-box-result")
    }

    private static func spin(_ t: Double) -> Double {
        t.truncatingRemainder(dividingBy: 60) / 60 * 360
    }

    /// −amplitude ~ amplitude 를 period 초 동안 오가는 값
    private static func wave(_ t: Double, period: Double, amplitude: Double) -> Double {
        let phase: Double = 0.5 - 0.5 * cos(t / period * Double.pi)
        return -amplitude + 2 * amplitude * phase
    }

    /// 빛줄기 — 가운데에서 퍼지는 쐐기 열여덟, 가운데 보라 빛
    private func rays(_ turn: Double) -> some View {
        Canvas { ctx, size in
            Self.drawRays(&ctx, size: size, turn: turn)
        }
        .accessibilityHidden(true)
    }

    private static func wedge(_ center: CGPoint, _ reach: CGFloat, _ a0: Double, _ a1: Double) -> Path {
        let x0: CGFloat = center.x + reach * CGFloat(cos(a0))
        let y0: CGFloat = center.y + reach * CGFloat(sin(a0))
        let x1: CGFloat = center.x + reach * CGFloat(cos(a1))
        let y1: CGFloat = center.y + reach * CGFloat(sin(a1))
        var path = Path()
        path.move(to: center)
        path.addLine(to: CGPoint(x: x0, y: y0))
        path.addLine(to: CGPoint(x: x1, y: y1))
        path.closeSubpath()
        return path
    }

    private static func drawRays(_ ctx: inout GraphicsContext, size: CGSize, turn: Double) {
        let center = CGPoint(x: size.width / 2, y: size.height * 0.45)
        let reach: CGFloat = max(size.width, size.height) * 1.2
        let n = 18
        let step: Double = 2 * Double.pi / Double(n)
        let half: Double = Double.pi / Double(n)
        let offset: Double = turn * Double.pi / 180
        var path = Path()
        for i in 0..<n {
            let a0: Double = Double(i) * step + offset
            path.addPath(wedge(center, reach, a0, a0 + half))
        }
        ctx.fill(path, with: .color(.white.opacity(0.06)))
        let r: CGFloat = size.width * 0.62
        let circle = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        let glow = Gradient(colors: [BoxSceneColor.glow.opacity(0.62), .clear])
        ctx.fill(circle, with: .radialGradient(glow, center: center, startRadius: 0, endRadius: r))
    }
}

/// 다 찼어요(안드로이드 `BagUsedScreen` — items-05): 신발(또는 아이템) 그림 · "내구도가 가득 찼어요" · 큰 숫자 · 신발 이름, 아래 "확인"
struct BagUsedScreen: View {
    @Environment(\.colorScheme) private var scheme
    let headline: String
    let big: String?
    let sub: String?
    let shoe: ServerSneaker?
    let kind: ItemKind
    let onOk: () -> Void

    var body: some View {
        let green = scheme == .dark ? ShoePalette.rgb(0x34D399) : BoxSceneColor.fullGreen
        GeometryReader { proxy in
            ZStack {
                StepUpColors.background.ignoresSafeArea()
                RadialGradient(colors: [green.opacity(scheme == .dark ? 0.16 : 0.10), .clear], center: .center, startRadius: 0,
                               endRadius: max(proxy.size.width, proxy.size.height) / 2).ignoresSafeArea()
                Canvas { ctx, size in
                    let dots: [(CGFloat, CGFloat, Color)] = [
                        (0.29, 0.16, ShoePalette.rgb(0x7B5CFF)), (0.72, 0.14, ShoePalette.rgb(0xFFD166)), (0.83, 0.20, ShoePalette.rgb(0x3D74FA)),
                        (0.19, 0.22, BoxSceneColor.fullGreen), (0.14, 0.41, ShoePalette.rgb(0xFFD166)), (0.87, 0.40, BoxSceneColor.fullGreen),
                    ]
                    for (x, y, color) in dots {
                        ctx.fill(Path(ellipseIn: CGRect(x: size.width * x - 6, y: size.height * y - 6, width: 12, height: 12)), with: .color(color))
                    }
                }
                .ignoresSafeArea()
                .accessibilityHidden(true)
                VStack(spacing: 0) {
                    // 위 0.8 : 아래 1.2 — 같은 몫의 빈칸 둘 : 셋
                    Spacer(minLength: 0)
                    Spacer(minLength: 0)
                    Group {
                        if let shoe {
                            ShoeImage(shoe)
                        } else if let image = BundleImage.named(kind.imageName) {
                            Image(uiImage: image).resizable().scaledToFit().scaleEffect(0.9)
                        }
                    }
                    .frame(width: proxy.size.width * 0.66, height: proxy.size.width * 0.66 / 1.6)
                    Spacer().frame(height: 28)
                    Text(headline).ui(27, .extraBold).foregroundStyle(StepUpColors.label).multilineTextAlignment(.center)
                    if let big {
                        Text(big).font(StepUpFont.number(56)).foregroundStyle(green).padding(.top, 10)
                    }
                    if let sub {
                        Text(sub).ui(17, .regular).foregroundStyle(StepUpColors.secondaryLabel).multilineTextAlignment(.center).padding(.top, 8)
                    }
                    Spacer(minLength: 0)
                    Spacer(minLength: 0)
                    Spacer(minLength: 0)
                    PrimaryButton(title: L("dv2_ok"), arrow: false, action: onOk)
                        .padding(.bottom, 12)
                        .accessibilityIdentifier("bag-used-ok")
                }
                .padding(.horizontal, 20)
            }
        }
        .accessibilityIdentifier("bag-used")
    }
}

extension DrawKind: Identifiable {
    var id: String { rawValue }
}

extension ItemKind: Identifiable {
    var id: String { rawValue }
}
