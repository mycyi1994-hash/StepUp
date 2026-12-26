import SwiftUI
import UIKit

// 달리는 중 3판의 모임 갈래(안드로이드 `RunV3.kt` — 번개러닝 · 크루 만나서 · 크루 랜선이 혼자 러닝과 같은 틀).
// 값은 러닝 화면(`RunningView`)이 지금 러닝 · 대기실 상태(`PartyStore`)에서 만든다 — 셈 · 서버로 보내는 것은 바꾸지 않는다.

/// 네 모드(안드로이드 `RunV3Mode`)
enum RunV3Mode: Equatable {
    case flash, crewMeet, crewRemote, solo
    var crew: Bool { self == .crewMeet || self == .crewRemote }
}

/// 트랙 위 한 사람 — 거리 · 목표를 모르면 nil(그 사람은 트랙에 놓지 않는다). 나는 늘 있다
struct RunV3Runner: Equatable {
    var id: String
    var name: String
    var km: Double?
    var goalKm: Double?
    var me = false
}

/// 트랙 카드(안드로이드 `RunV3Track`)
enum RunV3Track: Equatable {
    /// 각자 목표 대비(번개 — "준호 0.4/3km", 끝 "도착") 또는 같은 목표(크루 랜선 — "준호 2.7km", 끝 "5km")
    case goals(runners: [RunV3Runner], ownGoals: Bool, sharedGoalKm: Double?)
    /// 크루 만나서 — 한 덩어리로 코스를 돈다. count 는 나 포함 인원, others 는 얼굴 셋까지
    case pack(count: Int, km: Double?, courseKm: Double?, others: [RunV3Runner])
    /// 혼자 러닝 — 지나온 km 표지판
    case signposts(km: Double?)
}

/// 모임 러닝의 그림 값(안드로이드 `RunV3Ui` 의 모드 · 크루 · 트랙 · 크루 체력 · 잠금 목표)
struct RunV3GroupUi: Equatable {
    var mode: RunV3Mode
    var crewName = ""
    /// 크루 모드의 방식을 모르면(방과 끊김) 칩에 이름만
    var crewModeKnown = true
    var track: RunV3Track
    /// 크루 체력(0...1) — 크루 러닝이 아니거나 모르면 nil. 숫자는 적지 않는다
    var pool: Double?
    var poolEmpty = false
    /// 잠금 화면의 진행 막대 — 지금 거리 · 목표
    var lockGoal: RunV3LockGoal?
}

struct RunV3LockGoal: Equatable {
    var km: Double
    var goal: Double
}

extension RunV3Colors {
    static let violetDark = Color(argb: 0xFF7A5DF5)
    static let bolt = Color(argb: 0xFFFFC23D)
    /// 크루원 얼굴 대신 색 동그라미(안드로이드 `RunV3Colors.Faces` — 사진은 서버에 없다)
    static let faces: [UInt32] = [0xFFFFD2B0, 0xFFCFE0FF, 0xFFF6CFEE, 0xFFCDEFD5, 0xFFFFE6A3, 0xFFDCD3FF]

    static func accent(_ mode: RunV3Mode, dark: Bool) -> Color {
        if mode.crew { return dark ? violetDark : violet }
        return dark ? blueDark : blue
    }

    /// 안드로이드 `abs(id.hashCode()) % 6`
    static func face(_ id: String) -> Color {
        let h = Int(javaHash(id))
        return Color(argb: faces[abs(h) % faces.count])
    }
}

enum RunV3Text {
    /// 거리 글 — 나는 소수 둘(2.05), 다른 사람은 하나(0.4)
    static func km(_ km: Double, short: Bool = false) -> String { String(format: short ? "%.1f" : "%.2f", km) }

    /// 목표 · 코스 거리 — 정수면 정수(5), 아니면 소수 하나(3.2)
    static func kmShort(_ km: Double) -> String {
        abs(km - km.rounded()) < 0.05 ? String(Int(km.rounded())) : String(format: "%.1f", km)
    }

    /// 이름표 — "준호 0.4/3km"(각자 목표) · "준호 2.7km". 나는 "나"
    static func label(_ r: RunV3Runner?, ownGoals: Bool) -> String {
        guard let r else { return "" }
        let name = r.me ? L("rv3_me") : r.name
        let value = km(r.km ?? 0, short: !r.me)
        if ownGoals, let goal = r.goalKm { return L("rv3_runner_goal", name, value, kmShort(goal)) }
        return L("rv3_runner_km", name, value)
    }

    /// 크루 머리글자(안드로이드 `initialsOf` 의 첫 글자)
    static func initial(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.first.map { String($0).uppercased() } ?? "?"
    }

