import SwiftUI
import UIKit

// 안드로이드 신발 탭 3판 · 뽑기 공통 조각을 줄 그대로 옮긴 것(ui/screens/items/ShoeV3Parts.kt · gacha/DrawV3Parts.kt ·
// components/V12ShoeCard.kt · DrawCardBack.kt · RenewalParts.kt SupPill). dp → pt 1 : 1, sp → pt 1 : 1(큰 글씨는 relativeTo 로).
// 색 · 크기 · 굵기를 바꾸면 안드로이드와 함께.

// MARK: - 글자(안드로이드 Material Text 기본 = bodyLarge: Paperlogy, 자간 −0.025em, 줄 높이 22/16)

extension View {
    /// 안드로이드 `Text(fontSize = size.sp, fontWeight = …)` — 자간 −0.025em(바탕 글 단계), 줄 높이 배수 [line]
    func ui(_ size: CGFloat, _ weight: StepUpFont.Weight = .regular, tracking: CGFloat = -0.025, line: CGFloat = 1.375) -> some View {
        font(StepUpFont.sans(size, weight))
            .tracking(tracking * size)
            .lineSpacing(max(0, (line - 1.2) * size))
    }

    /// 안드로이드 `fontFamily = StepUpNumbers` — 숫자 글꼴(자간 −0.025em 그대로)
    func uiNum(_ size: CGFloat, tracking: CGFloat = -0.025) -> some View {
        font(StepUpFont.number(size)).tracking(tracking * size)
    }
}

/// 숫자만 숫자 글꼴 · 나머지는 한글 글꼴(안드로이드 `numberText` — "13회" · "29 분" 그대로 읽힌다)
enum ShoeText {
    static func isNumberChar(_ chars: [Character], _ i: Int) -> Bool {
        let c = chars[i]
        if c.isNumber { return true }
        let prev = i > 0 && chars[i - 1].isNumber
        let next = i + 1 < chars.count && chars[i + 1].isNumber
        switch c {
        case ",", ".": return prev && next
        case "+", "-", "−": return next
        default: return false
        }
    }

    /// 안드로이드 `numberText(text, numSize, unitSize)` — 숫자 Bold(파일 하나) · 나머지 Paperlogy Bold −0.02em
    static func number(_ text: String, _ numSize: CGFloat, _ unitSize: CGFloat, unitColor: Color? = nil) -> AttributedString {
        let chars = Array(text)
        var out = AttributedString()
        var i = 0
        while i < chars.count {
            let num = isNumberChar(chars, i)
            var j = i
            while j < chars.count && isNumberChar(chars, j) == num { j += 1 }
            var part = AttributedString(String(chars[i..<j]))
            if num {
                part.font = StepUpFont.number(numSize)
            } else {
                part.font = StepUpFont.sans(unitSize, .bold)
                part.kern = -0.02 * unitSize
                if let unitColor { part.foregroundColor = unitColor }
            }
            out += part
            i = j
        }
        return out
    }

    /// 안드로이드 `numberWithUnit` — 숫자 SemiBold(숫자 글꼴) + 작은 단위(한글 글꼴 SemiBold, 크기 × [unitScale]), "%" 는 붙여서
    static func withUnit(_ number: String, _ unit: String?, _ size: CGFloat, unitScale: CGFloat = 0.6) -> AttributedString {
        var out = AttributedString(number)
        out.font = StepUpFont.number(size)
        if let unit, !unit.isEmpty {
            var u = AttributedString(unit == "%" ? unit : " " + unit)
            u.font = StepUpFont.sans(size * unitScale, .semibold)
            out += u
        }
        return out
    }
}

/// 안드로이드 `NumText` — 한 줄 · 줄 높이 숫자 × 1.08
struct NumText: View {
    let text: String
    let numSize: CGFloat
    let color: Color
    var unitSize: CGFloat?
    var unitColor: Color?

    var body: some View {
        Text(ShoeText.number(text, numSize, unitSize ?? numSize * 0.5, unitColor: unitColor))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }
}

// MARK: - 색

enum ShoePalette {
    static func rgb(_ hex: UInt32, _ alpha: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }

    // ShoeV3Parts
    static let stageLight = rgb(0x5C8CFF)
    static let stageMid = rgb(0x2453E6)
    static let stageDeep = rgb(0x1A3BB0)
    static let efficiency = rgb(0x2453E6)
    static let comfort = rgb(0x7B5CFF)
    static let durability = rgb(0x16B27F)
    static let low = rgb(0xFF7A1A)
    static let luck = rgb(0xE39B1D)
    // DrawV3Parts
    static let stageBlueTop = rgb(0x3A6BF6)
    static let stageBlue = rgb(0x2453E6)
    static let resultNavy = rgb(0x1C2A8F)
    static let resultNavyDeep = rgb(0x0F1660)
    static let cardViolet = rgb(0x7B5CFF)
    static let cardVioletDeep = rgb(0x6747F0)
    /// 밝은 테마 카드 선(v3Card)
    static let cardLine = rgb(0xE6E9F0)
    static let chipLine = rgb(0xE1E5EC)
    static let ink = rgb(0x0E1424)
    static let silver = rgb(0xA7AFBC)
}

extension ShoeRarity {
    /// 등급 색(안드로이드 `tierColor` · `gradeColor` — 같은 값)
    var tierColor: Color {
        switch self {
        case .common: return ShoePalette.rgb(0x8A94A6)
        case .rare: return ShoePalette.rgb(0x2453E6)
        case .epic: return ShoePalette.rgb(0x7B5CFF)
        case .legendary: return ShoePalette.rgb(0xE39B1D)
        case .redline: return ShoePalette.rgb(0xE5484D)
        case .finish: return ShoePalette.rgb(0x0E1424)
        }
    }

