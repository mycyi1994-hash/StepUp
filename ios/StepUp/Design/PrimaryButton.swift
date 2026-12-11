import SwiftUI

/// 주 버튼(안드로이드 `PrimaryButton`) — 파란 알약 54, 한 화면에 하나. 다음으로 넘어가는 주 버튼만 끝에 원 화살표.
/// 앞 아이콘이 있으면 끝 화살표는 두지 않는다(2026-11-28 디자인 점검).
struct PrimaryButton: View {
    enum Phase: Equatable { case idle, loading, disabled }

    let title: String
    var state: Phase = .idle
    var arrow: Bool = true
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            content
                .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                .padding(.leading, showsArrow ? 24 : 20)
                .padding(.trailing, showsArrow ? 7 : 20)
                .foregroundStyle(state == .disabled ? StepUpColors.onDisabled : StepUpColors.onPrimary)
                .background(Capsule().fill(state == .disabled ? StepUpColors.fillSecondary : StepUpColors.primary))
                // 흰 테두리 — 파란 주 버튼은 안쪽 선, 비활성은 없음
                .overlay {
                    if state != .disabled {
                        Capsule()
                            .inset(by: StepUpMetrics.photoRimWidth / 2)
                            .stroke(StepUpColors.rimPrimary, lineWidth: StepUpMetrics.photoRimWidth)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .disabled(state != .idle)
        .accessibilityLabel(title)
    }

    private var showsArrow: Bool { arrow && systemImage == nil && state == .idle }

    @ViewBuilder private var content: some View {
        switch state {
        case .loading:
            ProgressView().tint(StepUpColors.onPrimary)
        case .idle where showsArrow:
            HStack(spacing: 8) {
                Text(title).stepUpText(StepUpType.button).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    Circle().fill(Color.white)
                    Image(systemName: "arrow.right").font(.system(size: 17, weight: .bold)).foregroundStyle(StepUpColors.primary)
                }
                .frame(width: 40, height: 40)
            }
        default:
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 18, weight: .semibold)) }
                Text(title).stepUpText(StepUpType.button).lineLimit(2).multilineTextAlignment(.center)
            }
        }
    }
}

/// 누르면 살짝 작아진다(안드로이드 `pressable`)
struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

#Preview {
    VStack(spacing: 12) {
        PrimaryButton(title: "러닝 시작", action: {})
        PrimaryButton(title: "Google로 계속하기", arrow: false, action: {})
        PrimaryButton(title: "저장 중", state: .loading, action: {})
        PrimaryButton(title: "들어가기", state: .disabled, action: {})
    }
    .padding()
    .background(StepUpColors.background)
}
