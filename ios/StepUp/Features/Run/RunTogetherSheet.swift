import SwiftUI

/// 함께 달리는 사람(안드로이드 CR10 `TogetherSheetContent` · `CrewTogetherSheetContent`) — 트랙 카드를 누르면.
/// 거리는 위치 공유를 켠 사람만(각 폰이 잰 화면용 값 — 보상과 무관), 나머지는 "위치 공유 꺼짐".
/// 다른 사람이 달리는지 멈췄는지는 서버가 알려 주지 않는다 — 내 줄만 달리는 중 · 일시 정지를 적는다.
struct RunTogetherSheet: View {
    let members: [PartyMemberRow]
    let myKm: Double?
    let myPaused: Bool
    let myShare: Bool
    let onShare: (Bool) -> Void
    let onClose: () -> Void

    private var rows: [PartyMemberRow] {
        members.sorted { a, b in a.me != b.me ? a.me : (a.host && !b.host) }
    }

    var body: some View {
        RunSheetPanel(onClose: onClose) {
            Text(L("run_together_sheet_title", members.count)).runText(22, .extraBold).foregroundStyle(RunTone.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("run-together-title")
            Spacer().frame(height: 12)
            ScrollView {
                VStack(spacing: 8) { ForEach(rows) { row($0) } }
            }
            .frame(maxHeight: 420)
            .accessibilityIdentifier("run-together-list")
            Spacer().frame(height: 10)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("run_my_share")).runText(15, .bold).foregroundStyle(RunTone.text)
                    Text(L(myShare ? "run_my_share_on" : "run_my_share_off")).runText(12).foregroundStyle(RunTone.label)
                }
                Spacer(minLength: 0)
                Toggle("", isOn: Binding(get: { myShare }, set: onShare)).labelsHidden().tint(RunTone.cobalt)
                    .accessibilityLabel(L("run_my_share"))
                    .accessibilityIdentifier("run-together-share-toggle")
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .runPanel()
            .accessibilityIdentifier("run-together-share")
            Text(L("run_together_note")).runText(12).foregroundStyle(RunTone.muted).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.top, 8)
            Spacer().frame(height: 12)
            PrimaryButton(title: L("common_confirm"), arrow: false, action: onClose).accessibilityIdentifier("run-together-close")
        }
        .runSheetChrome()
    }

    private func row(_ m: PartyMemberRow) -> some View {
        let km = m.me ? myKm : (m.share == true ? m.km : nil)
        let (status, dot): (String, Color) = {
            if m.me && myPaused { return (L("run_together_paused"), Color(argb: 0xFFF5C33B)) }
            if m.me { return (L("run_together_running"), Color(argb: 0xFF3DDC84)) }
            if m.share == true && m.km != nil { return (L("run_together_in"), Color(argb: 0xFF3DDC84)) }
            return (L("run_together_no_share"), RunTone.muted)
        }()
        let name = m.name ?? ""
        return HStack(spacing: 12) {
            CrewPersonDot(key: m.userId, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(m.me ? L("run_together_me_name", name) : name).runText(16, .bold).foregroundStyle(RunTone.text).lineLimit(1)
                    if m.host {
                        Text(L("run_together_host")).runText(12, .bold).foregroundStyle(RunTone.cobaltText)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Capsule().fill(RunTone.inset))
                    }
                }
                HStack(spacing: 6) {
                    Circle().fill(dot).frame(width: 8, height: 8)
                    Text(status).runText(13, .medium).foregroundStyle(RunTone.label)
                }
            }
            Spacer(minLength: 0)
            if let km {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(String(format: "%.2f", km)).font(StepUpFont.number(24)).foregroundStyle(RunTone.text)
                    Text("km").runText(14, .semibold).foregroundStyle(RunTone.label)
                }
            } else {
                Text("—").runText(18, .bold).foregroundStyle(RunTone.label)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(minHeight: 60)
        .background(RoundedRectangle(cornerRadius: 14).fill(RunTone.panel))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(RunTone.panelEdge, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