    /// 등급 카드 바탕(안드로이드 `gradeTint`)
    var gradeTint: Color {
        switch self {
        case .common: return .white
        case .rare: return ShoePalette.rgb(0xE7EEFF)
        case .epic: return ShoePalette.rgb(0xEFEAFF)
        case .legendary: return ShoePalette.rgb(0xFFF3DC)
        case .redline: return ShoePalette.rgb(0xFFEAEA)
        case .finish: return ShoePalette.rgb(0xE6F4F1)
        }
    }

    /// 신발 그림 뒤 옅은 바탕(안드로이드 `tierWash`)
    func wash(dark: Bool) -> Color {
        if self == .common || self == .finish { return StepUpColors.fill }
        return tierColor.opacity(dark ? 0.22 : 0.10)
    }

    /// V12 카드 테(안드로이드 `v12TierRim` — 은색과 등급 색 55%)
    var v12Rim: Color {
        if self == .common { return ShoePalette.silver }
        let a = UIColor(ShoePalette.silver)
        let b = UIColor(tierColor)
        var (r1, g1, b1, r2, g2, b2): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0, 0, 0)
        a.getRed(&r1, green: &g1, blue: &b1, alpha: nil)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: nil)
        return Color(red: r1 + (r2 - r1) * 0.55, green: g1 + (g2 - g1) * 0.55, blue: b1 + (b2 - b1) * 0.55)
    }
}

// MARK: - 능력치(안드로이드 `shoeStatsV3` · `statBars`)

/// 등급 꼭대기(서버 `shoe_rules_v4` grades 의 efficiency · comfort 끝) — 못 읽었으면 안드로이드 `ShoeRules.FALLBACK` 과 같은 값
enum ShoeGradeTops {
    static let fallback: [String: (efficiencyHi: Int, comfortHi: Int)] = [
        "COMMON": (8000, 4444), "RARE": (17000, 4815), "EPIC": (30500, 5139),
        "LEGENDARY": (50750, 5425), "REDLINE": (81125, 5679), "FINISH": (126688, 5906),
    ]
}

enum V3StatKind: String { case efficiency, comfort, durability, luck }

enum V3Value: Equatable {
    case number(String, unit: String?)
    case words(String)
}

struct V3Stat: Identifiable {
    let kind: V3StatKind
    let label: String
    let value: V3Value
    let fraction: Double
    let color: Color
    var hot = false
    var id: String { kind.rawValue }
}

extension ServerSneaker {
    var efficiencyIndexExact: Double { 100 + Double(efficiencyBps) / 100 }
    var comfortIndexExact: Double { 100 / (1 - Double(min(max(comfortBps, 0), 9999)) / 10_000) }
    var durabilityFraction: Double {
        durabilityMax > 0 ? min(1, max(0, Double(durabilityNow) / Double(durabilityMax))) : min(1, max(0, durabilityPct / 100))
    }
    /// 다 닳았다(남은 비율 0 — 안드로이드 `durabilityWornOut`)
    var wornOut: Bool { durabilityMax > 0 ? durabilityNow <= 0 : durabilityPct <= 0 }
    /// 수리할 곳이 있다(안드로이드 `repairable`)
    var repairable: Bool { durabilityMax > 0 && durabilityNow < durabilityMax }
    /// 수리를 앞에 내세울 때(안드로이드 `repairUrgent` — 다 닳음 · 남은 분이 10분 · 가득의 절반 아래)
    var repairUrgent: Bool {
        if wornOut { return true }
        guard durabilityMax > 0, durabilityNow < durabilityMax else { return false }
        return minutesLeft < min(10, minutesFull / 2)
    }
}

enum ShoeStats {
    /// 효율 · 착화감 · 내구도(분) · 행운(5판만)
    static func v3(_ shoe: ServerSneaker, tops: [String: (efficiencyHi: Int, comfortHi: Int)], v5: StatV5Snapshot.Shoe?) -> [V3Stat] {
        let top = tops[shoe.rarity.rawValue] ?? ShoeGradeTops.fallback[shoe.rarity.rawValue] ?? (8000, 4444)
        let effEnd = 100 + Double(top.efficiencyHi) / 100
        let cmfEnd = 100 / (1 - Double(min(top.comfortHi, 9999)) / 10_000)
        var out: [V3Stat] = []
        let eff = shoe.efficiencyIndexExact
        out.append(V3Stat(kind: .efficiency, label: L("my_shoes_stat_efficiency"), value: .number(EconomyFormat.whole(Int(eff.rounded())), unit: nil),
                          fraction: min(1, max(0, eff / effEnd)), color: ShoePalette.efficiency))
        let cmf = shoe.comfortIndexExact
        let comfortValue: V3Value = v5.map { .number("+" + String(format: "%.1f", $0.comfortPct), unit: "%") }
            ?? .number(EconomyFormat.whole(Int(cmf.rounded())), unit: nil)
        out.append(V3Stat(kind: .comfort, label: L("sdv_stat_comfort"), value: comfortValue,
                          fraction: min(1, max(0, cmf / cmfEnd)), color: ShoePalette.comfort))
        let durValue: V3Value
        if v5?.damaged == true {
            durValue = .words(L("v5_damaged"))
        } else if shoe.wornOut {
            durValue = .words(L("v13_shoe_worn"))
        } else if shoe.durabilityMax > 0 {
            durValue = .number("\(shoe.minutesLeft)", unit: L("v4s_unit_min"))
        } else {
            durValue = .number("\(shoe.durabilityPercent)", unit: "%")
        }
        let hot = shoe.repairUrgent || shoe.wornOut || v5?.damaged == true
        out.append(V3Stat(kind: .durability, label: L("sdv_stat_durability"), value: durValue, fraction: shoe.durabilityFraction,
                          color: hot || shoe.durabilityPercent < 30 ? ShoePalette.low : ShoePalette.durability, hot: hot))
        if let v5 {
            out.append(V3Stat(kind: .luck, label: L("v5_stat_luck"), value: .number(String(format: "%.0f", v5.luck), unit: nil),
                              fraction: min(1, max(0, v5.luck / 100)), color: ShoePalette.luck))
        }
        return out
    }
}

