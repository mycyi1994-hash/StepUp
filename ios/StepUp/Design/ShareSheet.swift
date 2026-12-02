import Photos
import SwiftUI
import UIKit

/// 13차 공유(자랑하기) 시트(안드로이드 `StepUpShareSheet`) — 위에 보낼 카드 미리보기(9:16 — 보내는 그림 그대로), 카드가 여럿이면 고르기 칩,
/// 링크가 있으면 주소 + 「복사」, 아래 보낼 곳 한 줄(이미지 저장 · 더보기).
/// 안드로이드는 폰에 깔린 인스타그램 · 카카오톡 · X 로 그림을 바로 넘기지만, iOS 는 앱이 다른 앱에 그림을 바로 넘길 수 없어
/// 그 셋은 "더보기"(시스템 공유 창 — 같은 앱들이 들어 있다)로 간다.
struct ShareCardOption: Identifiable {
    let key: String
    let label: String
    let render: @MainActor () -> UIImage?
    var id: String { key }
}

struct StepUpShareSheet: View {
    let options: [ShareCardOption]
    let text: String
    var title: String = L("share_sheet_title")
    var link: String? = nil
    let onDismiss: () -> Void

    @State private var pick: String?
    @State private var card: UIImage?
    @State private var failed = false
    @State private var toast: String?
    @State private var sharing = false

    var body: some View {
        let option = options.first { $0.key == pick } ?? options.first
        RunSheetPanel(onClose: onDismiss) {
            VStack(spacing: 0) {
                Text(title).font(StepUpFont.sans(22, .extraBold)).foregroundStyle(StepUpColors.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(height: 16)
                ZStack {
                    RoundedRectangle(cornerRadius: 16).fill(StepUpColors.fill)
                    if let card {
                        Image(uiImage: card).resizable().scaledToFit()
                            .accessibilityLabel(option?.label ?? "")
                    } else if failed {
                        Text(L("share_card_failed")).font(StepUpFont.sans(13, .regular)).foregroundStyle(StepUpColors.secondaryLabel)
                    } else {
                        ProgressView().tint(StepUpColors.primary)
                    }
                }
                .frame(width: 196, height: 196 * 16 / 9)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .accessibilityIdentifier("share-preview")
                if options.count > 1 {
                    HStack(spacing: 8) {
                        ForEach(options) { o in
                            let on = o.key == option?.key
                            Button { pick = o.key } label: {
                                Text(o.label).font(StepUpFont.sans(15, on ? .bold : .semibold))
                                    .foregroundStyle(on ? Color.white : StepUpColors.secondaryLabel)
                                    .padding(.horizontal, 18).padding(.vertical, 9)
                                    .background(Capsule().fill(on ? StepUpColors.primary : StepUpColors.fill))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? [.isSelected] : [])
                            .accessibilityIdentifier("share-card-\(o.key)")
                        }
                    }
                    .padding(.top, 14)
                }
                if let link {
                    HStack(spacing: 0) {
                        Text(link).font(StepUpFont.sans(14, .regular)).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("share-link")
                        Button {
                            UIPasteboard.general.string = link
                            toast = L("share_link_copied")
                        } label: {
                            Text(L("share_link_copy")).font(StepUpFont.sans(15, .bold)).foregroundStyle(StepUpColors.accentText)
                                .padding(.horizontal, 12).padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("share-link-copy")
                    }
                    .padding(.leading, 16).padding(.trailing, 6)
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 14).fill(StepUpColors.fill))
                    .padding(.top, 14)
                }
                Spacer().frame(height: 18)
                HStack(spacing: 0) {
                    Spacer()
                    target(L("share_to_save"), "share-to-save", icon: "arrow.down.to.line", enabled: card != nil) { save() }
                    Spacer()
                    target(L("share_to_more"), "share-to-more", icon: "ellipsis", enabled: true) { sharing = true }
                    Spacer()
                }
                if let toast {
                    Text(toast).font(StepUpFont.sans(13, .semibold)).foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 8)
                }
                Spacer().frame(height: 8)
            }
        }
        .fitSheet()
        .accessibilityIdentifier("share-sheet")
        .task(id: option?.key) {
            card = nil
            failed = false
            let shot = option?.render()
            card = shot
            failed = shot == nil
        }
        .sheet(isPresented: $sharing) {
            ActivityShare(items: shareItems)
        }
        .task(id: toast) {
            guard toast != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            toast = nil
        }
    }

    private var shareItems: [Any] {
        let message = link.map { text.contains($0) ? text : text + "\n" + $0 } ?? text
        return card.map { [$0, message] } ?? [message]
    }

    private func target(_ label: String, _ tag: String, icon: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 24, weight: .semibold)).foregroundStyle(StepUpColors.label)
                    .frame(width: 56, height: 56).background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.fill))
                Text(label).font(StepUpFont.sans(12, .semibold)).foregroundStyle(StepUpColors.label).lineLimit(1)
            }
            .frame(width: 68)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityIdentifier(tag)
    }

    /// 사진에 저장(안드로이드 `rememberImageSave`) — 저장했는지 짧게 알린다
    private func save() {
        guard let card else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in toast = L("result_save_failed") }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: card)
            }, completionHandler: { ok, _ in
                Task { @MainActor in toast = L(ok ? "result_saved" : "result_save_failed") }
            })
        }
    }
}