    /// 이름표 폭 — 글 폭 + 20(안드로이드 `measure + 20dp`), 트랙 폭 안에서
    static func labelWidth(_ text: String, max limit: CGFloat) -> CGFloat {
        let font = UIFont(name: StepUpFont.Weight.bold.paperlogy, size: 13.5) ?? UIFont.systemFont(ofSize: 13.5, weight: .bold)
        let w = ceil((text as NSString).size(withAttributes: [.font: font]).width) + 20
        return min(w, limit)
    }
}

/// 크루 머리글자 — 보라 둥근 네모(안드로이드 `Monogram`)
struct RunV3Monogram: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(RunV3Text.initial(text)).font(StepUpFont.sans(size * 0.5, .extraBold)).foregroundStyle(.white).lineLimit(1)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3).fill(RunV3Colors.violet))
    }
}

/// 다른 사람 — 색 동그라미 + 사람 모양(안드로이드 `RunFaceDot`)
struct RunV3FaceDot: View {
    let id: String
    let size: CGFloat
    var faded = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Circle().fill(RunV3Colors.face(id).opacity(faded ? 0.45 : 1))
            .overlay(Image(systemName: "person.fill").font(.system(size: (size - 6) * 0.5)).foregroundStyle(.white))
            .padding(3)
            .background(Circle().fill(scheme == .dark ? Color(argb: 0xFF0B1222) : .white))
            .frame(width: size, height: size)
    }
}

/// 지도 왼쪽 위 칩(안드로이드 `ModeChip`) — "⚡ 번개러닝" · 보라 머리글자 + "퇴근런 크루, 만나서" · "혼자 러닝"
struct RunV3ModeChip: View {
    let mode: RunV3Mode
    let crewName: String
    let crewModeKnown: Bool
    let paused: Bool
    @Environment(\.colorScheme) private var scheme

    private var text: String {
        switch mode {
        case .flash: return L("post_cat_flash")
        case .solo: return L("rv3_chip_solo")
        case .crewMeet: return crewModeKnown ? L("rv3_chip_crew_meet", crewName) : crewName
        case .crewRemote: return crewModeKnown ? L("rv3_chip_crew_remote", crewName) : crewName
        }
    }