/// 숫자 + 단위 글 — 숫자가 아닌 값(닳음 · 손상)은 한글 글꼴 Bold 0.72 배(안드로이드 `StatValueText`)
struct StatValueText: View {
    let value: V3Value
    let size: CGFloat
    let color: Color

    var body: some View {
        switch value {
        case .number(let n, let unit):
            Text(ShoeText.withUnit(n, unit, size)).foregroundStyle(color).lineLimit(1)
        case .words(let w):
            Text(w).ui(size * 0.72, .bold).foregroundStyle(color).lineLimit(1)
        }
    }
}

// MARK: - 조각

/// 가는 막대(안드로이드 `V3Bar`)
struct V3Bar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 6
    var track: Color = StepUpColors.fill

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                let f = min(1, max(0, fraction))
                if f > 0 { Capsule().fill(color).frame(width: proxy.size.width * f) }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// 등급 칩(안드로이드 `TierChip`) — [onStage] 면 흰 바탕 · 등급 색 글자(일반은 #6B7487)
struct TierChip: View {
    @Environment(\.colorScheme) private var scheme
    let rarity: ShoeRarity
    var onStage = false
    var small = false

    var body: some View {
        let ink = onStage ? (rarity == .common ? ShoePalette.rgb(0x6B7487) : rarity.tierColor) : Color.white
        Text(rarity.title)
            .ui(small ? 12 : 14, .bold)
            .foregroundStyle(ink)
            .lineLimit(1)
            .padding(.horizontal, small ? 10 : 12)
            .padding(.vertical, small ? 3 : 4)
            .background(Capsule().fill(onStage ? Color.white : rarity.tierColor))
            .overlay {
                if !onStage && rarity == .finish && scheme == .dark { Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1) }
            }
    }
}

/// 등급 칩(뽑기 — 안드로이드 `GradeChip`)
struct GradeChip: View {
    let rarity: ShoeRarity
    var inverted = false
    var big = false

    var body: some View {
        Text(rarity.title)
            .font(StepUpFont.sans(big ? 17 : 14, .bold))
            .tracking(-0.02 * (big ? 17 : 14))
            .foregroundStyle(inverted ? rarity.tierColor : .white)
            .lineLimit(1)
            .padding(.horizontal, big ? 18 : 12)
            .padding(.vertical, big ? 7 : 4)
            .background(Capsule().fill(inverted ? Color.white : rarity.tierColor))
    }
}

/// "Lv.3"(숫자 글꼴 하나 — 안드로이드 `LevelText`)
struct LevelText: View {
    let level: Int
    let color: Color
    var size: CGFloat = 17

    var body: some View {
        Text("Lv.\(level)").uiNum(size).foregroundStyle(color).lineLimit(1)
    }
}

/// 흰 카드 둘레(안드로이드 `v3Card` — 밝은 테마는 #E6E9F0 1pt, 어두운 테마는 면만)
struct V3Card: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius).fill(StepUpColors.card))
            .overlay {
                if scheme != .dark { RoundedRectangle(cornerRadius: radius).stroke(ShoePalette.cardLine, lineWidth: 1) }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}

extension View {
    func v3Card(_ radius: CGFloat = 20) -> some View { modifier(V3Card(radius: radius)) }
}

/// 파란 무대 바탕(안드로이드 `Modifier.shoeStage`) — 둥근 빛(밝은 → 가운데 → 짙은 파랑, 반지름 = 긴 변 × 0.85), [ring] 자리에 납작한 고리
struct ShoeStageBackground: View {
    var lightAt = UnitPoint(x: 0.42, y: 0.46)
    var ring: UnitPoint?
    var ringWidth: CGFloat = 0.37

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let center = CGPoint(x: w * lightAt.x, y: h * lightAt.y)
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(stops: [.init(color: ShoePalette.stageLight, location: 0), .init(color: ShoePalette.stageMid, location: 0.5),
                                 .init(color: ShoePalette.stageDeep, location: 1)]),
                center: center, startRadius: 0, endRadius: max(w, h) * 0.85))
            if let ring {
                let c = CGPoint(x: w * ring.x, y: h * ring.y)
                let rx = w * ringWidth
                let ry = rx * 0.16
                let oval = Path(ellipseIn: CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2))
                ctx.fill(oval, with: .color(.white.opacity(0.07)))
                ctx.stroke(oval, with: .color(.white.opacity(0.45)), lineWidth: 1.5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 뽑기 파란 무대(안드로이드 `blueStage`) — 위 밝은 파랑 → 파랑, 비스듬한 흰 빗금(간격 34 · 굵기 16 · 7%)
struct BlueStageBackground: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [ShoePalette.stageBlueTop, ShoePalette.stageBlue]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            var x = -size.height
            while x < size.width + size.height {
                var p = Path()
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x + size.height, y: 0))
                ctx.stroke(p, with: .color(.white.opacity(0.07)), lineWidth: 16)
                x += 34
            }
        }
        .accessibilityHidden(true)
    }
}

/// 무대 아래 고리(안드로이드 `stageRing`) — 가운데 y 비율 · 폭 비율 · 높이(pt, nil 이면 높이 × 0.09)
struct StageRing: View {
    var alpha: Double = 0.45
    var centerY: CGFloat = 0.84
    var width: CGFloat = 0.42
    var height: CGFloat?

    var body: some View {
        Canvas { ctx, size in
            let rx = size.width * width
            let ry = height ?? size.height * 0.09
            let c = CGPoint(x: size.width / 2, y: size.height * centerY)
            let oval = Path(ellipseIn: CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2))
            ctx.fill(oval, with: .color(.white.opacity(0.06)))
            ctx.stroke(oval, with: .color(.white.opacity(alpha)), lineWidth: 1.5)
        }
        .accessibilityHidden(true)
    }
}

