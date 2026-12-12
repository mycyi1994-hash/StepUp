import SwiftUI

/// 신발 도감(안드로이드 `SneakerDexContent`) — 머리(← 신발 도감), 파란 카드(모은 모델 N / 70 · 흰 막대), 거르기 칩(전체 · 등급 모은/전체 · 보유 · 미보유),
/// 3칸 격자(가진 모델은 그림 · 이름 — 누르면 그 신발, 없는 모델은 회색 그림자 + "아직 없어요"). 같은 모델을 여럿 가졌으면 레벨이 가장 높은 것.
struct ShoeGuideView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let shoes: [ServerSneaker]
    let name: (ServerSneaker) -> String
    let onOpen: (Int64) -> Void

    @State private var rarityFilter: ShoeRarity?
    @State private var ownedFilter: Bool?

    /// 새 도감 70칸(안드로이드 `ShoeCatalog.models` 차례 — 레어 1101 ~ 1120 · 에픽 1201 ~ 1220 · 레전더리 1301 ~ 1310 · 레드라인 1311 ~ 1320 · 피니시 1321 ~ 1330)
    static let models: [(id: Int, rarity: ShoeRarity)] =
        (1101...1120).map { ($0, .rare) } + (1201...1220).map { ($0, .epic) } + (1301...1310).map { ($0, .legendary) }
        + (1311...1320).map { ($0, .redline) } + (1321...1330).map { ($0, .finish) }

    var body: some View {
        let owned: [Int: ServerSneaker] = Dictionary(grouping: shoes.filter { $0.modelId != nil }, by: { $0.modelId! })
            .mapValues { $0.max { $0.level < $1.level }! }
        let slots = Self.models.filter { m in
            (rarityFilter == nil || m.rarity == rarityFilter) && (ownedFilter == nil || (owned[m.id] != nil) == ownedFilter)
        }
        let ownedCount = Self.models.filter { owned[$0.id] != nil }.count
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { dismiss() } label: {
                    Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(StepUpColors.label)
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel(L("cd_back"))
                Text(L("guide_title")).ui(20, .extraBold).foregroundStyle(StepUpColors.label).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            }
            .frame(minHeight: 64)
            .padding(.horizontal, 8)
            ScrollView {
                VStack(spacing: 14) {
                    progress(ownedCount, Self.models.count)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip(L("guide_filter_all"), "\(ownedCount)/\(Self.models.count)", rarityFilter == nil && ownedFilter == nil) {
                                rarityFilter = nil
                                ownedFilter = nil
                            }
                            ForEach([ShoeRarity.rare, .epic, .legendary, .redline, .finish], id: \.self) { r in
                                let inTier = Self.models.filter { $0.rarity == r }
                                chip(r.title, "\(inTier.filter { owned[$0.id] != nil }.count)/\(inTier.count)", rarityFilter == r) {
                                    rarityFilter = rarityFilter == r ? nil : r
                                }
                            }
                            chip(L("guide_filter_owned"), nil, ownedFilter == true) { ownedFilter = ownedFilter == true ? nil : true }
                            chip(L("guide_filter_missing"), nil, ownedFilter == false) { ownedFilter = ownedFilter == false ? nil : false }
                        }
                    }
                    if slots.isEmpty {
                        Text(L("guide_empty")).ui(15).foregroundStyle(StepUpColors.secondaryLabel).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity).padding(26).v3Card()
                    }
                    ForEach(Array(stride(from: 0, to: slots.count, by: 3)), id: \.self) { start in
                        HStack(spacing: 10) {
                            ForEach(start..<start + 3, id: \.self) { i in
                                if i < slots.count {
                                    cell(slots[i], owned[slots[i].id])
                                } else {
                                    Color.clear.frame(maxWidth: .infinity)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 22)
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    /// 파란 카드(둥근 28, #2453E6 · 옅은 빗금 34 / 14) — 모은 모델(16 SemiBold 88%) · 수 60 + " / 70" 28(75%) · 막대 10
    private func progress(_ owned: Int, _ total: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("sv3a_guide_collected")).ui(16, .semibold).foregroundStyle(Color.white.opacity(0.88))
            Spacer().frame(height: 4)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("\(owned)").font(StepUpFont.number(60)).foregroundStyle(.white)
                Text(" / \(total)").font(StepUpFont.number(28)).foregroundStyle(Color.white.opacity(0.75))
            }
            Spacer().frame(height: 14)
            V3Bar(fraction: Double(owned) / Double(max(1, total)), color: .white, height: 10, track: Color.white.opacity(0.25))
        }
        .padding(.horizontal, 24).padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ShoePalette.stageMid))
                var x = -size.height
                while x < size.width {
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: size.height))
                    p.addLine(to: CGPoint(x: x + size.height * 0.6, y: 0))
                    ctx.stroke(p, with: .color(.white.opacity(0.06)), lineWidth: 14)
                    x += 34
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }

    private func chip(_ label: String, _ count: String?, _ on: Bool, action: @escaping () -> Void) -> some View {
        let dark = scheme == .dark
        let onInk = dark ? ShoePalette.ink : Color.white
        return Button(action: action) {
            HStack(spacing: 6) {
                Text(label).ui(15, on ? .bold : .semibold)
                if let count { Text(count).uiNum(15) }
            }
            .foregroundStyle(on ? onInk : StepUpColors.secondaryLabel)
            .padding(.horizontal, 18).frame(minHeight: 44)
            .background(Capsule().fill(on ? (dark ? Color.white : ShoePalette.ink) : StepUpColors.card))
            .overlay { if !on { Capsule().stroke(dark ? StepUpColors.separator : ShoePalette.chipLine, lineWidth: 1) } }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// 칸 하나(둥근 22, 안 8) — 그림 칸 1.4 : 1(둥근 16, 가진 것만 채움 면) · 이름 15
    @ViewBuilder private func cell(_ model: (id: Int, rarity: ShoeRarity), _ shoe: ServerSneaker?) -> some View {
        let dark = scheme == .dark
        let has = shoe != nil
        let title = shoe.map(name) ?? ShoesStore.modelName(modelId: model.id, faction: "NONE", rarity: model.rarity, variant: 0)
        Button { if let shoe { onOpen(shoe.id) } } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16).fill(has ? StepUpColors.fill : Color.clear)
                    if let image = BundleImage.visible("shoe_\(model.id)") {
                        if has {
                            Image(uiImage: image).resizable().scaledToFit().padding(6)
                        } else {
                            Image(uiImage: image).renderingMode(.template).resizable().scaledToFit().padding(6)
                                .foregroundStyle(dark ? ShoePalette.rgb(0x3A4458) : ShoePalette.rgb(0xD3D6DC))
                        }
                    }
                }
                .aspectRatio(1.4, contentMode: .fit)
                Spacer().frame(height: 8)
                Text(has ? title : L("sv3a_guide_missing")).ui(15, has ? .bold : .semibold)
                    .foregroundStyle(has ? StepUpColors.label : StepUpColors.tertiaryLabel).lineLimit(1)
                    .padding(.horizontal, 4).padding(.vertical, 2)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background {
                if has {
                    Color.clear.v3Card(22)
                } else {
                    RoundedRectangle(cornerRadius: 22).fill(StepUpColors.card.opacity(dark ? 0.5 : 0.6))
                        .overlay(RoundedRectangle(cornerRadius: 22).stroke(dark ? StepUpColors.separator : ShoePalette.cardLine, lineWidth: 1))
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!has)
        .accessibilityLabel([title, has ? model.rarity.title : L("sv3a_guide_missing")].joinedShown())
    }
}