    var body: some View {
        let surface: Color = scheme == .dark ? Color(argb: 0xF00E1626) : Color.white.opacity(0.96)
        HStack(spacing: 0) {
            if mode == .flash {
                Image(systemName: "bolt.fill").font(.system(size: 17)).foregroundStyle(RunV3Colors.bolt).frame(width: 20, height: 20)
                Spacer().frame(width: 4)
            } else if mode.crew {
                RunV3Monogram(text: crewName, size: 28)
                Spacer().frame(width: 8)
            }
            Text(text).font(StepUpFont.sans(15, .extraBold)).tracking(-0.45).foregroundStyle(StepUpColors.label).lineLimit(1)
                .accessibilityIdentifier(paused ? "run-mode-chip" : "run-status")
        }
        .padding(.leading, mode.crew ? 6 : 14).padding(.trailing, 16).frame(minHeight: 40)
        .background(Capsule().fill(surface)).stepUpRim(Capsule(), .surface)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// 크루 체력 — 이름 + 막대(숫자 없음). 다 쓰면 이름이 빨강, 막대는 빈다(안드로이드 `PoolChip`)
struct RunV3PoolChip: View {
    let fraction: Double
    let empty: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let f = empty ? 0 : min(1, max(0, fraction))
        HStack(spacing: 10) {
            Text(L("rv3_crew_pool")).font(StepUpFont.sans(13.5, .extraBold)).foregroundStyle(empty ? RunV3Colors.stop : StepUpColors.label)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4).fill(RunV3Colors.violet.opacity(0.16))
                if f > 0 {
                    RoundedRectangle(cornerRadius: 4).fill(RunV3Colors.violet).frame(width: 96 * f)
                }
            }
            .frame(width: 96, height: 8)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(Capsule().fill(scheme == .dark ? Color(argb: 0xF00E1626) : Color.white.opacity(0.96)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("run-crew-pool")
    }
}

// MARK: - 트랙

/// 트랙 막대 자리(안드로이드 `BarSide` · `BarBottom` …)
enum RunV3TrackMetrics {
    static let side: CGFloat = 24
    static let bottom: CGFloat = 40
    static let bar: CGFloat = 14
    static let faceOther: CGFloat = 44
    static let faceMe: CGFloat = 66
    static let label: CGFloat = 24
    static let rowLift: CGFloat = 70

    /// lo ... hi 안으로 — 범위가 뒤집히면 가운데(안드로이드 `clampOrCenter`)
    static func clampOrCenter(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { lo <= hi ? min(hi, max(lo, v)) : (lo + hi) / 2 }
}

/// 트랙 위 놓인 한 사람(그릴 자리)
struct RunV3Placed: Equatable {
    var runner: RunV3Runner
    var f: CGFloat
    var label: String
    var row: Int
    var dx: CGFloat = 0
}

enum RunV3Placement {
    /// 겹치지 않게 두 줄에 놓는다(안드로이드 `placeRunners`) — 아래 줄이 차 있으면 위 줄, 둘 다 차면 위 줄에 두고 내 얼굴 옆으로 민다
    static func place(_ runners: [(RunV3Runner, CGFloat)], labels: [String: String], meF: CGFloat, meLabel: String,
                      width: (String) -> CGFloat, barW: CGFloat) -> [RunV3Placed] {
        typealias Span = (from: CGFloat, to: CGFloat)
        func span(_ x: CGFloat, _ w: CGFloat) -> Span { (x - w / 2 - 6, x + w / 2 + 6) }
        let m = RunV3TrackMetrics.self
        let meX = barW * meF
        var rows: [[Span]] = [[span(meX, max(width(meLabel), m.faceMe))], [span(meX, m.faceMe)]]
        var out: [RunV3Placed] = []
        let sorted = runners.enumerated().sorted { a, b in a.element.1 == b.element.1 ? a.offset < b.offset : a.element.1 < b.element.1 }
        for (_, item) in sorted {
            let (r, f) = item
            let label = labels[r.id] ?? r.name
            let w = max(width(label), m.faceOther)
            let x = barW * f
            let s = span(x, w)
            let free = rows.firstIndex { taken in !taken.contains { $0.from < s.to && s.from < $0.to } }
            if let free {
                rows[free].append(s)
                out.append(RunV3Placed(runner: r, f: f, label: label, row: free))
            } else {
                let side: CGFloat = x >= meX ? 1 : -1
                let target = meX + side * (m.faceMe / 2 + w / 2 + 6)
                let moved = m.clampOrCenter(target, w / 2 - m.side + 2, barW + m.side - w / 2 - 2)
                rows[1].append(span(moved, w))
                out.append(RunV3Placed(runner: r, f: f, label: label, row: 1, dx: moved - x))
            }
        }
        return out
    }
}

/// 트랙 카드 안 공통 틀 — 막대 자리 · 아래 "0" · 끝 글 · 끝 깃발(안드로이드 `TrackFrame`)
struct RunV3TrackFrame<Content: View>: View {
    let end: String?
    let startLabel: String?
    @ViewBuilder let content: (CGFloat, CGFloat) -> Content

    var body: some View {
        GeometryReader { proxy in
            let m = RunV3TrackMetrics.self
            let w: CGFloat = proxy.size.width
            let bottom: CGFloat = (end == nil && startLabel == nil) ? m.bottom + 8 : m.bottom
            let barY: CGFloat = proxy.size.height - bottom - m.bar
            ZStack(alignment: .topLeading) {
                RunV3Flag().frame(width: 26, height: 44).offset(x: w - m.side - 22, y: barY - 38)
                content(w, barY)
                edges
            }
        }
        .accessibilityHidden(true)
    }

    private var edges: some View {
        HStack(alignment: .bottom) {
            if let startLabel { edgeText(startLabel) }
            Spacer()
            if let end, !end.isEmpty { edgeText(end).accessibilityIdentifier("run-track-end") }
        }
        .padding(.horizontal, RunV3TrackMetrics.side)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private func edgeText(_ text: String) -> some View {
        Text(text).font(StepUpFont.sans(15, .extraBold)).foregroundStyle(.white).lineLimit(1)
            .shadow(color: Color(argb: 0x55000000), radius: 1.5, x: 0, y: 1)
    }
}

/// 끝 깃발
struct RunV3Flag: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(x: size.width * 0.2, y: 0, width: 3, height: size.height)), with: .color(.white))
            var flag = Path()
            flag.move(to: CGPoint(x: size.width * 0.2 + 3, y: 2))
            flag.addLine(to: CGPoint(x: size.width, y: size.height * 0.2))
            flag.addLine(to: CGPoint(x: size.width * 0.2 + 3, y: size.height * 0.4))
            flag.closeSubpath()
            context.fill(flag, with: .color(RunV3Colors.flag))
        }
    }
}

