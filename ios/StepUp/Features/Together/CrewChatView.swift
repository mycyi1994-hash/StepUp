import SwiftUI
import UIKit

/// 크루 채팅 — 글과 "내 러닝 기록 보내기"만(안드로이드 2026-12-01 — 갤러리 · 카메라 없음, 사진은 앱이 그린 기록 카드뿐).
/// 방은 4초마다 `crew_chat_sync` 로 따라오고(바뀐 판만), 보낸 메시지는 요청 번호로 한 번만 저장된다.
struct CrewChatView: View {
    @Environment(AppModel.self) private var model
    let feed: TogetherFeed
    let crewId: String

    @State private var messages: [ChatMessageRow] = []
    @State private var lastRev: Int64?
    @State private var loaded = false
    @State private var failed = false
    @State private var ended = false
    @State private var draft = ""
    /// 보내는 글의 요청 번호 — 답을 잃고 다시 보내도 메시지는 하나
    @State private var clientId = UUID().uuidString
    @State private var sending = false
    @State private var picking = false
    @State private var images: [Int64: UIImage] = [:]
    @State private var readSeq: Int64 = 0

    private var me: String? { model.together.server.currentUserID?.lowercased() }

    var body: some View {
        Group {
            if ended {
                VStack(spacing: 8) {
                    Text(L("chat_ended_title")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
                    Text(L("chat_ended_body")).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.center)
                }
                .padding(StepUpMetrics.gutter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            if failed && !loaded {
                                RetryRow(titleKey: "chat_error_title") { Task { await sync() } }
                            } else if loaded && messages.isEmpty {
                                Text(L("chat_list_empty_line"))
                                    .stepUpText(StepUpType.rowSubtitle)
                                    .foregroundStyle(StepUpColors.secondaryLabel)
                            }
                            ForEach(messages) { message in
                                bubble(message).id(message.id)
                            }
                        }
                        .padding(.horizontal, StepUpMetrics.gutter)
                        .padding(.vertical, 12)
                    }
                    .onChange(of: messages.last?.id) { _, last in
                        if let last { withAnimation { proxy.scrollTo(last, anchor: .bottom) } }
                    }
                }
                .safeAreaInset(edge: .bottom) { inputBar }
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(feed.crew(crewId)?.name ?? L("crewhome_chat"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $picking) {
            ChatRecordPicker { image in await sendImage(image) }
        }
        .task {
            // 화면이 떠 있는 동안만 따라온다
            while !Task.isCancelled {
                await sync()
                if ended { return }
                try? await Task.sleep(for: .milliseconds(Int(ChatRules.pollMs)))
            }
        }
    }

    // MARK: - 줄

    @ViewBuilder private func bubble(_ message: ChatMessageRow) -> some View {
        if message.isEvent {
            if let line = ChatRules.eventLine(message) {
                Text(line)
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(maxWidth: .infinity)
            }
        } else {
            let mine = message.authorId?.lowercased() == me
            VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                if !mine {
                    Text(ChatRules.author(message)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                }
                if let key = ChatRules.stateKey(message) {
                    Text(L(key))
                        .stepUpText(StepUpType.rowSubtitle)
                        .italic()
                        .foregroundStyle(StepUpColors.tertiaryLabel)
                } else {
                    if message.isImage {
                        Group {
                            if let image = images[message.id] {
                                Image(uiImage: image).resizable().scaledToFit()
                            } else {
                                RoundedRectangle(cornerRadius: 12).fill(StepUpColors.fill)
                                    .aspectRatio(4.0 / 5.0, contentMode: .fit)
                                    .overlay(ProgressView())
                                    .task { await loadImage(message.id) }
                            }
                        }
                        .frame(maxWidth: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .accessibilityLabel(L("chat_attach_title"))
                    }
                    if let body = message.body, !body.isEmpty {
                        Text(body)
                            .stepUpText(StepUpType.body)
                            .foregroundStyle(mine ? StepUpColors.onPrimary : StepUpColors.label)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 16).fill(mine ? StepUpColors.primary : StepUpColors.card))
                            .textSelection(.enabled)
                    }
                }
                Text(TogetherTime.clock(message.createdMs))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.tertiaryLabel)
            }
            .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            Button { picking = true } label: {
                Image(systemName: "figure.run.square.stack").font(.system(size: 22))
            }
            .accessibilityLabel(L("chat_attach_title"))
            .disabled(sending)
            TextField(L("chat_input_hint"), text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).fill(StepUpColors.fill))
            Button { Task { await sendText() } } label: {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 30))
            }
            .accessibilityLabel(L("chat_send"))
            .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .foregroundStyle(StepUpColors.primary)
        .padding(.horizontal, StepUpMetrics.gutter)
        .padding(.vertical, 8)
        .background(StepUpColors.background)
    }

    // MARK: - 서버

    private func sync() async {
        do {
            let row = try await model.together.server.chatSync(crewId, sinceRev: lastRev)
            let reset = row.reset ?? (lastRev == nil)
            messages = ChatRules.merge(messages, row.messages ?? [], reset: reset)
            if let rev = row.lastRev { lastRev = rev }
            loaded = true
            failed = false
            if let top = messages.last?.seq, top > readSeq {
                readSeq = top
                try? await model.together.server.chatRead(crewId, seq: top)
            }
        } catch let failure as TogetherServer.Failure where failure.rejected && failure.message.contains("chat_not_member") {
            ended = true
        } catch {
            failed = true
        }
    }

    private func sendText() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        sending = true
        defer { sending = false }
        do {
            let row = try await model.together.server.chatSend(crewId, clientId: clientId, body: text, image: nil)
            messages = ChatRules.merge(messages, [row], reset: false)
            draft = ""
            clientId = UUID().uuidString
        } catch {
            feed.noticeKey = "chat_action_error"
        }
    }

    /// 기록 카드 보내기 — 됐으면 true(고르는 창이 닫힌다)
    private func sendImage(_ image: UIImage) async -> Bool {
        guard let data = ChatPhotoEncoder.base64(image) else {
            feed.noticeKey = "share_card_failed"
            return false
        }
        sending = true
        defer { sending = false }
        do {
            let row = try await model.together.server.chatSend(crewId, clientId: UUID().uuidString, body: "", image: data)
            images[row.id] = image
            messages = ChatRules.merge(messages, [row], reset: false)
            return true
        } catch {
            feed.noticeKey = "chat_photo_error_title"
            return false
        }
    }

    private func loadImage(_ id: Int64) async {
        guard images[id] == nil,
              let text = try? await model.together.server.chatImage(id),
              let data = Data(base64Encoded: text), let image = UIImage(data: data) else { return }
        images[id] = image
    }
}