/// 파란 무대 위 알약 버튼(안드로이드 `StagePill`) — [glass] 면 흰 18% · 흰 글자, 아니면 흰 면 · [ink] 글자
struct StagePill: View {
    let text: String
    var glass = false
    var enabled = true
    var ink: Color = ShoePalette.stageBlue
    var busy = false
    /// 높이(안드로이드 `StagePill` heightIn(min = 54) — 무대 안에서 남는 높이를 먹지 않게 고정)
    var height: CGFloat = 54
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Capsule().fill(glass ? Color.white.opacity(0.18) : (enabled ? Color.white : Color.white.opacity(0.55)))
                if busy {
                    ProgressView().tint(ink)
                } else {
                    Text(text)
                        .font(StepUpFont.sans(17, .extraBold))
                        .tracking(-0.03 * 17)
                        .foregroundStyle(glass ? Color.white : (enabled ? ink : ink.opacity(0.6)))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 16)
                }
            }
            .frame(height: height)
        }
        .buttonStyle(PressScale())
        .disabled(!enabled || busy)
    }
}

/// 흰 카드 묶음(안드로이드 `WhiteCard` — 둥근 22, 선 rim)
struct WhiteCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0, content: content)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(StepUpColors.rim, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 22))
    }
}

/// 흰 카드 줄 사이 선(안드로이드 `CardDivider` — 좌우 16)
struct CardDivider: View {
    var body: some View {
        Rectangle().fill(StepUpColors.separator).frame(height: 1).padding(.horizontal, 16)
    }
}

/// 흰 카드 줄(안드로이드 `MenuRow`) — 옅은 파란 칸 아이콘 42 · 이름 17 · 꺾쇠
struct MenuRow: View {
    @Environment(\.colorScheme) private var scheme
    let systemImage: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Image(systemName: systemImage)
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(StepUpColors.accentText)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 14).fill(StepUpColors.primary.opacity(scheme == .dark ? 0.22 : 0.09)))
                Spacer().frame(width: 14)
                Text(title)
                    .font(StepUpFont.sans(17, .bold))
                    .tracking(-0.03 * 17)
                    .foregroundStyle(StepUpColors.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(StepUpColors.tertiaryLabel)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 무대 안 두 칸 탭(안드로이드 `StageTabs`) — 흰 16% 판 위 흰 칸
struct StageTabs: View {
    let labels: [String]
    let selected: Int
    let onSelect: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(labels.enumerated()), id: \.offset) { pair in
                let on = pair.offset == selected
                Button { onSelect(pair.offset) } label: {
                    Text(pair.element)
                        .font(StepUpFont.sans(16, on ? .extraBold : .bold))
                        .foregroundStyle(on ? ShoePalette.stageBlue : Color.white.opacity(0.82))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: 12).fill(on ? Color.white : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.16)))
    }
}

/// 위 글자 탭(안드로이드 `StepUpTabs` — 높이 34, 카드 면 + 선, 고른 칸은 진한 판)
struct StepUpTabs: View {
    let items: [String]
    let selected: Int
    let onSelect: (Int) -> Void
    var height: CGFloat = 34

    var body: some View {
        GeometryReader { proxy in
            let w = (proxy.size.width - 6) / CGFloat(max(1, items.count))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 9)
                    .fill(StepUpColors.segmentThumb)
                    .frame(width: w, height: height - 6)
                    .offset(x: 3 + w * CGFloat(selected))
                    .animation(.spring(response: 0.35, dampingFraction: 0.8), value: selected)
                HStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { pair in
                        let on = pair.offset == selected
                        Button {
                            if !on {
                                FeedbackCue.select.play()
                                onSelect(pair.offset)
                            }
                        } label: {
                            Text(pair.element)
                                .font(StepUpFont.sans(14, on ? .bold : .semibold))
                                .tracking(-0.04 * 14)
                                .foregroundStyle(on ? StepUpColors.segmentOn : StepUpColors.secondaryLabel)
                                .lineLimit(1)
                                .frame(width: w, height: height - 6)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 3)
            }
            .frame(width: proxy.size.width, height: height)
        }
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: 11).fill(StepUpColors.card))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(StepUpColors.rim, lineWidth: StepUpMetrics.rimWidth))
    }
}

/// 머리 줄(안드로이드 `MainHeader` — 높이 52, 왼쪽 워드마크 115 × 20, 오른쪽 SUP 알약). 신발 탭은 종이 없다
struct ShellHeader: View {
    let balance: Double?
    /// 알림 종(아이템 · 뽑기 머리 — 신발 탭은 없다). 캡처는 [bellUnread] 로 수를 넣는다
    var bell = false
    var bellUnread: Int?

    var body: some View {
        HStack(spacing: 0) {
            Image("Wordmark")
                .resizable()
                .scaledToFit()
                .frame(width: 115, height: 20, alignment: .leading)
                .accessibilityLabel("STEPUP")
            Spacer()
            SupPill(balance: balance)
            // 종이 없는 탭(신발)도 종 자리를 비워 둔다 — SUP 알약이 탭마다 같은 자리(안드로이드 2026-12-09)
            if bell { HeaderBell(unread: bellUnread) } else { Color.clear.frame(width: 48, height: 48) }
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .frame(minHeight: 52)
    }
}

/// SUP 알약(안드로이드 `SupPill` — 높이 36, 회색 면, 동전 20 · "N SUP" 14 SemiBold). 모르면 "—"
struct SupPill: View {
    let balance: Double?

    var body: some View {
        let amount = balance.map { EconomyFormat.supDown($0) } ?? "—"
        // 긴 잔액은 글자만 줄인다(알약 폭은 그대로 — 안드로이드 2026-12-09)
        let size: CGFloat = amount.count > 9 ? 12 : 14
        HStack(spacing: 5) {
            SupMark().frame(width: 20, height: 20)
            Text("\(amount) SUP")
                .font(StepUpFont.sans(size, .semibold))
                .tracking(-0.03 * size)
                .foregroundStyle(StepUpColors.label)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.leading, 9)
        .padding(.trailing, 13)
        .frame(maxWidth: .infinity, minHeight: 36)
        .background(Capsule().fill(StepUpColors.fill))
        .frame(minHeight: 48)
        // 폭은 늘 같다 — 숫자 길이에 따라 알약이 늘고 줄며 자리가 움직이던 것(사용자 "SUP 위치 하나로 딱 고정")
        .frame(width: Self.width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("cd_sup_balance", amount))
        .accessibilityIdentifier("sup-balance")
    }

