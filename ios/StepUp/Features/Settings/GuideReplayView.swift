import SwiftUI

/// 앱 사용 안내 — 한 장짜리 다시 보기(안드로이드 `GuideReplayScreen` · 시작·로그인·첫 사용 v1 시안 20).
/// 도움말과 문의의 "러닝, 신발, 내 정보 안내를 한 장으로 다시 봐요." 줄이 연다. 아래 "러닝 홈으로"는 러닝 탭으로 간다.
struct GuideReplayView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GuideReplayContent(onBack: { dismiss() }, onRunHome: {
            NotificationCenter.default.post(name: .stepUpOpenTab, object: "run")
        })
    }
}

struct GuideReplayContent: View {
    var onBack: () -> Void = {}
    var onRunHome: () -> Void = {}

    /// 아래 탭 셋(러닝 · 신발 · 내 정보) — 이름 · 그림은 아래 탭과 같다
    private static let rows: [(icon: String, title: String, body: String)] = [
        ("figure.run", "tab_run", "onb_replay_run_body"),
        ("shoe.fill", "tab_customize", "onb_replay_shoes_body"),
        ("person.fill", "tab_me", "onb_replay_me_body"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            // "← 앱 사용 안내"(높이 56, 좌우 4)
            HStack(spacing: 0) {
                Button(action: onBack) {
                    Image(systemName: "arrow.left").font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(RunTone.text).frame(width: 48, height: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("cd_back"))
                Text(L("set_guide")).runText(21, .extraBold).foregroundStyle(RunTone.text).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 56)
            .padding(.horizontal, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("onb_replay_headline")).font(StepUpFont.sans(38, .extraBold)).tracking(38 * -0.03)
                        .lineSpacing(38 * 0.08).foregroundStyle(RunTone.text)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 24)
                    Text(L("onb_replay_subtitle")).runText(17, .medium, height: 1.45).foregroundStyle(RunTone.cobaltText)
                        .padding(.top, 14)
                    rule.padding(.top, 32)
                    ForEach(Array(Self.rows.enumerated()), id: \.offset) { _, row in
                        guideRow(icon: row.icon, title: L(row.title), body: L(row.body))
                        rule
                    }
                    Text(L("onb_replay_permission_note")).runText(15, .medium, height: 1.5).foregroundStyle(RunTone.label)
                        .padding(.top, 36)
                        .padding(.bottom, 24)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
            }
            .scrollIndicators(.hidden)
            PrimaryButton(title: L("onb_replay_home"), action: onRunHome)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .accessibilityIdentifier("guide-replay-home")
        }
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var rule: some View {
        Rectangle().fill(RunTone.panelEdge).frame(height: 1)
    }

    /// 다시 보기 — 바탕 없는 선 그림(38) · 이름(19 Bold) · 한 줄(15 Medium), 위아래 22 · 사이 24
    private func guideRow(icon: String, title: String, body: String) -> some View {
        HStack(spacing: 24) {
            Image(systemName: icon).font(.system(size: 32, weight: .regular)).foregroundStyle(RunTone.label)
                .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).runText(19, .bold, height: 1.3).foregroundStyle(RunTone.text)
                Text(body).runText(15, .medium, height: 1.45).foregroundStyle(RunTone.label)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 22)
        .accessibilityElement(children: .combine)
    }
}