/// 막대 — 흰 반투명 바탕, 내 진행까지 모드 색, 다른 사람 · 표지판 자리에 눈금(안드로이드 `ProgressBar`)
struct RunV3ProgressBar: View {
    let f: CGFloat
    let accent: Color
    let ticks: [CGFloat]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { context, size in
            let r = size.height / 2
            context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: r),
                         with: .color(.white.opacity(scheme == .dark ? 0.78 : 0.72)))
            if f > 0 {
                context.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: max(size.height, size.width * f), height: size.height), cornerRadius: r),
                             with: .color(accent))
            }
            for t in ticks {
                var tick = Path()
                tick.move(to: CGPoint(x: size.width * t, y: size.height * 0.22))
                tick.addLine(to: CGPoint(x: size.width * t, y: size.height * 0.78))
                context.stroke(tick, with: .color(t <= f ? .white : Color(argb: 0xFF3B4256)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
    }
}

/// 나 — 스댕이 얼굴 + 모드 색 이름표. others 가 있으면(크루 만나서) 얼굴 위에 겹친 작은 동그라미(안드로이드 `MeMark`)
struct RunV3MeMark: View {
    let label: String
    let f: CGFloat
    let barW: CGFloat
    let barY: CGFloat
    let accent: Color
    let labelW: CGFloat
    let face: CGFloat
    var others: [RunV3Runner] = []

    var body: some View {
        let m = RunV3TrackMetrics.self
        let half: CGFloat = max(labelW, face) / 2
        let x: CGFloat = m.clampOrCenter(m.side + barW * f, half + 4, m.side * 2 + barW - half - 4)
        let labelTop: CGFloat = barY - 6 - m.label
        let small: CGFloat = 34
        let total: CGFloat = small + small * 0.62 * CGFloat(max(0, others.count - 1))
        ZStack(alignment: .topLeading) {
            ForEach(Array(others.enumerated()), id: \.offset) { i, r in
                RunV3FaceDot(id: r.id, size: small)
                    .offset(x: x - total / 2 + small * 0.62 * CGFloat(i), y: labelTop - face - small + 12)
            }
            RunPupFace(size: face, ring: accent).offset(x: x - face / 2, y: labelTop - face + 6)
            Text(label).font(StepUpFont.sans(13.5, .bold)).foregroundStyle(.white).lineLimit(1).truncationMode(.tail)
                .padding(.horizontal, 8)
                .frame(width: labelW, height: m.label)
                .background(Capsule().fill(accent))
                .offset(x: x - labelW / 2, y: labelTop)
                .accessibilityIdentifier("run-track-me")
        }
    }
}

/// 다른 사람 — 색 동그라미 + 이름표, 위 줄이면 막대까지 흰 선(안드로이드 `RunnerMark`)
struct RunV3RunnerMark: View {
    let placed: RunV3Placed
    let barW: CGFloat
    let barY: CGFloat
    let labelW: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let m = RunV3TrackMetrics.self
        let x: CGFloat = m.side + barW * placed.f
        let lift: CGFloat = placed.row == 0 ? 0 : m.rowLift
        let labelTop: CGFloat = barY - 6 - m.label - lift
        let lx: CGFloat = x + placed.dx
        ZStack(alignment: .topLeading) {
            if placed.row > 0 {
                Rectangle().fill(.white).frame(width: 2, height: lift + 6).offset(x: x - 1, y: labelTop + m.label)
            }
            RunV3FaceDot(id: placed.runner.id, size: m.faceOther).offset(x: lx - m.faceOther / 2, y: labelTop - m.faceOther + 6)
            Text(placed.label).font(StepUpFont.sans(13.5, .bold)).foregroundStyle(StepUpColors.label).lineLimit(1).truncationMode(.tail)
                .padding(.horizontal, 8)
                .frame(width: labelW, height: m.label)
                .background(Capsule().fill(scheme == .dark ? Color(argb: 0xE60B1222) : .white))
                .offset(x: lx - labelW / 2, y: labelTop)
        }
    }
}

/// 번개 · 크루 랜선 — 각자 목표 대비 / 같은 목표(안드로이드 `GoalsTrack`)
struct RunV3GoalsTrack: View {
    let runners: [RunV3Runner]
    let ownGoals: Bool
    let sharedGoalKm: Double?
    let accent: Color

    private var me: RunV3Runner? { runners.first(where: \.me) }

    private func fraction(_ r: RunV3Runner) -> CGFloat {
        guard let goal = r.goalKm ?? sharedGoalKm, let km = r.km, goal > 0 else { return 0 }
        return CGFloat(min(1, max(0, km / goal)))
    }

    private var shown: [RunV3Runner] {
        runners.filter { !$0.me && $0.km != nil && ($0.goalKm ?? sharedGoalKm ?? 0) > 0 }
    }