    /// "12,345.67 SUP" 가 들어가는 고정 폭(안드로이드 `SupPillWidth`)
    static let width: CGFloat = 148
}

/// SUP 동전 — 흰 테두리 파란 원 안의 S(안드로이드 `SupMark`)
struct SupMark: View {
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [ShoePalette.rgb(0xEAF3FF), ShoePalette.rgb(0x9EC4FF)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(LinearGradient(colors: [ShoePalette.rgb(0x2F7BFF), ShoePalette.rgb(0x0A49DA)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .padding(2.5)
            Text("S").font(StepUpFont.sans(14, .black)).italic().foregroundStyle(.white)
        }
        .accessibilityHidden(true)
    }
}

extension EconomyFormat {
    /// 안드로이드 `formatSupDown(balance, 2)` — 소수 둘째 자리 아래는 버리고 두 자리로
    static func supDown(_ value: Double) -> String {
        let down = (value * 100).rounded(.down) / 100
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: down)) ?? String(format: "%.2f", down)
    }
}

/// 상자 그림(안드로이드 `BoxArt` — 943 : 501)
struct BoxArt: View {
    let kind: DrawKind
    var gray = false

    var body: some View {
        Group {
            if let image = BundleImage.named(kind == .premium ? "draw_box_closed_premium" : "draw_box_closed_free") {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
        .aspectRatio(943 / 501, contentMode: .fit)
        .saturation(gray ? 0 : 1)
        .opacity(gray ? 0.75 : 1)
    }
}

// MARK: - V12 카드 · 뒷면(뽑는 중 격자)

/// 레벨 동전(안드로이드 `LevelMark`)
struct LevelMark: View {
    let level: Int
    let size: CGFloat

    var body: some View {
        Text("\(level)")
            .font(StepUpFont.sans(size * 0.42, .extraBold))
            .foregroundStyle(ShoePalette.rgb(0x1B2433))
            .frame(width: size, height: size)
            .background(Circle().fill(LinearGradient(colors: [ShoePalette.rgb(0xF2F5FA), ShoePalette.rgb(0xA9B4C6), ShoePalette.rgb(0xE4E9F1)],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1))
    }
}

/// V12 신발 카드(안드로이드 `V12ShoeCard` — 비율 0.72, 남색 · 가운데 빛 · 등급 테). [mini] 면 등급 칩 · 그림 · 레벨 동전만
struct V12ShoeCard: View {
    let shoe: ServerSneaker
    let name: String
    var mini = false
    /// 작은 카드의 등급 · Lv 글(안드로이드 `miniLabels` — 강화 머리는 그림만)
    var miniLabels = true

    static let ratio: CGFloat = 0.72

    var body: some View {
        let radius: CGFloat = mini ? 12 : 22
        let rim = shoe.rarity.v12Rim
        ZStack {
            RoundedRectangle(cornerRadius: radius)
                .fill(LinearGradient(colors: [ShoePalette.rgb(0x13285A), ShoePalette.rgb(0x0A1633)], startPoint: .top, endPoint: .bottom))
            GeometryReader { proxy in
                RadialGradient(colors: [ShoePalette.rgb(0x3A6BD8, 85.0 / 255), .clear],
                               center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: proxy.size.width * 0.7)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius))
            if mini {
                ShoeImage(shoe).frame(maxWidth: .infinity).aspectRatio(1.45, contentMode: .fit).padding(.horizontal, 4)
                if miniLabels { VStack {
                    HStack {
                        Text(shoe.rarity.title)
                            .font(StepUpFont.sans(9, .bold))
                            .foregroundStyle(ShoePalette.rgb(0x1B2433))
                            .padding(.horizontal, 4).padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.82)))
                        Spacer()
                    }
                    Spacer()
                    HStack {
                        Spacer()
                        LevelMark(level: shoe.level, size: 18)
                    }
                }
                .padding(6) }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(shoe.rarity.title)
                            .font(StepUpFont.sans(13, .bold))
                            .foregroundStyle(ShoePalette.rgb(0x1B2433))
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.82)))
                        Spacer()
                        Text(String(format: "No. %04lld", shoe.serialNumber))
                            .font(StepUpFont.sans(14, .semibold))
                            .foregroundStyle(Color.white.opacity(0.78))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    Spacer(minLength: 0)
                    ShoeImage(shoe).frame(maxWidth: .infinity).aspectRatio(1.45, contentMode: .fit).padding(.horizontal, 10)
                    Spacer(minLength: 0)
                    Text(name)
                        .font(StepUpFont.sans(24, .extraBold))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 16)
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: radius).stroke(rim, lineWidth: mini ? 2 : 3))
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .padding(mini ? 0 : 5)
        .overlay {
            if !mini { RoundedRectangle(cornerRadius: 26).stroke(rim.opacity(0.28), lineWidth: 6) }
        }
        .aspectRatio(Self.ratio, contentMode: .fit)
    }
}

/// 뽑기 카드 뒷면(안드로이드 `DrawCardBack` — 남색 사선 · 가운데 흰 워드마크, 상급 금 테 · 무료 파란 테)
struct DrawCardBack: View {
    let premium: Bool
    let big: Bool

