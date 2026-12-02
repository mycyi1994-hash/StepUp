import SwiftUI

/// 크루 얼굴 — 색 바탕 위 이름 첫 글자(안드로이드 `CrewImageFace` 의 기본 이미지)
struct CrewFace: View {
    let name: String
    let bg: Int
    var size: CGFloat = 44

    var body: some View {
        let hex = CrewMakeRules.colors[((bg % CrewMakeRules.colors.count) + CrewMakeRules.colors.count) % CrewMakeRules.colors.count]
        RoundedRectangle(cornerRadius: size * 0.28)
            .fill(Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255))
            .frame(width: size, height: size)
            .overlay(
                Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)))
                    .font(StepUpFont.sans(size * 0.42, .bold))
                    .foregroundStyle(Color(red: 0.91, green: 0.93, blue: 0.90))
            )
            .accessibilityHidden(true)
    }
}

// MARK: - 크루 만들기

/// 크루 만들기 — 색 · 이름 · 소개 · 가입 방식(안드로이드 `CrewMakeV3`). 만들면 그 크루 홈으로
struct CrewMakeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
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
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        CrewFace(name: name.isEmpty ? " " : name, bg: bg, size: 88)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
                Section(L("crew3_make_color")) {
                    HStack(spacing: 12) {
                        ForEach(0..<CrewMakeRules.colors.count, id: \.self) { index in
                            Button { bg = index } label: {
                                CrewFace(name: name.isEmpty ? " " : name, bg: index, size: 52)
                                    .overlay(RoundedRectangle(cornerRadius: 52 * 0.28).stroke(StepUpColors.primary, lineWidth: bg == index ? 3 : 0))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(L("crew3_make_color")) \(index + 1)")
                            .accessibilityAddTraits(bg == index ? .isSelected : [])
                        }
                    }
                }
                Section(L("crew3_make_name")) {
                    TextField(L("crew3_make_name_hint"), text: $name)
                        .onChange(of: name) { _, value in if value.count > CrewMakeRules.nameMax { name = String(value.prefix(CrewMakeRules.nameMax)) } }
                }
                Section(L("crew3_make_intro")) {
                    TextField(L("crew3_make_intro_hint"), text: $intro, axis: .vertical)
                        .lineLimit(2...5)
                        .onChange(of: intro) { _, value in if value.count > CrewMakeRules.taglineMax { intro = String(value.prefix(CrewMakeRules.taglineMax)) } }
                }
                Section(L("crew3_join_policy")) {
                    Picker(L("crew3_join_policy"), selection: $open) {
                        Text(L("crew3_join_open")).tag(true)
                        Text(L("crew3_join_approval")).tag(false)
                    }
                    .pickerStyle(.segmented)
                    Text(L(open ? "crew3_join_open_long" : "crew3_join_approval_long"))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                if let failedKey {
                    Text(L(failedKey)).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.live)
                }
            }
            .disabled(busy)
            .navigationTitle(L("crew3_make"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("common_cancel")) { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: L("crew3_make"), state: busy ? .loading : (CrewMakeRules.nameOk(name) ? .idle : .disabled), arrow: false) {
                    Task { await create() }
                }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.bottom, 8)
            }
        }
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
        dismiss()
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