    var body: some View {
        let end: String = ownGoals ? L("rv3_track_end_flash") : (sharedGoalKm.map { L("rv3_km", RunV3Text.kmShort($0)) } ?? "")
        RunV3TrackFrame(end: end, startLabel: "0") { width, barY in
            content(width: width, barY: barY)
        }
    }

    private func content(width: CGFloat, barY: CGFloat) -> some View {
        let m = RunV3TrackMetrics.self
        let barW: CGFloat = width - m.side * 2
        let limit: CGFloat = width - 8
        let meLabel: String = RunV3Text.label(me, ownGoals: ownGoals)
        let others: [RunV3Runner] = shown
        var labels: [String: String] = [:]
        for r in others { labels[r.id] = RunV3Text.label(r, ownGoals: ownGoals) }
        let meF: CGFloat = me.map(fraction) ?? 0
        let labelW: (String) -> CGFloat = { RunV3Text.labelWidth($0, max: limit) }
        let items: [(RunV3Runner, CGFloat)] = others.map { ($0, fraction($0)) }
        let placed: [RunV3Placed] = RunV3Placement.place(items, labels: labels, meF: meF, meLabel: meLabel,
                                                         width: labelW, barW: barW)
        return ZStack(alignment: .topLeading) {
            RunV3ProgressBar(f: meF, accent: accent, ticks: placed.map(\.f))
                .frame(width: barW, height: m.bar).offset(x: m.side, y: barY)
            ForEach(Array(placed.enumerated()), id: \.offset) { _, p in
                RunV3RunnerMark(placed: p, barW: barW, barY: barY, labelW: labelW(p.label))
            }
            if me != nil {
                RunV3MeMark(label: meLabel, f: meF, barW: barW, barY: barY, accent: accent, labelW: labelW(meLabel), face: m.faceMe)
            }
        }
    }
}

/// 크루 만나서 — "4명 함께 2.05km", 끝 "3.2km 코스"(안드로이드 `PackTrack`)
struct RunV3PackTrack: View {
    let count: Int
    let km: Double?
    let courseKm: Double?
    let others: [RunV3Runner]
    let accent: Color

    var body: some View {
        let end: String = courseKm.map { L("rv3_track_end_course", RunV3Text.kmShort($0)) } ?? ""
        RunV3TrackFrame(end: end, startLabel: "0") { width, barY in
            content(width: width, barY: barY)
        }
    }

    private func content(width: CGFloat, barY: CGFloat) -> some View {
        let m = RunV3TrackMetrics.self
        let label: String = L("rv3_pack", count, RunV3Text.km(km ?? 0))
        let lw: CGFloat = RunV3Text.labelWidth(label, max: .greatestFiniteMagnitude)
        let barW: CGFloat = width - m.side * 2
        var f: CGFloat = 0
        if let course = courseKm, course > 0, let km { f = CGFloat(min(1, max(0, km / course))) }
        return ZStack(alignment: .topLeading) {
            RunV3ProgressBar(f: f, accent: accent, ticks: []).frame(width: barW, height: m.bar).offset(x: m.side, y: barY)
            RunV3MeMark(label: label, f: f, barW: barW, barY: barY, accent: accent, labelW: lw, face: 76, others: Array(others.prefix(3)))
        }
    }
}

// MARK: - 도착(after-11 · after-12)