/// 채팅 사진 모양 — JPEG base64, 긴 변 1080 부터 줄이며 180,000자 안(안드로이드 `encodePhoto`)
enum ChatPhotoEncoder {
    static func base64(_ image: UIImage) -> String? {
        var side: CGFloat = 1080
        while side >= 480 {
            let longest = max(image.size.width * image.scale, image.size.height * image.scale)
            let scale = min(1, side / max(1, longest))
            let size = CGSize(width: max(1, (image.size.width * image.scale * scale).rounded()),
                              height: max(1, (image.size.height * image.scale * scale).rounded()))
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            format.opaque = true
            let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            var quality: CGFloat = 0.84
            while quality >= 0.46 {
                if let jpeg = resized.jpegData(compressionQuality: quality) {
                    let text = jpeg.base64EncodedString()
                    if text.count <= ChatRules.photoMaxBase64 { return text }
                }
                quality -= 0.12
            }
            side -= 240
        }
        return nil
    }
}

/// 내 러닝 기록 고르기 → 기록 카드 미리보기 → 보내기(최근 30개)
struct ChatRecordPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onSend: (UIImage) async -> Bool

    @State private var picked: SavedRun?
    @State private var sending = false

    var body: some View {
        NavigationStack {
            Group {
                if let picked {
                    ScrollView {
                        VStack(spacing: 16) {
                            RunRecordCard(run: picked)
                                .frame(width: 320, height: 400)
                                .clipShape(RoundedRectangle(cornerRadius: 20))
                            Text(L("chat_preview_count")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                        }
                        .padding(StepUpMetrics.gutter)
                    }
                    .safeAreaInset(edge: .bottom) {
                        PrimaryButton(title: L("chat_preview_send"), state: sending ? .loading : .idle, arrow: false) {
                            send(picked)
                        }
                        .padding(.horizontal, StepUpMetrics.gutter)
                        .padding(.bottom, 8)
                    }
                } else {
                    List {
                        Text(L("chat_attach_note")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                        let runs = Array(model.run.myRuns.prefix(30))
                        if runs.isEmpty {
                            Text(L("chat_record_empty")).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                        }
                        ForEach(runs) { run in
                            Button { picked = run } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("chat_record_line", String(format: "%.2f", run.distanceMeters / 1000), RunClockText.text(seconds: run.elapsedSec)))
                                        .stepUpText(StepUpType.rowTitle)
                                        .foregroundStyle(StepUpColors.label)
                                    Text(TogetherTime.dateTime(run.startedAt))
                                        .stepUpText(StepUpType.caption)
                                        .foregroundStyle(StepUpColors.secondaryLabel)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(L(picked == nil ? "chat_attach_title" : "chat_preview_bar"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("common_cancel")) {
                        if picked != nil { picked = nil } else { dismiss() }
                    }
                }
            }
        }
    }

    private func send(_ run: SavedRun) {
        let renderer = ImageRenderer(content: RunRecordCard(run: run).frame(width: 540, height: 675))
        renderer.scale = 1
        guard let image = renderer.uiImage else { return }
        sending = true
        Task {
            if await onSend(image) { dismiss() }
            sending = false
        }
    }
}

/// 러닝 기록 카드 — 거리 · 시간 · 페이스 · 날짜(서버가 확인하기 전 SUP 금액은 넣지 않는다)
struct RunRecordCard: View {
    let run: SavedRun

    var body: some View {
        let km = run.distanceMeters / 1000
        GeometryReader { geo in
            let unit = geo.size.width / 320
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(red: 0.03, green: 0.07, blue: 0.16), Color(red: 0.07, green: 0.30, blue: 0.85)],
                               startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 14 * unit) {
                    Text("StepUP")
                        .font(StepUpFont.sans(22 * unit, .black))
                        .italic()
                        .foregroundStyle(.white)
                    Text(dateText)
                        .font(StepUpFont.sans(13 * unit, .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Text(L("share_card_distance"))
                        .font(StepUpFont.sans(13 * unit, .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Text(String(format: "%.2f km", km))
                        .font(StepUpFont.number(64 * unit))
                        .foregroundStyle(.white)
                    HStack(spacing: 24 * unit) {
                        stat(L("share_card_time"), RunClockText.text(seconds: run.elapsedSec), unit)
                        stat(L("share_card_pace"), RunPace.text(secPerKm: RunPace.secPerKm(seconds: run.elapsedSec, meters: run.distanceMeters)), unit)
                        stat(L("share_card_steps"), "\(run.countedSteps)", unit)
                    }
                    Text(L("share_card_footer"))
                        .font(StepUpFont.sans(11 * unit, .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(24 * unit)
            }
        }
    }

    private var dateText: String { TogetherTime.dateTime(run.startedAt) }

    private func stat(_ title: String, _ value: String, _ unit: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2 * unit) {
            Text(title).font(StepUpFont.sans(11 * unit, .medium)).foregroundStyle(.white.opacity(0.75))
            Text(value).font(StepUpFont.number(22 * unit)).foregroundStyle(.white)
        }
    }
}