    var body: some View {
        let radius: CGFloat = big ? 18 : 10
        ZStack {
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                    Gradient(colors: [ShoePalette.rgb(0x1B2C5C), ShoePalette.rgb(0x101A3A)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                let step = size.width / 6
                var x = -size.height
                while x < size.width {
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: size.height))
                    p.addLine(to: CGPoint(x: x + size.height, y: 0))
                    ctx.stroke(p, with: .color(.white.opacity(0.05)), lineWidth: step / 2.4)
                    x += step
                }
            }
            if let logo = BundleImage.named("logo_wordmark_white", ext: "png") {
                Image(uiImage: logo).resizable().scaledToFit().frame(maxWidth: .infinity).padding(.horizontal, 0).scaleEffect(0.66)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .overlay(RoundedRectangle(cornerRadius: radius).stroke(premium ? ShoePalette.rgb(0xE7B53C) : ShoePalette.rgb(0x5B8BFF), lineWidth: big ? 3 : 1.5))
        .aspectRatio(V12ShoeCard.ratio, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// 0 → 1 로 돌며 반을 넘으면 앞면(안드로이드 batch `FlipCard`)
struct TurnCard<Front: View, Back: View>: View {
    let turn: Double
    @ViewBuilder let back: () -> Back
    @ViewBuilder let front: () -> Front

    var body: some View {
        let showFront = turn >= 0.5
        let angle = showFront ? (1 - turn) * -180 : turn * 180
        ZStack {
            if showFront { front() } else { back() }
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
    }
}

// MARK: - 빵빠레(안드로이드 `DrawFanfare` — 등급 빛 · 도는 줄기 · 가운데 빛. 꽃가루 · 별은 남은 차이)

struct DrawFanfare: View {
    let rarity: ShoeRarity
    var centerY: CGFloat = 0.45
    var animate = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 꽃가루가 처음 터진 때 — 새 결과(뷰가 새로 나타나면)마다 다시
    @State private var born = Date()

    /// 등급마다의 세기(안드로이드 `fanfareOf`) — 줄기 수 · 밝기 · 꽃가루 수 · 터지는 시간 · 빛 · 색 · 별 · 한 바퀴(초)
    struct Spec {
        let rays: Int
        let rayAlpha: Double
        let confetti: Int
        let burstMs: Double
        let glow: Color
        let colors: [Color]
        let stars: Int
        let spin: Double
    }

    static func spec(_ rarity: ShoeRarity) -> Spec {
        let c: (UInt32) -> Color = { ShoePalette.rgb($0) }
        switch rarity {
        case .common: return Spec(rays: 14, rayAlpha: 0.07, confetti: 30, burstMs: 1_500, glow: c(0x6F86E8),
                                  colors: [c(0xFFFFFF), c(0x9CC4FF), c(0xFFE27A)], stars: 0, spin: 60)
        case .rare: return Spec(rays: 18, rayAlpha: 0.10, confetti: 54, burstMs: 1_900, glow: c(0x4F7BFF),
                                colors: [c(0xFFFFFF), c(0x5FA8FF), c(0x7BE3FF), c(0xFFD45A)], stars: 0, spin: 50)
        case .epic: return Spec(rays: 22, rayAlpha: 0.13, confetti: 80, burstMs: 2_500, glow: c(0x9B7BFF),
                                colors: [c(0xFFFFFF), c(0xB79BFF), c(0xFF7AC8), c(0x7BE3FF), c(0xFFD45A)], stars: 6, spin: 40)
        case .legendary: return Spec(rays: 26, rayAlpha: 0.16, confetti: 110, burstMs: 3_100, glow: c(0xFFB238),
                                     colors: [c(0xFFFFFF), c(0xFFD45A), c(0xFF9F2E), c(0xFF7AC8), c(0x7BE3FF)], stars: 12, spin: 32)
        case .redline: return Spec(rays: 28, rayAlpha: 0.17, confetti: 120, burstMs: 3_300, glow: c(0xFF5A5F),
                                   colors: [c(0xFFFFFF), c(0xFF5A5F), c(0xFFD45A), c(0xFF9F2E), c(0xB79BFF)], stars: 14, spin: 28)
        case .finish: return Spec(rays: 32, rayAlpha: 0.18, confetti: 140, burstMs: 3_700, glow: c(0x6FFFE0),
                                  colors: [c(0xFFFFFF), c(0xFF5A5F), c(0xFFD45A), c(0x6FFFA0), c(0x5FA8FF), c(0xB79BFF)], stars: 18, spin: 24)
        }
    }

    /// 꽃가루가 멈춰 보이는 자리(동작 줄이기 · 캡처) — 막 퍼진 뒤
    static let frozenAt = 0.38

    private struct Piece {
        let dx: Double, dy: Double, speed: Double, w: Double, h: Double, spin0: Double, spinRate: Double, color: Color, round: Bool, delay: Double
    }

    private struct Star { let x: Double, y: Double, r: Double, phase: Double }

    /// 늘 같은 차례의 수(씨앗마다) — 꽃가루 · 별 자리가 화면마다 바뀌지 않게
    private struct Seeded {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(1 << 53)
        }
    }

    private static func pieces(_ rarity: ShoeRarity, _ f: Spec) -> [Piece] {
        var r = Seeded(state: UInt64(7_919 + rarity.order * 101))
        return (0..<f.confetti).map { i in
            let angle = r.next() < 0.7 ? Double.pi + r.next() * .pi : r.next() * .pi
            let speed = 0.35 + r.next() * 0.55
            let w = 5 + r.next() * 6, h = 2.5 + r.next() * 3
            let spin0 = r.next() * 360, spinRate = (r.next() - 0.5) * 1_440
            let round = r.next() < 0.25
            let delay = i % 3 == 0 ? r.next() * 0.18 : 0
            return Piece(dx: cos(angle), dy: sin(angle), speed: speed, w: w, h: h, spin0: spin0, spinRate: spinRate,
                         color: f.colors[i % f.colors.count], round: round, delay: delay)
        }
    }

    private static func stars(_ rarity: ShoeRarity, _ n: Int) -> [Star] {
        var r = Seeded(state: UInt64(4_243 + rarity.order * 17))
        return (0..<n).map { _ in Star(x: r.next(), y: 0.08 + r.next() * 0.7, r: 3 + r.next() * 4, phase: r.next()) }
    }

    var body: some View {
        let moving = animate && !reduceMotion && !AccountPrefs.reducedMotion
        let f = Self.spec(rarity)
        let pieces = Self.pieces(rarity, f)
        let stars = Self.stars(rarity, f.stars)
        TimelineView(.animation(paused: !moving)) { timeline in
            let t = moving ? timeline.date.timeIntervalSinceReferenceDate : 0
            let burst: Double = moving ? min(1, timeline.date.timeIntervalSince(born) * 1000 / f.burstMs) : Self.frozenAt
            let twinkle: Double = moving ? (t.truncatingRemainder(dividingBy: 2.2)) / 2.2 : 0.3
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height * centerY)
                let maxDim = max(size.width, size.height)
                let minDim = min(size.width, size.height)
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                    Gradient(colors: [mix(ShoePalette.rgb(0x3A4FC8), f.glow, 0.45), ShoePalette.resultNavy, ShoePalette.resultNavyDeep]),
                    center: center, startRadius: 0, endRadius: maxDim * 0.78))
                let spin = (t.truncatingRemainder(dividingBy: f.spin) / f.spin) * 2 * .pi
                let reach = maxDim * 1.2
                var rays = Path()
                for i in 0..<f.rays {
                    let a0 = Double(i) * 2 * .pi / Double(f.rays) + spin
                    let a1 = a0 + .pi / Double(f.rays)
                    rays.move(to: center)
                    rays.addLine(to: CGPoint(x: center.x + reach * cos(a0), y: center.y + reach * sin(a0)))
                    rays.addLine(to: CGPoint(x: center.x + reach * cos(a1), y: center.y + reach * sin(a1)))
                    rays.closeSubpath()
                }
                // 가운데서 밝고 가장자리로 갈수록 사라진다
                ctx.fill(rays, with: .radialGradient(
                    Gradient(colors: [.white.opacity(f.rayAlpha * 1.6), .white.opacity(f.rayAlpha * 0.55), .clear]),
                    center: center, startRadius: 0, endRadius: maxDim * 0.5))
                let pulse = moving ? 0.93 + 0.07 * sin(t * .pi / 1.4) : 1
                let r = minDim * 0.62
                ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)), with: .radialGradient(
                    Gradient(colors: [f.glow.opacity(0.55 * pulse), f.glow.opacity(0.18 * pulse), .clear]),
                    center: center, startRadius: 0, endRadius: r))
                // 처음 번쩍임
                let flash = min(1, max(0, 1 - burst / 0.18))
                if flash > 0 {
                    let fr = maxDim * 0.7
                    ctx.fill(Path(ellipseIn: CGRect(x: center.x - fr, y: center.y - fr, width: fr * 2, height: fr * 2)), with: .radialGradient(
                        Gradient(colors: [.white.opacity(0.75 * flash), .clear]), center: center, startRadius: 0, endRadius: fr))
                }
                // 반짝이는 별(에픽부터)
                for star in stars { Self.drawStar(&ctx, star, size: size, twinkle: twinkle) }
                // 가운데에서 터지는 꽃가루
                if burst < 1 {
                    for p in pieces { Self.drawPiece(&ctx, p, center: center, size: size, burst: burst) }
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private static func drawStar(_ ctx: inout GraphicsContext, _ s: Star, size: CGSize, twinkle: Double) {
        let v: Double = (twinkle + s.phase).truncatingRemainder(dividingBy: 1)
        let a: Double = min(1, max(0, 1 - abs(v * 2 - 1)))
        guard a > 0.05 else { return }
        let cx: CGFloat = CGFloat(s.x) * size.width
        let cy: CGFloat = CGFloat(s.y) * size.height
        let r: CGFloat = CGFloat(s.r * (0.6 + 0.4 * a))
        let long: CGFloat = r * 2.2
        let short: CGFloat = r * 0.35
        var p = Path()
        p.move(to: CGPoint(x: cx, y: cy - long))
        p.addLine(to: CGPoint(x: cx + short, y: cy - short))
        p.addLine(to: CGPoint(x: cx + long, y: cy))
        p.addLine(to: CGPoint(x: cx + short, y: cy + short))
        p.addLine(to: CGPoint(x: cx, y: cy + long))
        p.addLine(to: CGPoint(x: cx - short, y: cy + short))
        p.addLine(to: CGPoint(x: cx - long, y: cy))
        p.addLine(to: CGPoint(x: cx - short, y: cy - short))
        p.closeSubpath()
        ctx.fill(p, with: .color(.white.opacity(0.9 * a)))
    }

    private static func drawPiece(_ ctx: inout GraphicsContext, _ p: Piece, center: CGPoint, size: CGSize, burst: Double) {
        let tt: Double = min(1, max(0, (burst - p.delay) / (1 - p.delay)))
        guard tt > 0 else { return }
        let reach: Double = Double(min(size.width, size.height)) * 0.95
        let gravity: Double = Double(size.height) * 0.55
        let travel: Double = 1 - pow(1 - tt, 3)
        let x: CGFloat = center.x + CGFloat(p.dx * p.speed * reach * travel)
        let y: CGFloat = center.y + CGFloat(p.dy * p.speed * reach * travel + gravity * tt * tt)
        let alpha: Double = tt > 0.7 ? 1 - (tt - 0.7) / 0.3 : 1
        let color: Color = p.color.opacity(min(1, max(0, alpha)))
        if p.round {
            let r: CGFloat = CGFloat(p.h * 0.9)
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color))
            return
        }
        let deg: Double = p.spin0 + p.spinRate * tt
        let flip: Double = max(0.25, abs(cos(deg * Double.pi / 90)))
        let w: CGFloat = CGFloat(p.w)
        let h: CGFloat = CGFloat(p.h * flip)
        var layer = ctx
        layer.translateBy(x: x, y: y)
        layer.rotate(by: .degrees(deg))
        layer.fill(Path(CGRect(x: -w / 2, y: -h / 2, width: w, height: h)), with: .color(color))
    }

    private func mix(_ a: Color, _ b: Color, _ f: CGFloat) -> Color {
        var (r1, g1, b1, r2, g2, b2): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0, 0, 0)
        UIColor(a).getRed(&r1, green: &g1, blue: &b1, alpha: nil)
        UIColor(b).getRed(&r2, green: &g2, blue: &b2, alpha: nil)
        return Color(red: r1 + (r2 - r1) * f, green: g1 + (g2 - g1) * f, blue: b1 + (b2 - b1) * f)
    }
}