/// 도착 — 번개러닝은 고른 거리에 닿으면, 크루 만나서는 코스를 다 돌면(안드로이드 `RunV3Arrival`).
/// 위 카드(트랙 바탕 · 거리 아치 · 색종이 · 스댕이, 크루면 함께 출발한 사람 얼굴) → 제목 → 시간 · 평균 페이스 → 결과 보기
struct RunV3ArrivalContent: View {
    let mode: RunV3Mode
    let crewName: String
    let crewModeKnown: Bool
    let goalKm: Double
    let title: String
    let time: String
    let pace: String
    let others: [RunV3Runner]
    let onResult: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            card
            Spacer().frame(height: 22)
            Text(title).font(StepUpFont.sans(30, .extraBold)).tracking(-0.9).foregroundStyle(StepUpColors.label).lineLimit(2)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("run-arrival-title")
            Spacer().frame(height: 10)
            HStack(spacing: 46) {
                stat(time, L("stat_time"))
                stat(pace, L("run_label_pace"))
            }
            Spacer().frame(height: 22)
            PrimaryButton(title: L("rv3_show_result"), action: onResult).accessibilityIdentifier("run-arrival-result")
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
        .background(StepUpColors.background.ignoresSafeArea())
        .accessibilityIdentifier("run-arrival")
    }

    private var card: some View {
        let dark = scheme == .dark
        let accent = RunV3Colors.accent(mode, dark: dark)
        return GeometryReader { proxy in
            let w: CGFloat = proxy.size.width, h: CGFloat = proxy.size.height
            ZStack(alignment: .topLeading) {
                Color(argb: 0xFF8EC5F5)
                PupCrop(name: dark ? "home_pup_night" : "home_pup_track",
                        src: dark ? CGRect(x: 0, y: 0, width: 941, height: 700) : CGRect(x: 0, y: 1225, width: 941, height: 447))
                    .scaledToFill().frame(width: w, height: h).clipped()
                RunV3Confetti().frame(width: w, height: h * 0.5)
                arch(w: w, h: h, accent: accent)
                let pup: CGFloat = min(w * 0.42, h * 0.36)
                RunPupFace(size: pup, ring: .white).offset(x: (w - pup) / 2, y: h - h * 0.12 - pup)
                faces(w: w, h: h)
                RunV3ModeChip(mode: mode, crewName: crewName, crewModeKnown: crewModeKnown, paused: true).padding(14)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30))
    }

    private func arch(w: CGFloat, h: CGFloat, accent: Color) -> some View {
        let archTop: CGFloat = h * 0.27
        let archW: CGFloat = w * 0.76
        let postBottom: CGFloat = h * 0.86
        let postH: CGFloat = max(0, postBottom - archTop - 30)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6).fill(.white).frame(width: 12, height: postH).offset(x: (w - archW) / 2 + 2, y: archTop + 30)
            RoundedRectangle(cornerRadius: 6).fill(.white).frame(width: 12, height: postH).offset(x: (w + archW) / 2 - 14, y: archTop + 30)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(RunV3Text.kmShort(goalKm)).font(StepUpFont.number(40)).foregroundStyle(.white)
                Text(verbatim: "km").font(StepUpFont.sans(20, .bold)).foregroundStyle(.white)
            }
            .frame(width: archW, height: 62)
            .background(
                RoundedRectangle(cornerRadius: 31).fill(accent)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.black.opacity(0.16)).frame(height: 6) }
                    .clipShape(RoundedRectangle(cornerRadius: 31))
            )
            .offset(x: (w - archW) / 2, y: archTop)
        }
    }

    private func faces(w: CGFloat, h: CGFloat) -> some View {
        let spots: [(CGFloat, CGFloat)] = [(-0.36, 0.80), (0.36, 0.72), (0.30, 0.86), (-0.30, 0.66)]
        let s: CGFloat = w * 0.17
        let shown = Array(others.prefix(spots.count).enumerated())
        return ZStack(alignment: .topLeading) {
            ForEach(shown, id: \.offset) { i, r in
                RunV3FaceDot(id: r.id, size: s).offset(x: w / 2 + w * spots[i].0 - s / 2, y: h * spots[i].1 - s / 2)
            }
        }
    }

    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(StepUpFont.number(40)).foregroundStyle(StepUpColors.label).lineLimit(1)
            Text(caption).font(StepUpFont.sans(14, .regular)).foregroundStyle(StepUpColors.secondaryLabel)
        }
    }
}

/// 색종이 — 늘 같은 자리(씨앗 고정)
struct RunV3Confetti: View {
    var body: some View {
        Canvas { context, size in
            let colors: [UInt32] = [0xFFFF6B6B, 0xFFFFC93C, 0xFF3DDC97, 0xFF7B5CFF, 0xFF2A55E6, 0xFFFF9F43]
            var rnd = RunV3Seeded(seed: 7)
            for i in 0..<34 {
                let x = CGFloat(rnd.next()) * size.width
                let y = size.height * (0.12 + CGFloat(rnd.next()) * 0.7)
                let angle = Angle.degrees(Double(rnd.next()) * 120 - 60)
                var piece = context
                piece.translateBy(x: x, y: y)
                piece.rotate(by: angle)
                piece.fill(Path(roundedRect: CGRect(x: -4.5, y: -7.5, width: 9, height: 15), cornerRadius: 3),
                           with: .color(Color(argb: colors[i % colors.count])))
            }
        }
        .allowsHitTesting(false)
    }
}

/// 자바 `java.util.Random` 과 같은 수(안드로이드 색종이 자리 그대로)
struct RunV3Seeded {
    private var seed: Int64

    init(seed: Int64) { self.seed = (seed ^ 0x5DEECE66D) & ((1 << 48) - 1) }

    mutating func next() -> Float {
        seed = (seed &* 0x5DEECE66D &+ 0xB) & ((1 << 48) - 1)
        let bits = Int32(truncatingIfNeeded: seed >> (48 - 24))
        return Float(bits) / Float(1 << 24)
    }
}

