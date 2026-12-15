import SwiftUI

/// 상자 사기(안드로이드 `BoxShopPage` — 리디자인 16): 꽉 찬 화면에 큰 카드 둘(일반 상자 파랑 · 빗금, 상급 상자 보라 · 점). 카드마다 무엇을 주는지 ·
/// 이름 · 값 · 이번 기간에 남은 수(또는 못 사는 까닭) · 상자 · "사기". 사기는 확인 한 번 뒤 `box_buy`(요청 번호 — 답을 잃고 다시 눌러도 한 번만).
/// 팔지 않는 상자는 카드를 두지 않는다. 값 · 한도 · 잔고는 서버 `box_status`.
struct BoxShopView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// 뽑기 메인 "SUP로 상자 사기" 카드에서 누른 상자 — 현황이 오는 대로 그 확인 창
    var ask: BoxStatus.Kind?

    @State private var confirm: BoxStatus.Kind?
    @State private var retry = false
    @State private var buying = false
    @State private var note: BoxShopNote?
    @State private var request = EconomyAPI.requestId()

    private var draws: DrawStore { model.draws }

    var body: some View {
        BoxShopContent(
            boxes: draws.boxes, loading: draws.boxes == nil && !draws.boxesFailed, failed: draws.boxesFailed, note: note,
            onAsk: { open($0) }, onReload: { Task { await draws.refreshBoxes() } }, onClose: { dismiss() }
        )
        .task {
            await draws.refreshBoxes()
            if let ask { open(ask) }
        }
        .sheet(item: $confirm) { kind in
            if let boxes = draws.boxes {
                BoxConfirmContent(boxes: boxes, kind: kind, retry: retry, buying: buying,
                                  onConfirm: { Task { await buy(kind) } }, onCancel: { if !buying { confirm = nil } })
                    .interactiveDismissDisabled(buying)
            }
        }
        .accessibilityIdentifier("box-shop")
    }

    /// 사기 칸의 "사기" — 서버 현황으로 살 수 있을 때만 확인으로. 새로 누른 사기는 새 요청 번호
    private func open(_ kind: BoxStatus.Kind) {
        guard !buying, let boxes = draws.boxes, boxes.block(kind) == nil else { return }
        request = EconomyAPI.requestId()
        retry = false
        confirm = kind
    }

    private func buy(_ kind: BoxStatus.Kind) async {
        buying = true
        let answer = await draws.buy(kind, request: request)
        buying = false
        switch answer {
        case .bought(let got):
            confirm = nil
            note = .bought(got)
        case .refused(let key):
            confirm = nil
            note = .refused(kind, key)
        case .signIn:
            confirm = nil
            note = .refused(kind, "boxes_refused_sign_in")
        case .retry:
            // 응답만 잃었을 수 있다 — 같은 번호로 다시(두 번 치르지 않는다)
            retry = true
        }
    }
}

/// 방금 산 결과 · 거절 까닭(안드로이드 `BoxNote`)
enum BoxShopNote: Equatable {
    case bought(BoxStatus.Kind)
    case refused(BoxStatus.Kind, String)
}

/// 판의 몸(상태 없는 그림 — 화면 캡처도 이것을 그린다)
struct BoxShopContent: View {
    let boxes: BoxStatus?
    let loading: Bool
    let failed: Bool
    let note: BoxShopNote?
    let onAsk: (BoxStatus.Kind) -> Void
    let onReload: () -> Void
    let onClose: () -> Void

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                ShopPageHeader(title: L("sb_box_shop"), onBack: onClose) { SupPill(balance: boxes?.balance) }
                    .frame(minHeight: 60)
                if let boxes {
                    list(boxes, height: proxy.size.height)
                } else {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(L(failed && !loading ? "boxes_failed" : "boxes_loading")).ui(15, .medium, line: 1.5)
                            .foregroundStyle(StepUpColors.secondaryLabel).frame(maxWidth: .infinity, alignment: .leading)
                        if failed && !loading {
                            PrimaryButton(title: L("dv2_action_reload"), arrow: false, action: onReload)
                        }
                    }
                    .padding(.top, 24)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(StepUpColors.background.ignoresSafeArea())
    }

    private func list(_ boxes: BoxStatus, height: CGFloat) -> some View {
        let kinds: [BoxStatus.Kind] = [.normal, .premium].filter { boxes.block($0) != .notSelling }
        let free: CGFloat = height - 60 - (note != nil ? 72 : 0) - 48
        let share: CGFloat = kinds.isEmpty ? 0 : (free - 14 * CGFloat(kinds.count - 1)) / CGFloat(kinds.count)
        let cardHeight: CGFloat = min(460, max(300, share))
        return ScrollView {
            VStack(spacing: 14) {
                if let note { noteLine(note, boxes) }
                if kinds.isEmpty {
                    Text(L("boxes_block_selling")).ui(15, .medium, line: 1.5).foregroundStyle(StepUpColors.secondaryLabel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(kinds, id: \.self) { kind in
                    BoxShopCard(boxes: boxes, kind: kind) { onAsk(kind) }.frame(height: cardHeight)
                }
            }
            .padding(.top, 8).padding(.bottom, 16)
        }
    }

    @ViewBuilder private func noteLine(_ note: BoxShopNote, _ boxes: BoxStatus) -> some View {
        switch note {
        case .bought(let kind):
            RunNotice(title: L(kind == .normal ? "boxes_bought_normal" : "boxes_bought_premium"), kind: .info)
        case .refused(_, let key):
            let text: String = key == "boxes_block_limit_day" ? L("boxes_refused_limit_day", boxes.normalLimit)
                : key == "boxes_block_limit_week" ? L("boxes_refused_limit_week", boxes.premiumLimit)
                : L(key)
            RunNotice(title: text, kind: .warn)
        }
    }
}

/// 상자 카드 — 왼쪽 위 무엇을 주는지 · 이름, 오른쪽 위 값 · 남은 수(또는 못 사는 까닭), 가운데 상자, 아래 "사기"(안드로이드 `ShopCard`)
private struct BoxShopCard: View {
    let boxes: BoxStatus
    let kind: BoxStatus.Kind
    let onAsk: () -> Void

    var body: some View {
        let normal = kind == .normal
        let block = boxes.block(kind)
        let limit = normal ? boxes.normalLimit : boxes.premiumLimit
        let bought = normal ? boxes.normalBought : boxes.premiumBought
        let sub: String = {
            switch block {
            case .limit: return L(normal ? "boxes_block_limit_day" : "boxes_block_limit_week")
            case .balance: return L("boxes_block_balance")
            default: return L(normal ? "sb_left_today" : "sb_left_week", max(0, limit - bought))
            }
        }()
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L(normal ? "v13_boxes_normal_reward" : "v13_boxes_premium_reward")).ui(15, .semibold)
                        .foregroundStyle(Color.white.opacity(0.82))
                    Text(L(normal ? "boxes_normal" : "boxes_premium")).ui(26, .extraBold).foregroundStyle(.white)
                        .accessibilityAddTraits(.isHeader)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    NumText(text: L("price_sup", EconomyFormat.sup(boxes.price(kind))), numSize: 38, color: .white, unitSize: 20)
                    Text(sub).ui(15, .semibold).foregroundStyle(Color.white.opacity(0.85)).multilineTextAlignment(.trailing)
                }
                .accessibilityElement(children: .combine)
            }
            GeometryReader { proxy in
                BoxArt(kind: normal ? .free : .premium)
                    .frame(width: min(320, proxy.size.width * 0.82))
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            Spacer().frame(height: 6)
            StagePill(text: L("boxes_buy"), enabled: block == nil, ink: normal ? ShoePalette.stageBlue : ShoePalette.cardViolet,
                      height: 56, action: onAsk)
                .accessibilityIdentifier("boxes-buy-\(normal ? "normal" : "premium")-action")
        }
        .padding(20)
        .background { if normal { BlueStageBackground() } else { BoxShopVioletDots() } }
        .clipShape(RoundedRectangle(cornerRadius: 30))
        .accessibilityIdentifier("boxes-buy-\(normal ? "normal" : "premium")")
    }
}

