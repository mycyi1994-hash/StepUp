import SwiftUI

/// 기회 내역(안드로이드 `ChanceHistoryPage` — 리디자인 17): 위에 남은 기회(무료 · 상급 — 상급은 보일 때만), 전체 / 무료 / 상급,
/// 아래 날짜별 줄(서버 box_status 의 recent, 3일). 앱이 받은 내역만 — 쓴 기회 줄은 서버 내역이 없어 만들지 않는다.
struct ChanceHistoryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var info: DrawKind?
    @State private var rules: DrawKind?

    var body: some View {
        let status = model.draws.status
        ChanceHistoryContent(
            freeLeft: status?.freeLeft ?? 0, premiumLeft: status?.shownLeft(.premium) ?? 0,
            premiumShown: (status?.rewardLeft ?? 0) > 0 || model.draws.pending?.kind == .premium,
            recent: model.draws.boxes?.recent, onKind: { info = $0 }, onClose: { dismiss() }
        )
        // 칸마다 그 기회의 출처 시트(안드로이드 FreeChancesSheet · PremiumChancesSheet) — 뽑기는 내역을 닫고 메인에서
        .sheet(item: $info) { kind in
            DrawChancesSheet(kind: kind, onDraw: { drawn in
                info = nil
                dismiss()
                Task { await model.draws.draw(drawn, count: 1) }
            }, onRules: { rules = kind })
            .sheet(item: $rules) { DrawOddsSheet(initialKind: $0) }
        }
    }
}

/// 판의 몸(상태 없는 그림 — 화면 캡처도 이것을 그린다)
struct ChanceHistoryContent: View {
    enum Filter { case all, free, premium }

    let freeLeft: Int
    let premiumLeft: Int
    let premiumShown: Bool
    let recent: [RecentReward]?
    let onKind: (DrawKind) -> Void
    let onClose: () -> Void
    var nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    @State private var filter: Filter = .all

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        leftCell(L("sb_hist_free_left"), freeLeft, StepUpColors.accentText, kind: .free)
                        if premiumShown {
                            leftCell(L("sb_hist_premium_left"), premiumLeft, ShoePalette.cardViolet, kind: .premium)
                        }
                    }
                    if premiumShown {
                        HStack(spacing: 10) {
                            chip(L("sb_filter_all"), .all)
                            chip(L("sb_filter_free"), .free)
                            chip(L("sb_filter_premium"), .premium)
                        }
                        .padding(.top, 16)
                    }
                    Spacer().frame(height: 18)
                    let rows = self.rows
                    if rows.isEmpty {
                        WhiteCard {
                            Text(L("sb_hist_empty")).ui(16, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18).padding(.vertical, 22)
                                .accessibilityIdentifier("draw-history-empty")
                        }
                    } else {
                        timeline(rows)
                    }
                }
                .padding(.top, 8).padding(.bottom, 20)
            }
        }
        .padding(.horizontal, 16)
        .background(StepUpColors.background.ignoresSafeArea())
        .accessibilityIdentifier("draw-history")
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button(action: onClose) {
                Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(StepUpColors.label)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("cd_back"))
            .accessibilityIdentifier("draw-page-back")
            Text(L("sb_history")).ui(24, .extraBold).foregroundStyle(StepUpColors.label).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 60)
    }

    private var rows: [(RecentReward, DrawKind)] {
        (recent ?? []).compactMap { r in r.kind.drawKind.map { (r, $0) } }
            .filter { _, kind in
                switch filter {
                case .all: true
                case .free: kind == .free
                case .premium: kind == .premium
                }
            }
            .sorted { ($0.0.atMs ?? 0) > ($1.0.atMs ?? 0) }
    }

    private func leftCell(_ label: String, _ value: Int, _ color: Color, kind: DrawKind) -> some View {
        Button { onKind(kind) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(label).ui(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                NumText(text: L("dv2_count", value), numSize: 38, color: color, unitSize: 17)
            }
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(StepUpColors.rim, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(kind == .free ? "draw-history-free" : "draw-history-premium")
    }

    private func chip(_ text: String, _ value: Filter) -> some View {
        let on = filter == value
        return Button { filter = value } label: {
            Text(text).ui(16, .bold)
                .foregroundStyle(on ? StepUpColors.segmentOn : StepUpColors.secondaryLabel)
                .padding(.horizontal, 20).frame(minHeight: 44)
                .background(Capsule().fill(on ? StepUpColors.label : StepUpColors.card))
                .overlay(Capsule().stroke(on ? StepUpColors.label : StepUpColors.separator, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func timeline(_ rows: [(RecentReward, DrawKind)]) -> some View {
        let today = RunGameDay.of(nowMs)
        let yesterday = RunGameDay.of(nowMs - 86_400_000)
        var order: [String] = []
        var groups: [String: [(RecentReward, DrawKind)]] = [:]
        for row in rows {
            let day = row.0.atMs.map(RunGameDay.of) ?? row.0.day ?? today
            if groups[day] == nil { order.append(day) }
            groups[day, default: []].append(row)
        }
        order.sort(by: >)
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(order, id: \.self) { day in
                HStack(spacing: 14) {
                    Circle().fill(StepUpColors.primary).frame(width: 18, height: 18)
                    Text(day == today ? L("sb_today") : day == yesterday ? L("sb_yesterday") : Self.dayLabel(day))
                        .ui(17, .bold).foregroundStyle(StepUpColors.secondaryLabel)
                }
                WhiteCard {
                    let items = groups[day] ?? []
                    ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                        if i > 0 { CardDivider() }
                        historyRow(item.0, item.1)
                    }
                }
                .padding(.leading, 30)
            }
        }
        .background(alignment: .topLeading) {
            GeometryReader { proxy in
                Rectangle().fill(StepUpColors.separator).frame(width: 2, height: max(0, proxy.size.height - 12))
                    .offset(x: 8, y: 12)
            }
        }
        .accessibilityIdentifier("draw-history-list")
    }

    private func historyRow(_ reward: RecentReward, _ kind: DrawKind) -> some View {
        let title: String = switch reward.kind {
        case .runBox: L("sb_hist_run_box")
        case .weekBox: L("sb_week_run")
        case .streakBox: L("sb_hist_streak")
        default: L("sb_shoe_level")
        }
        return HStack(spacing: 14) {
            BoxArt(kind: kind).frame(width: 64)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).ui(17, .bold).foregroundStyle(StepUpColors.label)
                if let at = reward.atMs {
                    Text(Self.time(at)).font(StepUpFont.number(15)).foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            Spacer(minLength: 0)
            NumText(text: "+1", numSize: 24, color: kind == .free ? StepUpColors.accentText : ShoePalette.cardViolet)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(minHeight: 72)
        .accessibilityElement(children: .combine)
    }

    /// "2026-11-29" → 기기 언어의 "11월 29일"
    static func dayLabel(_ day: String) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return day }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = RunGameDay.zone
        guard let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return day }
        let format = DateFormatter()
        format.timeZone = RunGameDay.zone
        format.setLocalizedDateFormatFromTemplate("MMMd")
        return format.string(from: date)
    }

    static func time(_ ms: Int64) -> String {
        let format = DateFormatter()
        format.timeZone = RunGameDay.zone
        format.dateFormat = "HH:mm"
        return format.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
    }
}