// MARK: - 마칠까요(모임 러닝)

/// CR12 — 크루 달리기: 내 러닝을 마칠까요?(안드로이드 `CrewFinishSheetContent`) — 역할마다 실제로 일어나는 일만 적는다
struct RunCrewFinishSheet: View {
    enum End { case host, member, alone }
    let end: End
    let distance: String
    let time: String
    let pace: String
    let onSave: () -> Void
    let onContinue: () -> Void

    var body: some View {
        RunSheetPanel(onClose: onContinue) {
            RunSheetText(L("run_crew_finish_title"), body: L(bodyKey))
            Spacer().frame(height: 14)
            RunStatRow(stats: [
                RunStat(label: L("run_label_distance"), value: distance, unit: "km", tag: "run-end-distance"),
                RunStat(label: L("stat_time"), value: time, tag: "run-end-time"),
                RunStat(label: L("run_label_pace"), value: pace, tag: "run-end-pace"),
            ], framed: true, valueSize: 26)
            if end != .alone {
                Spacer().frame(height: 14)
                Text(L(end == .host ? "run_crew_end_host_note" : "run_crew_end_member_note")).runText(13.5, .regular, height: 1.45)
                    .foregroundStyle(RunTone.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(RunTone.inset))
                    .accessibilityIdentifier("run-crew-end-note")
            }
            Spacer().frame(height: 10)
            Text(L("run_crew_end_paused")).runText(13, .medium).foregroundStyle(RunTone.label).frame(maxWidth: .infinity, alignment: .leading)
            Text(L("crew_finish_once")).runText(13, .semibold).foregroundStyle(RunTone.text).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
                .accessibilityIdentifier("run-crew-end-once")
            Spacer().frame(height: 14)
            PrimaryButton(title: L("run_free_save_finish"), arrow: false, action: onSave).accessibilityIdentifier("run-end-save")
            Spacer().frame(height: 10)
            SecondaryButton(title: L("run_continue"), action: onContinue).accessibilityIdentifier("run-end-continue")
        }
        .fitSheet()
        .accessibilityIdentifier("run-end-dialog")
    }

    private var bodyKey: String {
        switch end {
        case .host: return "run_crew_end_host"
        case .member: return "run_crew_end_member"
        case .alone: return "run_crew_end_alone"
        }
    }
}

/// 기록 카드 무늬(안드로이드 `cardPattern`) — 파랑은 옅은 사선, 크루는 점, 번개는 오른쪽에 큰 번개 하나 더
struct RunV3CardPattern: View {
    let mode: RunV3Mode

    var body: some View {
        Canvas { context, size in
            if mode.crew {
                dots(context, size)
            } else {
                stripes(context, size)
                if mode == .flash { bolt(context, size) }
            }
        }
        .allowsHitTesting(false)
    }

    private func dots(_ context: GraphicsContext, _ size: CGSize) {
        let step: CGFloat = 22, r: CGFloat = 2.6
        var y: CGFloat = step / 2
        var row = 0
        while y < size.height {
            var x: CGFloat = row % 2 == 0 ? step / 2 : step
            while x < size.width {
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.10)))
                x += step
            }
            y += step
            row += 1
        }
    }

    private func stripes(_ context: GraphicsContext, _ size: CGSize) {
        var x: CGFloat = -size.height
        while x < size.width + size.height {
            var line = Path()
            line.move(to: CGPoint(x: x, y: size.height))
            line.addLine(to: CGPoint(x: x + size.height, y: 0))
            context.stroke(line, with: .color(.white.opacity(0.06)), lineWidth: 13)
            x += 30
        }
    }

    private func bolt(_ context: GraphicsContext, _ size: CGSize) {
        let h: CGFloat = size.height * 1.1
        let left: CGFloat = size.width - h * 0.55
        let top: CGFloat = -size.height * 0.05
        var p = Path()
        p.move(to: CGPoint(x: left + h * 0.42, y: top))
        p.addLine(to: CGPoint(x: left + h * 0.08, y: top + h * 0.56))
        p.addLine(to: CGPoint(x: left + h * 0.30, y: top + h * 0.56))
        p.addLine(to: CGPoint(x: left + h * 0.16, y: top + h))
        p.addLine(to: CGPoint(x: left + h * 0.52, y: top + h * 0.40))
        p.addLine(to: CGPoint(x: left + h * 0.30, y: top + h * 0.40))
        p.closeSubpath()
        context.fill(p, with: .color(.white.opacity(0.08)))
    }
}

// MARK: - 값 만들기(안드로이드 WalkScreen `runV3Prep`)

