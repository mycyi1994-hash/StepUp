import SwiftUI

/// 글쓰기를 열 때 미리 붙일 장소(목록에서 고른 장소) — 한 번 읽으면 비운다(안드로이드 `StoryComposeSeed`)
@MainActor
enum StoryComposeSeed {
    static var place: StoryPlace?

    static func take() -> StoryPlace? {
        defer { place = nil }
        return place
    }
}

/// 동네 이야기 쓰기 · 고치기(안드로이드 `StoryComposeScreen`) — 쓰기 · 장소 선택 · 장소 확인 세 단계, 나갈 때 임시저장을 묻는다
struct StoryComposeView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    var edit: Int64 = 0
    var resume = false
    let onDone: () -> Void

    private enum Step { case write, pick, confirm }

    @State private var model: StoryComposeModel?
    @State private var step = Step.write
    @State private var pickMode = StoryPickMode.nearby
    @State private var pickOnMap = false
    @State private var confirmFromPicker = false
    @State private var quick: StoryPickMode?
    @State private var leaving = false
    @State private var showRuns = false
    @State private var showNoLocation = false
    @State private var locator = StoryLocator()

    var body: some View {
        Group {
            if let model { screen(model) } else { RunTone.screen.ignoresSafeArea() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if model == nil {
                let server = app.together.server
                let store = app.run.store
                let next = StoryComposeModel(server: server, feed: feed, owner: server.currentUserID ?? "",
                                             localRuns: { store.runs() })
                next.activeRun = app.run.engine != nil
                model = next
                await next.start(edit: edit, resume: resume, seed: StoryComposeSeed.take())
            }
        }
    }

    private var origin: StoryOrigin? {
        if let region = StoryRegionStore.load() { return StoryOrigin(point: region.point, label: region.name, manual: true) }
        if locator.allowed, let here = locator.here { return StoryOrigin(point: here, label: "", manual: false) }
        return nil
    }

    private var nearbyOrigin: StoryOrigin? { locator.here.map { StoryOrigin(point: $0, label: "", manual: false) } }

    @ViewBuilder private func screen(_ model: StoryComposeModel) -> some View {
        let course = StoryComposeRules.postableRun(model.card)?.run.route ?? []
        let recent = model.recentPlaces
        let sources = StoryComposeRules.placeSources(model.card, hasRecent: !recent.isEmpty)
        switch step {
        case .pick:
            StoryPlacePicker(origin: pickMode == .nearby && nearbyOrigin != nil ? nearbyOrigin : origin, posts: feed.posts,
                             mode: pickMode, course: course, recent: recent,
                             onBack: { step = .write },
                             onPick: { picked in model.setPlace(picked, source: pickMode.source); step = .write },
                             onPickOnMap: { openMapPick(fromPicker: true) },
                             onQuick: { mode in step = .write; openQuick(mode) })
        case .confirm:
            StoryPlaceConfirm(initial: nil, pickOnMap: pickOnMap, origin: origin, posts: feed.posts,
                              hint: course + recent.map(\.point),
                              onBack: { step = confirmFromPicker ? .pick : .write },
                              onChoose: { chosen in model.setPlace(chosen, source: pickOnMap ? nil : pickMode.source); step = .write })
        case .write:
            StoryComposeWriteContent(model: model, sources: sources,
                                     onBack: { leave(model) },
                                     onOpenPicker: { openPicker(.standard) },
                                     onSource: { source in
                                         switch source {
                                         case .course: openQuick(.course)
                                         case .recent: openQuick(.recent)
                                         case .search: openPicker(.search)
                                         case .nearby: openQuick(.nearby)
                                         }
                                     },
                                     actions: StoryRecordActions(
                                        onPick: { showRuns = true; model.onReturn() },
                                        onRemove: { model.removeRun() },
                                        onRetry: { Task { await model.loadRecords() } },
                                        onStartRun: { leaveFor(model, LinkRouter.shared.open(.run)) },
                                        onHistory: { leaveFor(model, LinkRouter.shared.open(.records)) }),
                                     onDone: onDone)
                .sheet(item: Binding(get: { quick.map(QuickBox.init) }, set: { if $0 == nil { quick = nil } })) { box in
                    StoryQuickPlaceSheet(mode: box.mode, sources: sources,
                                         origin: box.mode == .nearby ? nearbyOrigin : origin,
                                         locating: box.mode == .nearby && nearbyOrigin == nil,
                                         posts: feed.posts, course: course, recent: recent, current: model.place,
                                         onMode: { openQuick($0) },
                                         onPick: { picked in model.setPlace(picked, source: box.mode.source); quick = nil },
                                         onSearch: { quick = nil; openPicker(.search) },
                                         onMap: { quick = nil; pickMode = box.mode; openMapPick(fromPicker: false) },
                                         onDismiss: { quick = nil })
                }
                .sheet(isPresented: $showRuns) {
                    StoryRunsSheet(records: model.records, attachedId: runId(model.card),
                                   onPick: { run in model.attach(run); showRuns = false },
                                   onRetry: { Task { await model.loadRecords() } },
                                   onDismiss: { showRuns = false })
                }
                .sheet(isPresented: $showNoLocation) {
                    StoryNoLocationSheet(onSearch: { showNoLocation = false; openPicker(.search) },
                                         onMap: { showNoLocation = false; pickMode = .search; openMapPick(fromPicker: false) },
                                         onSettings: {
                                             showNoLocation = false
                                             if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                                         },
                                         onDismiss: { showNoLocation = false })
                }
                .sheet(isPresented: $leaving) {
                    StorySheet(title: L("story_blue_leave_title"), centered: true, onDismiss: { leaving = false }) {
                        Text(L("story_blue_leave_body")).runText(16, .medium, height: 1.5).foregroundStyle(RunTone.text)
                            .multilineTextAlignment(.center)
                        StoryButton(title: L("story_leave_save")) { model.saveDraft(); leaving = false; dismiss() }
                            .padding(.top, 20)
                        StoryButton(title: L("story_leave_keep"), style: .secondary) { leaving = false }.padding(.top, 10)
                        StoryTextButton(title: L("story_blue_leave_discard"), color: RunTone.dangerText) {
                            model.discard(); leaving = false; dismiss()
                        }
                        .padding(.top, 4)
                    }
                }
        }
    }

    private struct QuickBox: Identifiable {
        let mode: StoryPickMode
        var id: String { mode.rawValue }
    }

    private func runId(_ card: StoryRecordCard) -> Int64? {
        switch card {
        case .attached(let attachment, _): return attachment.run.id
        case .expired(let run, _), .invalid(let run): return run.id
        default: return nil
        }
    }

    private func leave(_ model: StoryComposeModel) {
        if model.submitting { return }
        if model.changed() { leaving = true } else { dismiss() }
    }

    /// 러닝 · 지난 기록에 다녀와도 쓰던 글이 남게 먼저 저장한다(목록에 "임시저장했어요"는 띄우지 않는다)
    private func leaveFor(_ model: StoryComposeModel, _ go: @autoclosure () -> Void) {
        model.saveDraft(notify: false)
        go()
    }

    private func openPicker(_ mode: StoryPickMode) {
        pickMode = mode
        step = .pick
    }

    private func openQuick(_ mode: StoryPickMode) {
        if mode == .nearby && !locator.allowed {
            if locator.status == .notDetermined {
                locator.ask()
                quick = mode
            } else {
                quick = nil
                showNoLocation = true
            }
        } else {
            quick = mode
            if mode == .nearby { locator.start() }
        }
    }

    private func openMapPick(fromPicker: Bool) {
        pickOnMap = true
        confirmFromPicker = fromPicker
        step = .confirm
    }
}