// MARK: - 돌보기 시트(안드로이드 `ShoeCareV3` · `ShoeCareParts` · `RunSheet`)

enum CareStat { case efficiency, comfort, durability, luck
    func color(dark: Bool) -> Color {
        switch self {
        case .efficiency: return ShoePalette.rgb(dark ? 0x3D74FA : 0x2453E6)
        case .comfort: return ShoePalette.rgb(dark ? 0x8B74FF : 0x7B5CFF)
        case .durability: return ShoePalette.rgb(dark ? 0x22C493 : 0x14B88A)
        case .luck: return ShoePalette.rgb(dark ? 0xF0AE33 : 0xE39B1D)
        }
    }
    var icon: String {
        switch self {
        case .efficiency: return "bolt.fill"
        case .comfort: return "water.waves"
        case .durability: return "shield.fill"
        case .luck: return "sun.max.fill"
        }
    }
}

enum CarePalette {
    static let repairNow = ShoePalette.rgb(0xFF8A1F)
    static func repairAfter(dark: Bool) -> Color { ShoePalette.rgb(dark ? 0x4ADE80 : 0x22C55E) }
    static let xpViolet = ShoePalette.rgb(0x7B5CFF)
    static let xpBlue = ShoePalette.rgb(0x3D74FA)
}