/// 시스템 공유 창
private struct ActivityShare: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// 13차 공유 카드(안드로이드 `ShareCards`) — 세로 9:16(1080 × 1920) 그림 한 장. 모든 글은 부르는 쪽이 현지화해 넘긴다.
/// SUP 는 적지 않는다. 지도 카드의 바탕은 실제 지도가 아니라 남색 바탕 + 옅은 격자.
enum ShareCards {
    static let size = CGSize(width: 1080, height: 1920)
    static let margin: CGFloat = 84

    static let navyTop = Color(argb: 0xFF16244A)
    static let navyBottom = Color(argb: 0xFF0A1530)
    static let blueTop = Color(argb: 0xFF3C6CF2)
    static let blueBottom = Color(argb: 0xFF2148C9)
    static let soft = Color(argb: 0xFFC9D5F2)
    static let route = Color(argb: 0xFF5B8CFF)

    struct Stat {
        let label: String
        let value: String
    }

    /// 카드 속 신발 — 그림 · 등급 · 번호 · 이름 · 테 색
    struct ShoeFace {
        let art: UIImage?
        let tier: String
        let number: String
        let name: String
        let rim: Color
    }

    /// 지도 카드(S-403) — 위에 달린 길, 아래 큰 거리 · 시간 · 페이스 · 날짜
    @MainActor static func runMap(track: [GeoPoint], km: String, time: String, pace: String, footer: String) -> UIImage? {
        render(navy: true) {
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    var p = Path()
                    var x: CGFloat = 0
                    while x <= size.width { p.move(to: CGPoint(x: x, y: 230)); p.addLine(to: CGPoint(x: x, y: 1230)); x += 120 }
                    var y: CGFloat = 230
                    while y <= 1230 { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)); y += 120 }
                    ctx.stroke(p, with: .color(Color.white.opacity(Double(0x14) / 255)), lineWidth: 2)
                    let box = CGRect(x: 150, y: 310, width: size.width - 300, height: 840)
                    if let route = routePath(track, in: box) {
                        ctx.stroke(route, with: .color(Color(argb: 0x554B83FE)), style: StrokeStyle(lineWidth: 34, lineCap: .round, lineJoin: .round))
                        ctx.stroke(route, with: .color(Self.route), style: StrokeStyle(lineWidth: 16, lineCap: .round, lineJoin: .round))
                    }
                }
                big(km, unit: "km", baseline: 1500)
                line("\(time)    \(pace)", size: 52, weight: .bold, color: .white, baseline: 1600)
                line(footer, size: 44, weight: .medium, color: soft, baseline: 1690)
            }
        }
    }

    /// 기록 카드(S-404) — 파란 면 · 제목 · 큰 거리 · 두 줄 두 칸
    @MainActor static func runRecord(title: String, km: String, stats: [Stat]) -> UIImage? {
        render(navy: false) {
            ZStack(alignment: .topLeading) {
                line(title, size: 54, weight: .bold, color: .white, baseline: 560)
                big(km, unit: nil, baseline: 900, size: 300)
                line("km", size: 64, weight: .bold, color: .white, baseline: 1010)
                grid(stats, top: 1230)
            }
        }
    }

    /// 신발 카드(S-405) — 신은 신발 카드 + "○○와 3.21km" · 시간 · 페이스
    @MainActor static func runShoe(shoe: ShoeFace, line text: String, km: String, time: String, pace: String) -> UIImage? {
        render(navy: true) {
            ZStack(alignment: .topLeading) {
                shoeCard(shoe, box: CGRect(x: 200, y: 260, width: size.width - 400, height: 900))
                line(text, size: 54, weight: .bold, color: soft, baseline: 1340)
                big(km, unit: "km", baseline: 1560, size: 220)
                line("\(time)    \(pace)", size: 52, weight: .bold, color: .white, baseline: 1660)
            }
        }
    }

    /// 순위 카드(S-418) — 제목 · 큰 순위 · 바뀐 칸 · 크루 이름 · 두 칸
    @MainActor static func ranking(title: String, rank: String, change: String?, name: String, stats: [Stat]) -> UIImage? {
        render(navy: false) {
            ZStack(alignment: .topLeading) {
                line(title, size: 56, weight: .bold, color: .white, baseline: 560)
                big(rank, unit: nil, baseline: 900, size: 320)
                if let change { line(change, size: 52, weight: .bold, color: soft, baseline: 1000) }
                line(name, size: 72, weight: .extraBold, color: .white, baseline: 1180)
                grid(stats, top: 1330)
            }
        }
    }

    // MARK: - 틀

    @MainActor private static func render<Content: View>(navy: Bool, @ViewBuilder _ content: () -> Content) -> UIImage? {
        let view = ZStack(alignment: .topLeading) {
            LinearGradient(colors: navy ? [navyTop, navyBottom] : [blueTop, blueBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(argb: 0x334B83FE), Color(argb: 0x004B83FE)],
                           center: UnitPoint(x: 0.85, y: 0.1), startRadius: 0, endRadius: size.width * 0.9)
            Image("WordmarkWhite").resizable().scaledToFit().frame(width: 300, alignment: .topLeading)
                .offset(x: margin, y: 110)
            content()
        }
        .frame(width: size.width, height: size.height)
        .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return renderer.uiImage
    }

    /// 글 한 줄 — [baseline] 은 안드로이드 drawText 의 밑선(대략 글 높이의 0.8 위를 꼭대기로)
    private static func line(_ text: String, size: CGFloat, weight: StepUpFont.Weight, color: Color, baseline: CGFloat) -> some View {
        Text(text).font(StepUpFont.sans(size, weight)).foregroundStyle(color).lineLimit(1)
            .frame(width: Self.size.width - margin * 2, alignment: .leading)
            .offset(x: margin, y: baseline - size * 0.95)
    }

    /// 큰 수(+ 작은 단위) — 왼쪽 맞춤
    private static func big(_ value: String, unit: String?, baseline: CGFloat, size: CGFloat = 260) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text(value).font(StepUpFont.sans(size, .black)).foregroundStyle(.white).lineLimit(1).fixedSize()
            if let unit { Text(unit).font(StepUpFont.sans(size * 0.3, .bold)).foregroundStyle(.white) }
        }
        .offset(x: margin, y: baseline - size * 0.95)
    }

    /// 두 칸씩 줄 — 이름표 · 값
    private static func grid(_ stats: [Stat], top: CGFloat) -> some View {
        let colW = (size.width - 2 * margin) / 2
        return ZStack(alignment: .topLeading) {
            ForEach(Array(stats.enumerated()), id: \.offset) { i, s in
                VStack(alignment: .leading, spacing: 0) {
                    Text(s.label).font(StepUpFont.sans(42, .medium)).foregroundStyle(soft).lineLimit(1)
                    Text(s.value).font(StepUpFont.sans(76, .extraBold)).foregroundStyle(.white).lineLimit(1)
                        .frame(maxWidth: colW - 30, alignment: .leading)
                }
                .offset(x: margin + CGFloat(i % 2) * colW, y: top + CGFloat(i / 2) * 210 - 40)
            }
        }
    }

    /// 신발 카드 — 등급 색 테두리 · 왼쪽 위 등급 칩 · 오른쪽 위 번호 · 가운데 그림 · 아래 이름
    private static func shoeCard(_ shoe: ShoeFace, box: CGRect) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 56)
                .fill(LinearGradient(colors: [Color(argb: 0xFF13285A), Color(argb: 0xFF0A1633)], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: 56).stroke(shoe.rim, lineWidth: 10)
            Text(shoe.tier).font(StepUpFont.sans(40, .extraBold)).foregroundStyle(Color(argb: 0xFF1B2433))
                .padding(.horizontal, 18).frame(height: 60)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(Double(0xD9) / 255)))
                .offset(x: 40, y: 40)
            Text(shoe.number).font(StepUpFont.sans(40, .bold)).foregroundStyle(Color.white.opacity(Double(0xC8) / 255))
                .frame(width: box.width - 80, alignment: .trailing)
                .offset(x: 40, y: 50)
            if let art = shoe.art {
                Image(uiImage: art).resizable().scaledToFit()
                    .frame(width: box.width - 80, height: box.height - 340)
                    .offset(x: 40, y: 140)
            }
            Text(shoe.name).font(StepUpFont.sans(64, .extraBold)).foregroundStyle(.white).lineLimit(1)
                .frame(width: box.width - 88, alignment: .leading)
                .offset(x: 44, y: box.height - 130)
        }
        .frame(width: box.width, height: box.height)
        .offset(x: box.minX, y: box.minY)
    }

    /// 달린 길 — 위도에 맞춰 경도를 줄이고 칸 가운데에
    private static func routePath(_ track: [GeoPoint], in box: CGRect) -> Path? {
        guard track.count >= 2 else { return nil }
        let lat0 = track.map(\.lat).reduce(0, +) / Double(track.count)
        let k = cos(lat0 * .pi / 180)
        let xs = track.map { $0.lng * k }, ys = track.map(\.lat)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return nil }
        let spanX = max(maxX - minX, 1e-9), spanY = max(maxY - minY, 1e-9)
        let scale = min(Double(box.width) / spanX, Double(box.height) / spanY)
        let offX = Double(box.minX) + (Double(box.width) - spanX * scale) / 2
        let offY = Double(box.minY) + (Double(box.height) - spanY * scale) / 2
        var path = Path()
        for i in track.indices {
            let point = CGPoint(x: offX + (xs[i] - minX) * scale, y: offY + (maxY - ys[i]) * scale)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}
