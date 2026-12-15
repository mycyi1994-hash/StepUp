import SwiftUI

/// 시작 화면(안드로이드 `LaunchScene` — UI 최종 통합안 01_시작화면): 망원 한강공원 사진(밝게 = 위 절반 낮 · 어둡게 = 온 화면 저녁, 0.3초에 나타남) 위 흐림,
/// 화면 44% 쯤에 워드마크(52 — 실행 화면과 같은 크기)가 왼쪽에서 미끄러져 들어오고(0.5초), 아래 2pt 로딩 선은 실제로 기다리는 동안만 돈다.
struct LaunchView: View {
    /// 예전 인자(첫 답 기다리기) — 안드로이드처럼 두 단계 모두 로딩 선을 보인다
    var showsProgress = false
    /// 캡처는 다 들어온 모습으로(움직임 없이)
    var animated = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @AppStorage(AccountPrefs.Key.reducedMotion) private var appReduce = false
    @State private var entered = false
    @State private var photoShown = false

    private var reduced: Bool { systemReduce || appReduce || !animated }

    var body: some View {
        let dark = scheme == .dark
        GeometryReader { geo in
            ZStack(alignment: .top) {
                SpotPhotoBackdrop(dark: dark, height: geo.size.height)
                    .opacity(photoShown || reduced ? 1 : 0)
                VStack(spacing: 0) {
                    Spacer().frame(height: geo.size.height * 0.44)
                    Image("Wordmark").resizable().scaledToFit().frame(height: 52).accessibilityLabel("StepUp")
                        .opacity(entered || reduced ? 1 : 0)
                        .offset(x: entered || reduced ? 0 : -48)
                    Spacer()
                    LaunchLoadingLine(dark: dark, reduced: reduced)
                        .padding(.bottom, 104)
                        .accessibilityLabel(L("splash_preparing"))
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduced else { return }
            withAnimation(.easeOut(duration: 0.3)) { photoShown = true }
            withAnimation(.timingCurve(0.05, 0.7, 0.1, 1, duration: 0.5).delay(0.15)) { entered = true }
        }
    }
}

/// 시작 · 업데이트 화면의 바탕(안드로이드 `rememberSpotPhoto(Spots.byId("mangwon"), DUSK / DAY)` + 흐림) — 장소 사진 부품(`PlacePhoto`)으로
struct SpotPhotoBackdrop: View {
    let dark: Bool
    let height: CGFloat

    static let darkGround = Color(red: 7 / 255, green: 0x0B / 255, blue: 0x14 / 255)

    var body: some View {
        let ground = dark ? Self.darkGround : Color.white
        let spot = Spots.all.first { $0.id == "mangwon" }
        ZStack(alignment: .top) {
            ground
            PlacePhoto(place: spot?.name, lat: spot?.lat, lng: spot?.lng, seed: "mangwon", time: dark ? .dusk : .day)
                .frame(height: dark ? height : height * 0.5)
            LinearGradient(stops: dark ? Self.darkStops(ground) : Self.lightStops, startPoint: .top, endPoint: .bottom)
        }
    }

    private static func darkStops(_ ground: Color) -> [Gradient.Stop] {
        [.init(color: .black.opacity(0.08), location: 0), .init(color: .black.opacity(0.18), location: 0.55),
         .init(color: ground.opacity(0.78), location: 1)]
    }

    private static let lightStops: [Gradient.Stop] = [
        .init(color: .white.opacity(0.08), location: 0), .init(color: .white.opacity(0.22), location: 0.24),
        .init(color: .white.opacity(0.9), location: 0.40), .init(color: .white, location: 0.46), .init(color: .white, location: 1),
    ]
}

/// 아래 로딩 선 — 120 × 2, 길(어둡게 흰 22% · 밝게 검정 12%) 위로 채움(어둡게 흰색 · 밝게 파랑)이 왼쪽부터 1.2초에 차오르고 0.26초 쉬기를 되풀이
private struct LaunchLoadingLine: View {
    let dark: Bool
    let reduced: Bool

    var body: some View {
        TimelineView(.animation(paused: reduced)) { timeline in
            let fill: CGFloat = reduced ? 0.64 : Self.fill(at: timeline.date)
            ZStack(alignment: .leading) {
                Capsule().fill(dark ? Color.white.opacity(0.22) : Color.black.opacity(0.12))
                Capsule().fill(dark ? Color.white : StepUpColors.primary).frame(width: 120 * fill)
            }
            .frame(width: 120, height: 2)
        }
    }

    private static func fill(at date: Date) -> CGFloat {
        let cycle = 1.46
        let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle)
        guard t < 1.2 else { return 1 }
        let x = t / 1.2
        return CGFloat(1 - pow(1 - x, 3))
    }
}

/// 강제 업데이트(서버 0120) — 서버가 이 판을 더는 받지 않는다
struct UpdateRequiredView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        // App Store 앱으로(앱 번호가 아직 자리 값이면 App Store 검색)
        UpdateRequiredContent { openURL(model.service.config.updateURL) }
    }
}

/// 그림(안드로이드 `UpdateRequiredScreen`) — 시작 화면과 같은 바탕([SpotPhotoBackdrop] — 망원 한강 사진 · 흐림), 화면 38% 아래에 제목(24) ·
/// 본문(body), 아래 주 버튼 하나 "업데이트하기". 로고는 두지 않는다
struct UpdateRequiredContent: View {
    var onUpdate: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        GeometryReader { geo in
            ZStack(alignment: .top) {
                SpotPhotoBackdrop(dark: dark, height: geo.size.height)
                VStack(spacing: 0) {
                    Spacer().frame(height: geo.size.height * 0.38)
                    Text(L("tb_update_title")).font(StepUpFont.sans(24, .extraBold)).tracking(24 * -0.04)
                        .foregroundStyle(dark ? .white : StepUpColors.label)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text(L("tb_update_body")).stepUpText(StepUpType.body)
                        .foregroundStyle(dark ? .white.opacity(0.8) : StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                    Spacer()
                    PrimaryButton(title: L("tb_update_action"), arrow: false, action: onUpdate)
                        .frame(maxWidth: 420)
                        .padding(.bottom, 16)
                        .accessibilityIdentifier("update-required-go")
                }
                .padding(.horizontal, 24)
            }
        }
        .ignoresSafeArea(edges: .top)
    }
}