/// 쓰기 단계 — 기록 칸 · 장소 · 한 줄 이야기 · 본문 · 안내 · 올리기(서버 없이 그려 캡처에도 쓴다)
struct StoryComposeWriteContent: View {
    let model: StoryComposeModel
    let sources: [StoryPlaceSource]
    let onBack: () -> Void
    let onOpenPicker: () -> Void
    let onSource: (StoryPlaceSource) -> Void
    let actions: StoryRecordActions
    let onDone: () -> Void

    var body: some View {
        let card = model.card
        let validRun = StoryComposeRules.postableRun(card)?.run
        let candidate: String = {
            guard let phrase = model.phrase else { return StoryWords.starter(nil, run: validRun, place: model.place) }
            return phrase.usesRun ? StoryWords.starter(phrase, run: validRun, place: model.place) : ""
        }()
        let fallback = validRun != nil ? StoryWords.starter(nil, run: validRun, place: model.place) : ""
        VStack(spacing: 0) {
            StoryHeader(title: L(model.editingId > 0 ? "story_compose_edit_title" : "story_compose_title"), onBack: onBack)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    StoryRecordCardView(card: card, actions: actions).padding(.top, 8)
                    StoryPlaceBlock(place: model.place, sources: sources, selected: model.place == nil ? nil : model.placeSource,
                                    onOpen: onOpenPicker, onSource: onSource)
                        .padding(.top, 20)
                    StoryPhraseBlock(set: StoryComposeRules.phraseSet(card),
                                     selected: model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : model.phrase) { chosen in
                        model.applyStarter(chosen, starter: StoryWords.starter(chosen, run: validRun, place: model.place))
                    }
                    .padding(.top, 20)
                    StoryBodyBox(text: Binding(get: { model.text }, set: { model.setText($0) }), enabled: model.ready && !model.submitting)
                        .padding(.top, 12)
                        .padding(.bottom, 14)
                }
                .padding(.horizontal, storyComposeGutter)
            }
            .scrollDismissesKeyboard(.interactively)
            bottom(card: card, fallback: fallback)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .onChange(of: candidate, initial: true) { _, next in model.syncAuto(next) }
        .onChange(of: model.autoFill) { _, _ in model.syncAuto(candidate) }
        .accessibilityIdentifier("story-compose")
    }

    @ViewBuilder private func bottom(card: StoryRecordCard, fallback: String) -> some View {
        let (note, warn) = composeNote(card: card, fallback: fallback)
        VStack(alignment: .leading, spacing: 0) {
            if !note.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: warn ? "exclamationmark.circle" : "info.circle").font(.system(size: 17))
                        .foregroundStyle(warn ? RunTone.dangerText : RunTone.label).padding(.top, 1)
                    Text(note).runText(14, .medium, height: 1.45).foregroundStyle(warn ? RunTone.dangerText : RunTone.label)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 12)
            }
            if model.error == .signIn {
                StoryButton(title: L("story_blue_sign_in_continue")) {
                    // 쓰던 글을 저장하고 로그인으로 — 돌아오면 이어 쓰기로 되살린다
                    model.saveDraft(notify: false)
                    Task { await model.server?.service.signOut() }
                }
            } else {
                let title: String = model.submitting ? L("story_publishing")
                    : (model.error != nil ? L("story_publish_retry") : L(model.editingId > 0 ? "story_edit_done" : "story_publish"))
                StoryButton(title: title,
                            enabled: model.ready && StoryComposeRules.canPost(card, hasPlace: model.place != nil, text: model.text, fallback: fallback),
                            busy: model.submitting) {
                    model.submit(fallback: fallback, onDone: onDone)
                }
                .accessibilityIdentifier("story-compose-submit")
            }
        }
        .padding(.horizontal, storyComposeGutter)
        .padding(.bottom, 12)
    }

    /// 올리기 위 안내 한 줄(안드로이드 `composeNote`) — 두 번째 값이 true 면 주의 색
    private func composeNote(card: StoryRecordCard, fallback: String) -> (String, Bool) {
        if model.error == .signIn { return (L("story_note_sign_in"), true) }
        if model.error == .failed { return (L("story_note_failed"), true) }
        if case .expired = card { return (L("story_note_expired"), false) }
        if case .invalid = card { return (L("story_note_invalid"), false) }
        if model.place == nil { return ("", false) }
        if !StoryComposeRules.canPost(card, hasPlace: true, text: model.text, fallback: fallback) { return (L("story_note_need_text"), false) }
        switch card {
        case .attached(let attachment, let days):
            let run = attachment.run
            if attachment.kept { return (L("story_note_kept"), false) }
            if !run.hasRoute { return (L("story_note_summary"), false) }
            if days >= StoryRunRules.windowDays { return (L("story_note_deadline_today", days), false) }
            return (L("story_note_deadline", StoryWords.date(StoryRunRules.lastAttachDay(run.day))), false)
        case .never, .available, .expired, .invalid: return ("", false)
        case .old, .neutral: return (L("story_note_old"), false)
        case .fetchError: return (L("story_note_error"), false)
        case .loading: return (L("story_card_loading_body"), false)
        case .activeRun, .pending: return (L("story_note_waiting"), false)
        }
    }
}