extension ShoeText {
    /// 안드로이드 `ShoeCareV3.numberText` — 숫자 [weight](숫자 글꼴) · 나머지 한글 글꼴 SemiBold × [unitScale]
    static func care(_ text: String, _ size: CGFloat, _ color: Color, unitColor: Color? = nil, unitScale: CGFloat = 0.62) -> AttributedString {
        let chars = Array(text)
        var out = AttributedString()
        var i = 0
        while i < chars.count {
            let num = isNumberChar(chars, i)
            var j = i
            while j < chars.count && isNumberChar(chars, j) == num { j += 1 }
            var part = AttributedString(String(chars[i..<j]))
            if num {
                part.font = StepUpFont.number(size)
                part.foregroundColor = color
            } else {
                part.font = StepUpFont.sans(size * unitScale, .semibold)
                part.foregroundColor = unitColor ?? color
            }
            out += part
            i = j
        }
        return out
    }
}

/// 시트 머리(안드로이드 `CareSheetTitle` — 25 ExtraBold 줄 1.25 · 자간 −0.02, 아래 15 Medium). 오른쪽 40 비움(닫기 자리)
struct CareSheetTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(StepUpFont.sans(25, .extraBold)).tracking(-0.02 * 25).foregroundStyle(StepUpColors.label)
                .accessibilityAddTraits(.isHeader)
            if let subtitle { Text(subtitle).ui(15, .medium).foregroundStyle(StepUpColors.secondaryLabel) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 40)
    }
}

/// 시트 틀(안드로이드 `RunSheet` — 위 둥근 28 흰 판, 오른쪽 위 회색 원 닫기 38, 안 20 · 줄 사이 14)
struct CareSheet<Content: View>: View {
    let onClose: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14, content: content)
                .padding(.horizontal, 20)
                .padding(.top, 22)
                .padding(.bottom, 16)
        }
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(StepUpColors.label)
                    .frame(width: 38, height: 38).background(Circle().fill(StepUpColors.fill))
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("common_close"))
            .padding(.top, 8).padding(.trailing, 8)
        }
        .background(StepUpColors.card.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }
}

/// 고리(안드로이드 `CareRing`) — 바닥 옅은 원, [after] 까지 옅은 색, [now] 까지 진한 색. 12시에서 시계 방향, 끝 둥글게
struct CareRing: View {
    let now: Double
    let after: Double?
    let nowColor: Color
    let afterColor: Color
    var stroke: CGFloat = 14
    var track: Color = StepUpColors.fill
    /// 지금 고리를 그라데이션으로(강화 — 보라 → 파랑)
    var nowGradient: [Color]?

    var body: some View {
        ZStack {
            Circle().inset(by: stroke / 2).stroke(track, lineWidth: stroke)
            if let after, after > now {
                Circle().inset(by: stroke / 2).trim(from: 0, to: min(1, after))
                    .stroke(afterColor, style: StrokeStyle(lineWidth: stroke, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            if now > 0 {
                Circle().inset(by: stroke / 2).trim(from: 0, to: min(1, now))
                    .stroke(nowGradient.map { AnyShapeStyle(LinearGradient(colors: $0, startPoint: .topLeading, endPoint: .bottomTrailing)) }
                                ?? AnyShapeStyle(nowColor), style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .accessibilityHidden(true)
    }
}

/// 분 글(안드로이드 `formatMinutes` — 소수 한 자리, .0 은 뺀다)
enum CareFormat {
    static func minutes(_ m: Double) -> String {
        let r = (m * 10).rounded(.down) / 10
        return r == r.rounded(.down) ? String(Int(r)) : String(format: "%.1f", r)
    }

    /// 안드로이드 `formatSupExact`(#,##0.####) — 소수 넷째 자리까지, 끝 0 은 뺀다
    static func supExact(_ v: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 4
        return f.string(from: NSNumber(value: (v * 10_000).rounded() / 10_000)) ?? String(v)
    }
}
