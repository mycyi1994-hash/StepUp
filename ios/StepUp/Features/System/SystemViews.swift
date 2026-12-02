import SwiftUI

/// 시작 · 첫 답 기다리기 — 로고 하나(실행 화면과 같은 로고 · 같은 크기 52 — 이어 보이게)
struct LaunchView: View {
    var showsProgress = false

    var body: some View {
        VStack(spacing: 24) {
            Image("Wordmark").resizable().scaledToFit().frame(height: 52).accessibilityLabel("StepUp")
            if showsProgress { ProgressView().tint(StepUpColors.secondaryLabel) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StepUpColors.pair(light: 0xFFF4F5FA, dark: 0xFF000000).ignoresSafeArea())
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

/// 그림(안드로이드 `UpdateRequiredScreen`) — 망원 한강 사진(밝게 = 위 절반 낮 · 어둡게 = 온 화면 저녁) 위 흐림, 화면 38% 아래에 제목(24) ·
/// 본문(body), 아래 주 버튼 하나 "업데이트하기". 로고는 두지 않는다
struct UpdateRequiredContent: View {
    var onUpdate: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let ground = dark ? Color(red: 7 / 255, green: 0x0B / 255, blue: 0x14 / 255) : Color.white
        GeometryReader { geo in
            ZStack(alignment: .top) {
                ground
                if let photo = BundleImage.named(dark ? "bg_mangwon_dusk" : "bg_mangwon_day") {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: dark ? geo.size.height : geo.size.height * 0.5)
                        .clipped()
                }
                LinearGradient(
                    stops: dark
                        ? [.init(color: .black.opacity(0.08), location: 0), .init(color: .black.opacity(0.18), location: 0.55),
                           .init(color: ground.opacity(0.78), location: 1)]
                        : [.init(color: .white.opacity(0.08), location: 0), .init(color: .white.opacity(0.22), location: 0.24),
                           .init(color: .white.opacity(0.9), location: 0.40), .init(color: .white, location: 0.46),
                           .init(color: .white, location: 1)],
                    startPoint: .top, endPoint: .bottom
                )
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