/// 보라 카드 바탕 — 옅은 점무늬(안드로이드 `violetDots` — 간격 22 · 반지름 2.6 · 흰 13%, 줄마다 반 칸 어긋남)
struct BoxShopVioletDots: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [ShoePalette.cardViolet, ShoePalette.cardVioletDeep]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            let gap: CGFloat = 22
            let r: CGFloat = 2.6
            var y = gap / 2
            var row = 0
            while y < size.height {
                var x = row % 2 == 0 ? gap / 2 : gap
                while x < size.width {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.13)))
                    x += gap
                }
                y += gap
                row += 1
            }
        }
        .accessibilityHidden(true)
    }
}

/// "N SUP 로 살까요?"(안드로이드 `BoxConfirmSheet`) — 확인을 눌러야 보낸다. [buying] 이면 도는 표시 · 닫히지 않음, [retry] 면 같은 번호로 다시
struct BoxConfirmContent: View {
    let boxes: BoxStatus
    let kind: BoxStatus.Kind
    let retry: Bool
    let buying: Bool
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        let normal = kind == .normal
        let price = EconomyFormat.sup(boxes.price(kind))
        VStack(alignment: .leading, spacing: 14) {
            Text(L(normal ? "boxes_confirm_title_normal" : "boxes_confirm_title_premium")).ui(26, .extraBold)
                .foregroundStyle(StepUpColors.label).accessibilityAddTraits(.isHeader)
            BoxArt(kind: normal ? .free : .premium).frame(width: 180).frame(maxWidth: .infinity)
            line(L(normal ? "boxes_buy_today_label" : "boxes_buy_week_label"),
                 L("boxes_of", normal ? boxes.normalBought : boxes.premiumBought, normal ? boxes.normalLimit : boxes.premiumLimit))
            line(L("boxes_balance"), L("price_sup", EconomyFormat.sup(boxes.balance)))
            if retry { RunNotice(title: L("boxes_retry_note"), kind: .warn) }
            Spacer(minLength: 0)
            PrimaryButton(title: retry ? L("boxes_retry") : L("boxes_confirm_buy", price), state: buying ? .loading : .idle, arrow: false,
                          action: onConfirm)
                .accessibilityIdentifier("boxes-confirm")
            Button(action: onCancel) {
                Text(L("common_cancel")).ui(16, .bold).foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.plain)
            .disabled(buying)
            .accessibilityIdentifier("boxes-cancel")
        }
        .padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 12)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    private func line(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).ui(17, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            Spacer(minLength: 8)
            Text(value).ui(19, .bold).foregroundStyle(StepUpColors.label)
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
    }
}

/// 상자 사기 판을 여는 요청 — 메인 카드의 "사기"면 그 상자(확인 창을 바로), 상자 받는 곳 링크면 nil
struct DrawShopRequest: Identifiable {
    let id = UUID()
    let ask: BoxStatus.Kind?
}

/// 판의 머리(안드로이드 `SecondaryHeader` — 높이 64, 곧은 화살표 48 · 제목 20 ExtraBold · 오른쪽)
struct ShopPageHeader<Trailing: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(StepUpColors.label)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("cd_back"))
            Text(title).ui(20, .extraBold).foregroundStyle(StepUpColors.label).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            trailing()
        }
        .frame(minHeight: 64)
    }
}
