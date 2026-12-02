import SwiftUI

// 크루 관리(안드로이드 `crew/CrewManageScreens.kt` U3_크루_관리) — 크루 카드 · 가입 신청 · 멤버 관리 · 크루 소개 수정 · 모임 정보 수정 · 모집 설정 · 주간 목표 · 크루 운영 설정.

/// 크루 관리 그림
struct CrewManageV3Content: View {
    let card: CrewCardV3Row
    let requests: Int
    var onBack: () -> Void = {}
    var onRequests: () -> Void = {}
    var onMembers: () -> Void = {}
    var onProfile: () -> Void = {}
    var onRunning: () -> Void = {}
    var onRecruit: () -> Void = {}
    var onGoal: () -> Void = {}
    var onSettings: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            CrewV3TopBar(title: L("crew_manage_title"), onBack: onBack) { EmptyView() }
            ScrollView {
                VStack(spacing: 0) {
                    CrewV3Card {
                        HStack(spacing: 18) {
                            CrewEmblem(monogram: card.name, color: CrewV3.emblem(card.bg), size: 76)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card.name).v3Text(24, ink.label, .extraBold).lineLimit(1)
                                Text(joinShownV3([card.area ?? "", L("crew3_leader_is", card.leaderName ?? "")])).v3Text(16, ink.sub).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(16)
                    }
                    .padding(.top, 8)
                    VStack(spacing: 0) {
                        row(L("crew_manage_requests"), requests > 0 ? L("crew_count_cases", requests) : "", onRequests, ink)
                        row(L("crew_manage_members"), L("crewhome_menu_count", card.members), onMembers, ink)
                        row(L("crew_manage_profile"), "", onProfile, ink)
                        row(L("crew_manage_running"), "", onRunning, ink)
                        row(L("crew_manage_recruit"), L(card.isRecruiting ? "crew3_recruiting" : "crew_recruit_paused"), onRecruit, ink)
                        row(L("crew_manage_goal"), card.weeklyGoalKm.map { "\($0)km" } ?? "", onGoal, ink)
                        row(L("crew_manage_settings"), "", onSettings, ink)
                    }
                    .padding(.top, 24)
                }
                .padding(.horizontal, 16)
            }
        }
        .background(ink.screen)
        .accessibilityIdentifier("crew-manage")
    }

    private func row(_ title: String, _ value: String, _ action: @escaping () -> Void, _ ink: CrewV3Ink) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text(title).v3Text(18, ink.label, .bold)
                    Spacer(minLength: 0)
                    if !value.isEmpty { Text(value).v3Text(17, StepUpColors.accentText, .semibold) }
                    Image(systemName: "chevron.right").font(.system(size: 16, weight: .bold)).foregroundStyle(ink.label)
                }
                .frame(minHeight: 72)
                Rectangle().fill(ink.line).frame(height: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 크루 관리 — 서버 값(`crew_feed` 한 장)을 붙이고 각 줄을 연다
struct CrewManageV3Screen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String
    let onRoute: (TogetherRoute) -> Void

    @State private var card: CrewCardV3Row?
    @State private var sheet: String?
    @State private var goalText = ""
    @State private var busy = false
    @State private var dissolveAsk = false

    var body: some View {
        Group {
            if let card {
                CrewManageV3Content(
                    card: card, requests: feed.crew(crewId)?.pendingCount ?? 0, onBack: { dismiss() },
                    onRequests: { onRoute(.crewRequestsV3(crewId)) }, onMembers: { onRoute(.crewMembers(crewId)) },
                    onProfile: { onRoute(.crewEditProfile(crewId)) }, onRunning: { onRoute(.crewEditRunning(crewId)) },
                    onRecruit: { sheet = "recruit" }, onGoal: { goalText = card.weeklyGoalKm.map(String.init) ?? ""; sheet = "goal" },
                    onSettings: { sheet = "settings" })
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .sheet(item: Binding(get: { sheet.map(Key.init) }, set: { sheet = $0?.id })) { key in
            sheetView(key.id).fitSheet()
        }
        .confirmationDialog(L("crew_dissolve_title", card?.name ?? ""), isPresented: $dissolveAsk, titleVisibility: .visible) {
            Button(L("crew_settings_dissolve"), role: .destructive) {
                Task {
                    try? await model.together.server.crewDissolve(crewId)
                    await feed.refreshCrews()
                    dismiss()
                }
            }
            Button(L("common_cancel"), role: .cancel) {}
        } message: { Text(L("crew_dissolve_body")) }
    }

    private struct Key: Identifiable { let id: String }

    @ViewBuilder private func sheetView(_ id: String) -> some View {
        let ink = CrewV3Ink.light
        switch id {
        case "recruit":
            RunSheetPanel(onClose: { sheet = nil }) {
                VStack(spacing: 12) {
                    Text(L("crew_manage_recruit")).v3Text(21, RunTone.text, .extraBold).frame(maxWidth: .infinity, alignment: .leading)
                    PrimaryButton(title: L("crew3_recruiting"), state: busy ? .loading : .idle, arrow: false) { Task { await setRecruit(true) } }
                    SecondaryButton(title: L("crew_recruit_paused"), enabled: !busy) { Task { await setRecruit(false) } }
                }
            }
        case "goal":
            RunSheetPanel(onClose: { sheet = nil }) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L("crew_goal_edit_title")).v3Text(21, RunTone.text, .extraBold)
                    Text(L("crew_goal_edit_sub")).v3Text(15, RunTone.label)
                    TextField(L("crew_goal_field"), text: $goalText).keyboardType(.numberPad)
                        .font(StepUpFont.number(32)).padding(16)
                        .background(RoundedRectangle(cornerRadius: 18).fill(StepUpColors.fill))
                    Text(L("crew_goal_edit_note")).v3Text(13, ink.sub)
                    PrimaryButton(title: L("crew_goal_apply"), state: (Int(goalText) ?? 0) >= 1 ? (busy ? .loading : .idle) : .disabled, arrow: false) {
                        Task { await setGoal(Int(goalText) ?? 0) }
                    }
                }
            }
        default:
            RunSheetPanel(onClose: { sheet = nil }) {
                VStack(spacing: 12) {
                    Text(L("crew_manage_settings")).v3Text(21, RunTone.text, .extraBold).frame(maxWidth: .infinity, alignment: .leading)
                    SecondaryButton(title: L("crew_manage_members")) { sheet = nil; onRoute(.crewMembers(crewId)) }
                    Button { sheet = nil; dissolveAsk = true } label: {
                        Text(L("crew_settings_dissolve")).v3Text(17, .white, .bold).frame(maxWidth: .infinity, minHeight: 54)
                            .background(Capsule().fill(tvHex(0xFFE5484D)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func load() async {
        card = try? await model.together.server.crewCard(crewId)
    }

    private func setRecruit(_ open: Bool) async {
        busy = true
        do { try await model.together.server.crewSetRecruiting(crewId, open: open); sheet = nil } catch { feed.noticeKey = "crew_notice_failed" }
        busy = false
        await load()
        await feed.refreshCrews()
    }

    private func setGoal(_ km: Int) async {
        guard km >= 1 else { return }
        busy = true
        do { try await model.together.server.crewSetGoal(crewId, km: km); sheet = nil } catch { feed.noticeKey = "crew_notice_failed" }
        busy = false
        await load()
    }
}

extension CrewV3Ink {
    static var light: CrewV3Ink { .of(.light) }
}