/// 모임 러닝의 화면 값 — 지금 러닝 모임(`RunGroupTag`)과 대기실 상태(`PartyStateRow`)에서 만든다
enum RunV3GroupPrep {
    /// 이 러닝의 방과 이어져 있다(안드로이드 `CrewLink.Linked`)
    static func linked(group: RunGroupTag, phaseRunning: Bool, partyId: Int64?, state: PartyStateRow?) -> Bool {
        phaseRunning && partyId == group.partyId && state != nil
    }

    static func mode(group: RunGroupTag, linked: Bool, state: PartyStateRow?) -> RunV3Mode {
        if group.kind == .flash { return .flash }
        return linked && state?.isRemote == false ? .crewMeet : .crewRemote
    }

    /// 방의 코스 거리(0 이면 없음)
    static func courseKm(_ state: PartyStateRow?) -> Double? { state?.courseKm.flatMap { $0 > 0 ? $0 : nil } }

    /// 크루 체력 — 남은 / 전체(안드로이드 `CrewRunMath.fraction`), 모르면 nil
    static func poolFraction(_ pool: CrewPoolRow?) -> Double? {
        guard let pool, let total = pool.total else { return nil }
        guard total > 0 else { return 0 }
        return min(1, max(0, (pool.remaining ?? 0) / total))
    }

    static func poolEmpty(_ pool: CrewPoolRow?) -> Bool {
        guard let pool else { return false }
        return pool.exhausted == true || (pool.total ?? 0) <= 0 || (pool.remaining ?? 0) <= 0
    }

    static func ui(group: RunGroupTag, linked: Bool, state: PartyStateRow?, myKm: Double?, runGoalKm: Double, pool: CrewPoolRow?) -> RunV3GroupUi {
        let kind: RunV3Mode = Self.mode(group: group, linked: linked, state: state)
        let people: [PartyMemberRow] = linked ? (state?.people ?? []) : []
        let me = people.first(where: \.me)
        let others = people.filter { !$0.me }
        let course = courseKm(state)
        let myGoal: Double = me?.goalKm.map(Double.init) ?? course ?? runGoalKm
        let shared: Double = course ?? me?.goalKm.map(Double.init) ?? runGoalKm
        let meRunner = RunV3Runner(id: me?.userId ?? "me", name: me?.name ?? "", km: myKm, goalKm: kind == .flash ? myGoal : shared, me: true)
        let track: RunV3Track
        switch kind {
        case .flash:
            let rest = others.map { RunV3Runner(id: $0.userId, name: $0.name ?? "", km: $0.km, goalKm: $0.goalKm.map(Double.init) ?? course) }
            track = .goals(runners: [meRunner] + rest, ownGoals: true, sharedGoalKm: nil)
        case .crewMeet:
            let rest = others.map { RunV3Runner(id: $0.userId, name: $0.name ?? "", km: $0.km, goalKm: nil) }
            track = .pack(count: max(others.count + 1, group.partySize), km: myKm, courseKm: shared, others: rest)
        case .crewRemote, .solo:
            let rest = others.filter { $0.km != nil }.map { RunV3Runner(id: $0.userId, name: $0.name ?? "", km: $0.km, goalKm: shared) }
            track = .goals(runners: [meRunner] + rest, ownGoals: false, sharedGoalKm: shared)
        }
        let crew = kind.crew
        return RunV3GroupUi(
            mode: kind,
            crewName: group.title,
            crewModeKnown: !crew || linked,
            track: track,
            pool: crew ? poolFraction(pool) : nil,
            poolEmpty: crew && poolEmpty(pool),
            lockGoal: myKm.map { RunV3LockGoal(km: $0, goal: kind == .flash ? myGoal : shared) }
        )
    }

    /// 도착 거리 — 번개는 대기실에서 고른 내 거리, 크루 만나서는 코스(안드로이드 `arrivalGoal`)
    static func arrivalGoal(mode: RunV3Mode, state: PartyStateRow?) -> Double? {
        switch mode {
        case .flash: return state?.me?.goalKm.flatMap { $0 > 0 ? Double($0) : nil }
        case .crewMeet: return courseKm(state)
        default: return nil
        }
    }

    /// 지도 위 같이 달리는 사람 — 이어져 있는 동안, 서버가 자리를 보낸 사람만
    static func peers(linked: Bool, state: PartyStateRow?) -> [RunMapPeer] {
        guard linked, let state else { return [] }
        return state.people.compactMap { m in
            guard !m.me, let lat = m.lat, let lng = m.lng else { return nil }
            return RunMapPeer(point: GeoPoint(lat: lat, lng: lng), name: m.name ?? "")
        }
    }
}
