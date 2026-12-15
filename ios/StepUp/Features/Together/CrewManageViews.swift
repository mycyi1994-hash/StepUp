import SwiftUI

/// 크루 얼굴 — 색 바탕 위 이름 첫 글자(안드로이드 `CrewImageFace` 의 기본 이미지)
struct CrewFace: View {
    let name: String
    let bg: Int
    var size: CGFloat = 44

    var body: some View {
        CrewEmblem(monogram: name.trimmingCharacters(in: .whitespaces), color: CrewV3.emblem(bg), size: size)
    }
}

// MARK: - 크루 만들기

/// 크루 만들기 — 색 · 이름 · 소개 · 가입 방식(안드로이드 `CrewMakeV3Screen` · `CrewMakeV3Content` 를 한 줄씩). 만들면 그 크루 홈으로
struct CrewMakeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let feed: TogetherFeed
    let onCreated: (String) -> Void

    @State private var bg = 0
    @State private var name = ""
    @State private var intro = ""
    @State private var open = true
    @State private var busy = false
    @State private var failedKey: String?
    /// 만든 크루 — 가입 방식을 보내지 못했으면 다시 누를 때 크루를 다시 만들지 않고 가입 방식만
    @State private var created: String?
    /// 요청 번호 — 답을 잃고 다시 눌러도 크루는 하나
    @State private var clientKey = UUID().uuidString

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        VStack(spacing: 0) {
            CrewV3Top(title: L("crew3_make"), onBack: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // 미리보기 — 크루 보기의 머리와 같은 모양
                    CrewV3Card {
                        CrewCoverV3(name: name.isEmpty ? " " : name, bg: bg, height: 150, inCard: true)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(name.isEmpty ? L("crew3_make_name_hint") : name)
                                .v3Text(24, name.isEmpty ? ink.faint : ink.label, .extraBold).lineLimit(1)
                            Text(L("crew3_members_n", 1)).v3Text(15, ink.sub)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 18)
                    }
                    CrewV3Label(text: L("crew3_make_color"))
                    CrewV3Card {
                        HStack {
                            ForEach(0..<CrewV3.emblemColors.count, id: \.self) { index in
                                let on = index == bg
                                let color = CrewV3.emblem(index)
                                Button { bg = index } label: {
                                    Circle().fill(color).padding(on ? 6 : 4)
                                        .overlay(Circle().stroke(on ? color : .clear, lineWidth: 3))
                                        .frame(width: 56, height: 56)
                                }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity)
                                .accessibilityLabel("\(L("crew3_make_color")) \(index + 1)")
                                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    CrewV3Label(text: L("crew3_make_name"))
                    makeField($name, hint: L("crew3_make_name_hint"), max: CrewMakeRules.nameMax,
                              counter: "\(name.count)/\(CrewMakeRules.nameMax)", minHeight: 60, single: true, ink: ink)
                    CrewV3Label(text: L("crew3_make_intro"))
                    makeField($intro, hint: L("crew3_make_intro_hint"), max: CrewMakeRules.taglineMax,
                              counter: nil, minHeight: 104, single: false, ink: ink)
                    CrewV3Label(text: L("crew3_join_policy"))
                    HStack(spacing: 0) {
                        policyHalf(L("crew3_join_open"), L("crew3_join_open_sub"), on: open, ink: ink) { open = true }
                        policyHalf(L("crew3_join_approval"), L("crew3_join_approval_sub"), on: !open, ink: ink) { open = false }
                    }
                    .padding(5)
                    .background(RoundedRectangle(cornerRadius: 20).fill(ink.dark ? ink.chip : tvHex(0xFFE9EBF1)))
                    Spacer().frame(height: 12)
                }
                .padding(.horizontal, 16)
            }
            VStack(spacing: 6) {
                if let failedKey {
                    Text(L(failedKey)).v3Text(14, StepUpColors.live, .semibold).frame(maxWidth: .infinity, alignment: .leading)
                }
                PrimaryButton(title: L("crew3_make"), state: busy ? .loading : (CrewMakeRules.nameOk(name) ? .idle : .disabled)) {
                    Task { await create() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .background(ink.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func makeField(_ text: Binding<String>, hint: String, max: Int, counter: String?, minHeight: CGFloat,
                           single: Bool, ink: CrewV3Ink) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        return HStack(alignment: single ? .center : .top, spacing: 8) {
            TextField("", text: text, prompt: Text(hint).foregroundStyle(ink.faint), axis: single ? .horizontal : .vertical)
                .v3Text(18, ink.label, .bold, 1.45)
                .onChange(of: text.wrappedValue) { _, value in if value.count > max { text.wrappedValue = String(value.prefix(max)) } }
                .accessibilityLabel(hint)
            if let counter { Text(counter).v3Text(15, ink.faint) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: single ? .leading : .topLeading)
        .background(ink.card)
        .clipShape(shape)
        .overlay(shape.inset(by: 0.5).stroke(ink.line, lineWidth: 1))
    }

    private func policyHalf(_ title: String, _ sub: String, on: Bool, ink: CrewV3Ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(title).v3Text(17, on ? ink.label : ink.sub, .extraBold)
                Text(sub).v3Text(13, ink.sub)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 16).fill(on ? ink.card : .clear))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
    }

    private func create() async {
        guard !busy, CrewMakeRules.nameOk(name) else { return }
        busy = true
        failedKey = nil
        defer { busy = false }
        let server = model.together.server
        let crewId: String
        if let created {
            crewId = created
        } else {
            do {
                crewId = try await server.crewCreate(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                                     tagline: intro.trimmingCharacters(in: .whitespacesAndNewlines),
                                                     imageBg: bg, clientKey: clientKey)
                created = crewId
            } catch {
                failedKey = "crew3_make_failed"
                return
            }
        }
        // 크루는 승인 후 가입으로 생긴다 — "바로"를 골랐으면 가입 방식을 보낸다(세 번까지)
        if open {
            var ok = false
            for attempt in 0..<3 {
                if attempt > 0 { try? await Task.sleep(for: .seconds(1)) }
                if (try? await server.crewSetJoinPolicy(crewId, open: true)) != nil {
                    ok = true
                    break
                }
            }
            if !ok {
                failedKey = "crew3_make_policy_failed"
                return
            }
        }
        await feed.refreshCrews()
        onCreated(crewId)
    }
}

// MARK: - 크루 관리

/// 크루장 — 가입 신청 검토 · 크루장 넘기기 · 내보내기(안드로이드 크루 관리의 신청 · 멤버)
struct CrewManageView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String

    @State private var requests: [CrewRequestRow] = []
    @State private var roster: [CrewMemberRow] = []
    @State private var requestsFailed = false
    @State private var transferTarget: CrewMemberRow?
    @State private var removeTarget: CrewMemberRow?
    @State private var busy = false

    private var me: String? { model.together.server.currentUserID?.lowercased() }
    private var others: [CrewMemberRow] { roster.filter { $0.userId.lowercased() != me } }

    var body: some View {
        List {
            Section {
                if requestsFailed {
                    RetryRow(titleKey: "crew_requests_failed") { Task { await load() } }
                } else if requests.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("crew_requests_empty_title")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                        Text(L("crew_requests_empty_body")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                    }
                }
                ForEach(requests) { request in
                    HStack {
                        Text(request.name ?? "").stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                        Spacer(minLength: 8)
                        Button(L("crew_reject")) { decide(request, approve: false) }
                            .buttonStyle(.bordered)
                        Button(L("crew_approve")) { decide(request, approve: true) }
                            .buttonStyle(.borderedProminent)
                            .tint(StepUpColors.primary)
                    }
                    .stepUpText(StepUpType.smallButton)
                }
            } header: {
                Text(L("crew_manage_requests")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
            }
            Section {
                if others.isEmpty {
                    Text(L("crew_transfer_none")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                }
                ForEach(others) { member in
                    HStack {
                        Text(member.name ?? "").stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                        Spacer()
                        Menu {
                            Button(L("crew_transfer_row")) { transferTarget = member }
                            Button(L("crew_remove_confirm"), role: .destructive) { removeTarget = member }
                        } label: {
                            Image(systemName: "ellipsis.circle").foregroundStyle(StepUpColors.secondaryLabel)
                        }
                        .accessibilityLabel(L("crew_manage_members"))
                    }
                }
            } header: {
                Text(L("crew_manage_members")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
            }
        }
        .disabled(busy)
        .listStyle(.insetGrouped)
        .navigationTitle(L("crew_manage_title"))
        .confirmationDialog(L("crew_transfer_confirm_title", transferTarget?.name ?? ""),
                            isPresented: Binding(get: { transferTarget != nil }, set: { if !$0 { transferTarget = nil } }),
                            titleVisibility: .visible) {
            Button(L("crew_transfer_confirm")) {
                if let target = transferTarget { transfer(target) }
            }
            Button(L("common_cancel"), role: .cancel) {}
        } message: {
            Text(L("crew_transfer_confirm_body", transferTarget?.name ?? ""))
        }
        .confirmationDialog(L("crew_remove_title", removeTarget?.name ?? ""),
                            isPresented: Binding(get: { removeTarget != nil }, set: { if !$0 { removeTarget = nil } }),
                            titleVisibility: .visible) {
            Button(L("crew_remove_confirm"), role: .destructive) {
                if let target = removeTarget { remove(target) }
            }
            Button(L("common_cancel"), role: .cancel) {}
        } message: {
            Text(L("crew_remove_body", removeTarget?.name ?? ""))
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        let server = model.together.server
        do {
            requests = try await server.crewRequests(crewId)
            requestsFailed = false
        } catch {
            requestsFailed = true
        }
        if let list = try? await server.crewRoster(crewId) { roster = list }
    }

    private func decide(_ request: CrewRequestRow, approve: Bool) {
        busy = true
        Task {
            do {
                try await model.together.server.crewDecide(crewId, userId: request.userId, approve: approve)
                feed.noticeKey = approve ? "crew_notice_approved" : "crew_notice_rejected"
                await feed.refreshCrews()
            } catch {
                feed.noticeKey = "crew_notice_failed"
            }
            await load()
            busy = false
        }
    }

    private func transfer(_ member: CrewMemberRow) {
        busy = true
        Task {
            do {
                try await model.together.server.crewTransferOwner(crewId, userId: member.userId)
                feed.noticeKey = "crew_manage_lost"
                await feed.refreshCrews()
                busy = false
                dismiss()
            } catch {
                feed.noticeKey = "crew_notice_failed"
                busy = false
            }
        }
    }

    private func remove(_ member: CrewMemberRow) {
        busy = true
        Task {
            do {
                try await model.together.server.crewRemoveMember(crewId, userId: member.userId)
                await feed.refreshCrews()
            } catch {
                feed.noticeKey = "crew_notice_failed"
            }
            await load()
            busy = false
        }
    }
}
