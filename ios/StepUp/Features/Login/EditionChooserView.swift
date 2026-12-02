import SwiftUI

/// 첫 설정(안드로이드 `S2SetupFlow` · 시안 7-3) — 로그인 · 접속 코드를 지난 새 회원에게 한 번, PRO · LITE 고르기.
/// LITE 는 잠겨 있다(안드로이드 `EditionChooser.LITE_OPEN` false) — 누르면 고르지 않고 "곧 열려요"만 2초.
/// 스토어 판은 판을 바꾸는 길이 없어 "나중에 바꿀 수 있어요" 줄이 없다(`changeLaterShown` = LiteFeature.AVAILABLE = 테스트 판).
struct EditionChooserView: View {
    var onDone: () -> Void
    @State private var notice: String?

    var body: some View {
        EditionChooserContent(notice: notice, onPickLite: {
            notice = L("edition_lite_soon")
            Task {
                try? await Task.sleep(for: .seconds(2))
                notice = nil
            }
        }, onStart: {
            UserDefaults.standard.set(true, forKey: EditionChooserView.seenKey)
            onDone()
        })
    }

    /// "첫 설정 봤음"(안드로이드 `UserPrefs.setS2SetupSeen`)
    static let seenKey = "s2_setup_seen"
}

/// 판 고르기 그림 — 왼쪽 위 로고(138) · 큰 제목(27) · 카드 둘(스댕이가 카드 위로 튀어나온다) · 아래 주 버튼 하나
struct EditionChooserContent: View {
    var notice: String?
    var onPickLite: () -> Void = {}
    var onStart: () -> Void = {}

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let proTop = Color(red: 0x0E / 255, green: 0x1F / 255, blue: 0x5C / 255)
    private static let proBottom = Color(red: 0x3D / 255, green: 0x74 / 255, blue: 0xFA / 255)
    private static let proEdge = Color(red: 0x6E / 255, green: 0x9B / 255, blue: 1)
    private static let liteTop = Color(red: 1, green: 0xF1 / 255, blue: 0xB8 / 255)
    private static let liteBottom = Color(red: 1, green: 0xD6 / 255, blue: 0x6B / 255)
    private static let liteInk = Color(red: 0x5A / 255, green: 0x43 / 255, blue: 0)

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Image(scheme == .dark ? "WordmarkWhite" : "Wordmark").resizable().scaledToFit().frame(width: 138, alignment: .leading)
                            .accessibilityLabel("StepUp")
                            .padding(.horizontal, 24).padding(.top, 20)
                        Text(L("edition_pick_title")).font(StepUpFont.sans(27, .black)).tracking(27 * -0.045).lineSpacing(27 * 0.1)
                            .foregroundStyle(StepUpColors.label)
                            .padding(.horizontal, 24).padding(.top, 14)
                            .accessibilityAddTraits(.isHeader)
                        card(pro: true).padding(.top, 20)
                        card(pro: false).padding(.top, 16).padding(.bottom, 20)
                    }
                }
                PrimaryButton(title: L("edition_start_pro"), arrow: false, action: onStart)
                    .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 12)
                    .accessibilityIdentifier("setup-primary")
            }
            if let notice {
                Text(notice).runText(15, .semibold).foregroundStyle(.white)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Capsule().fill(Color.black.opacity(0.82)))
                    .padding(.bottom, 84)
                    .transition(.opacity)
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
    }

    /// 카드 — PRO 파랑(고름 · 파란 그림자 · 둘레 2 · 흰 체크), LITE 노랑(잠김 72% · "준비 중" 칩). 그림은 카드 위로 92 / 78 튀어나온다
    private func card(pro: Bool) -> some View {
        let pupWidth: CGFloat = pro ? 160 : 112
        let aspect: CGFloat = pro ? 531 / 554 : 173 / 164
        let above: CGFloat = pro ? 92 : 78
        let pupHeight = pupWidth / aspect
        let shape = RoundedRectangle(cornerRadius: 30)
        let ink = pro ? Color.white : Self.liteInk
        return Button(action: pro ? {} : onPickLite) {
            ZStack(alignment: .top) {
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Text(L(pro ? "edition_pro" : "edition_lite")).font(StepUpFont.sans(30, .black)).foregroundStyle(ink)
                        if !pro { soonChip }
                    }
                    Text(L(pro ? "edition_pro_body" : "edition_lite_body")).runText(15, .medium, height: 1.47)
                        .foregroundStyle(pro ? Color.white.opacity(0.88) : Self.liteInk)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.top, pupHeight - above + (pro ? 12 : 28))
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity)
                .background(shape.fill(LinearGradient(colors: pro ? [Self.proTop, Self.proBottom] : [Self.liteTop, Self.liteBottom],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing)))
                .overlay(pro ? shape.stroke(Self.proEdge, lineWidth: 2) : nil)
                .shadow(color: pro ? Self.proBottom.opacity(0.45) : .clear, radius: pro ? 16 : 0, y: pro ? 8 : 0)
                .opacity(pro ? 1 : 0.72)
                .padding(.horizontal, 20)
                .padding(.top, above)
                if pro {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Self.proBottom)
                        .frame(width: 32, height: 32).background(Circle().fill(.white))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 40).padding(.top, above + 18)
                }
                PupArt(pro: pro, width: pupWidth, height: pupHeight, animate: pro && !reduceMotion, dark: scheme == .dark)
                    .opacity(pro ? 1 : 0.72)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(pro ? .isSelected : [])
        .accessibilityIdentifier(pro ? "edition-pro" : "edition-lite")
    }

    private var soonChip: some View {
        HStack(spacing: 4) {
            Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold))
            Text(L("runflow_soon")).runText(12, .bold)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(Capsule().fill(Color.black.opacity(0.25)))
    }
}

/// 카드 위 스댕이 — PRO 는 달리는 듯 위아래로 흔들리고(0.34초 왕복 · 기울기 ±2.5°) 왼쪽에 속도 줄 셋(48 · 38 · 28)
private struct PupArt: View {
    let pro: Bool
    let width: CGFloat
    let height: CGFloat
    let animate: Bool
    let dark: Bool
    @State private var lift = false

    var body: some View {
        let line = dark ? Color.white.opacity(0.7) : Color(red: 0x3D / 255, green: 0x74 / 255, blue: 0xFA / 255).opacity(0.35)
        ZStack(alignment: .topLeading) {
            if pro {
                ForEach(Array([(62.0, 48.0, 34.0), (78.0, 38.0, 26.0), (94.0, 28.0, 18.0)].enumerated()), id: \.offset) { _, item in
                    Capsule().fill(line).frame(width: item.1, height: 5).offset(x: item.2 - (lift ? 6 : 0), y: item.0)
                }
            }
            if let image = BundleImage.named(pro ? "edition_pup_pro" : "edition_pup_lite") {
                Image(uiImage: image).resizable().scaledToFit().frame(width: width, height: height)
                    .offset(y: lift ? -6 : 0)
                    .rotationEffect(.degrees(lift ? 2.5 : -2.5))
                    .frame(width: width + (pro ? 120 : 0), height: height)
            }
        }
        .frame(width: width + (pro ? 120 : 0), height: height)
        .accessibilityHidden(true)
        .onAppear {
            guard animate else { return }
            withAnimation(.linear(duration: 0.34).repeatForever(autoreverses: true)) { lift = true }
        }
    }
}
