import Foundation
import Observation

/// 러닝 이야기의 날짜 · 시간 · 문장(안드로이드 `StoryWords`) — 앱 언어의 문자열로
enum StoryWords {
    private static func formatter(_ patternKey: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.timeZone = StoryDay.zone
        formatter.dateFormat = L(patternKey)
        return formatter
    }

    /// "9월 25일"
    static func date(_ day: StoryDay) -> String { formatter("story_run_date_pattern").string(from: day.noon) }

    private static func time(_ millis: Int64) -> String {
        formatter("story_run_time_pattern").string(from: Date(timeIntervalSince1970: Double(millis) / 1000))
    }

    /// "오늘" · "어제" · "3일 전"
    static func ago(_ days: Int) -> String {
        switch days {
        case 0: return L("story_run_today")
        case 1: return L("story_run_yesterday")
        default: return L("story_run_days_ago", max(0, days))
        }
    }

    static func cardDate(_ run: StoryRun, _ days: Int) -> String {
        switch days {
        case 0: return L("story_run_today_at", time(run.endedAt))
        case 1: return L("story_run_yesterday_at", time(run.endedAt))
        default: return L("story_run_date_ago", date(run.day), ago(days))
        }
    }

    private static func shortDay(_ run: StoryRun, _ days: Int) -> String { (0...1).contains(days) ? ago(days) : date(run.day) }

    static func duration(_ sec: Int) -> String {
        if sec >= 3_600 { return L("story_run_duration_hm", sec / 3_600, (sec % 3_600) / 60) }
        if sec >= 60 { return L("story_run_duration_ms", sec / 60, sec % 60) }
        return L("story_run_duration_s", max(0, sec))
    }

    /// "16분 48초, 8′00″/km"
    static func detail(_ run: StoryRun) -> String {
        [duration(run.durationSec), StoryComposeRules.pace(run.paceSecPerKm)].compactMap { $0 }.joined(separator: ", ")
    }

    static func summary(_ run: StoryRun, _ days: Int) -> String {
        [shortDay(run, days), "\(StoryComposeRules.km(run.distanceMeters))km", duration(run.durationSec)].joined(separator: ", ")
    }

    /// 문구 버튼이 넣을 문장 — [phrase] 가 nil 이면 러닝을 붙였을 때의 기본 문장
    static func starter(_ phrase: StoryPhrase?, run: StoryRun?, place: StoryPlace?) -> String {
        let short = place.map { StoryComposeRules.shortPlace($0.name) } ?? ""
        let place: String? = short.isEmpty ? nil : short
        func record(_ withPlace: String, _ noPlace: String, _ none: String?) -> String {
            guard let run else { return none.map { L($0) } ?? "" }
            if let place { return L(withPlace, date(run.day), place, StoryComposeRules.km(run.distanceMeters)) }
            return L(noPlace, date(run.day), StoryComposeRules.km(run.distanceMeters))
        }
        switch phrase {
        case nil: return record("story_auto_run_place", "story_auto_run", nil)
        case .start: return L("story_phrase_start_text")
        case .whereRun: return L("story_phrase_where_text")
        case .shoes: return L("story_phrase_shoes_text")
        case .question: return L("story_phrase_question_text")
        case .again: return L("story_phrase_again_text")
        case .lastRun: return L("story_phrase_last_run_text")
        case .recommend: return L("story_phrase_recommend_text")
        case .finished: return record("story_phrase_finished_run_place", "story_phrase_finished_run", "story_phrase_finished_text")
        case .easy: return record("story_phrase_easy_run_place", "story_phrase_easy_run", "story_phrase_easy_text")
        case .course:
            guard let run else { return L("story_phrase_course_text") }
            if let place { return L("story_phrase_course_run_place", place, StoryComposeRules.km(run.distanceMeters)) }
            return L("story_phrase_course_run", StoryComposeRules.km(run.distanceMeters))
        case .curious: return L("story_phrase_curious_text")
        }
    }
}

enum StoryPublishError { case failed, signIn }

/// 동네 이야기 쓰기 · 고치기(안드로이드 `StoryComposeViewModel`) — 기록 칸 · 장소 · 한 줄 이야기 · 본문 · 올리기
@MainActor
@Observable
final class StoryComposeModel {
    private(set) var editingId: Int64 = 0
    private(set) var text = ""
    private(set) var place: StoryPlace?
    private(set) var placeSource: StoryPlaceSource?
    private(set) var attachment: StoryAttachment?
    private(set) var problem: StoryRunProblem?
    private(set) var phrase: StoryPhrase?
    private(set) var autoFill = false
    private(set) var records: StoryRecords = .loading
    private(set) var ready = false
    private(set) var submitting = false
    private(set) var error: StoryPublishError?
    var activeRun = false

    @ObservationIgnored private var runChanged = false
    @ObservationIgnored private var autoText = ""
    @ObservationIgnored private var autoAttached = false
    @ObservationIgnored private var clientKey = UUID().uuidString
    @ObservationIgnored private var initialText = ""
    @ObservationIgnored private var initialPlaceKey = ""
    @ObservationIgnored private var initialRun: StoryAttachment?
    @ObservationIgnored private var loadingRecords = false
    @ObservationIgnored private var recordsLoadedAt: Int64 = 0

    @ObservationIgnored let server: TogetherServer?
    @ObservationIgnored let feed: TogetherFeed?
    @ObservationIgnored let owner: String
    @ObservationIgnored let localRuns: () -> [SavedRun]

    init(server: TogetherServer?, feed: TogetherFeed?, owner: String, localRuns: @escaping () -> [SavedRun] = { [] }) {
        self.server = server
        self.feed = feed
        self.owner = owner
        self.localRuns = localRuns
    }

    /// 견본(화면 캡처) — 서버 없이 값만
    static func preview(records: StoryRecords, activeRun: Bool = false) -> StoryComposeModel {
        let model = StoryComposeModel(server: nil, feed: nil, owner: "")
        model.records = records
        model.activeRun = activeRun
        model.ready = true
        model.autoAttached = true
        return model
    }

    var card: StoryRecordCard {
        StoryComposeRules.card(attachment: attachment, problem: problem, records: records, activeRun: activeRun,
                               deviceToday: StoryRunRules.today())
    }

    var recentPlaces: [StoryPlace] { StoriesStore.shared.recentPlaces(owner, posts: feed?.posts ?? []) }

    /// 처음 채우기 — 이어 쓰기 · 고치기 · 새 글(안드로이드 `load`)
    func start(edit: Int64, resume: Bool, seed: StoryPlace?) async {
        guard !ready else { return }
        let store = StoriesStore.shared
        if resume, let draft = store.draft(owner) {
            editingId = draft.editingId
            setInitial(draft.text, draft.place, draft.run)
            runChanged = draft.runChanged
            clientKey = draft.clientKey.isEmpty ? UUID().uuidString : draft.clientKey
            autoAttached = true
        } else if edit > 0 {
            editingId = edit
            var post = feed?.post(edit)
            if post == nil, let server { post = try? await server.post(edit) }
            if let post {
                setInitial(StoryText.join(post.title, post.bodyText), post.storyPlace,
                           post.storyRun.map { StoryAttachment(run: $0, kept: true) })
            }
            autoAttached = true
        } else {
            setInitial("", seed, nil)
        }
        ready = true
        autoAttach()
        await loadRecords()
    }

    private func setInitial(_ body: String, _ place: StoryPlace?, _ run: StoryAttachment?) {
        text = body
        self.place = place
        attachment = run
        initialText = body
        initialPlaceKey = place?.key ?? ""
        initialRun = run
    }

    /// 기록 칸 — 앞서 받은 결과가 있으면 다시 받는 동안에도 그대로(실패해도 기록 없음으로 바꾸지 않는다)
    func loadRecords() async {
        guard let server, !loadingRecords else { return }
        loadingRecords = true
        defer { loadingRecords = false }
        if case .ready = records {} else { records = .loading }
        let next: StoryRecords
        if let row = try? await server.storyRuns() {
            let options = row.options
            next = .ready(options, StoryLocalRunsReader.read(localRuns(), owner: owner, since: StoryRunRules.windowStartMillis(options.today)))
        } else {
            next = .failed
        }
        if case .ready = next { records = next } else if case .ready = records {} else { records = next }
        recordsLoadedAt = RunController.nowMs()
        autoAttach()
    }

    /// 다른 화면에서 돌아왔다 — 20초가 지났거나 받은 적이 없으면 다시
    func onReturn() {
        var hasReady = false
        if case .ready = records { hasReady = true }
        if RunController.nowMs() - recordsLoadedAt > 20_000 || !hasReady { Task { await loadRecords() } }
    }

    private func autoAttach() {
        guard ready, !autoAttached, case .ready(let options, _) = records else { return }
        autoAttached = true
        if attachment != nil || editingId > 0 { return }
        if let first = options.runs.first { attach(first) }
    }

    func setText(_ next: String) {
        text = StoryText.clamp(next, StoryText.maxChars)
        error = nil
    }

    func setPlace(_ next: StoryPlace?, source: StoryPlaceSource?) {
        place = next
        placeSource = source
        error = nil
    }

    func attach(_ run: StoryRun) {
        attachment = StoryAttachment(run: run)
        problem = nil
        if editingId > 0 { runChanged = true }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { autoFill = true }
        error = nil
    }

    func removeRun() {
        attachment = nil
        problem = nil
        if editingId > 0 { runChanged = true }
        autoText = ""
        autoFill = false
        if placeSource == .course { placeSource = nil }
        error = nil
    }

    func applyStarter(_ chosen: StoryPhrase, starter: String) {
        if let result = StoryComposeRules.insertStarter(body: text, autoText: autoText, starter: starter) {
            text = StoryText.clamp(result.text, StoryText.maxChars)
            autoText = result.autoText
        }
        phrase = chosen
        autoFill = false
        error = nil
    }

    /// 앱이 넣은 글을 사용자가 고치지 않았으면 새 문장으로 바꾼다
    func syncAuto(_ candidate: String) {
        guard !candidate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if autoFill && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text = StoryText.clamp(candidate, StoryText.maxChars)
            autoText = candidate
            autoFill = false
        } else if !autoText.isEmpty && text == autoText && text != candidate {
            text = StoryText.clamp(candidate, StoryText.maxChars)
            autoText = candidate
        }
    }

    func changed() -> Bool { text != initialText || (place?.key ?? "") != initialPlaceKey || attachment != initialRun }

    /// 올리기 · 수정 완료 · 다시 올리기 — 성공해야 [onDone]
    func submit(fallback: String, onDone: @escaping () -> Void) {
        let shown = card
        guard let chosen = place, !submitting, ready, let server,
              StoryComposeRules.canPost(shown, hasPlace: true, text: text, fallback: fallback) else { return }
        let attached = StoryComposeRules.postableRun(shown)
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallback : text
        let clean = StoryText.normalize(raw)
        guard StoryText.canPost(clean) else { return }
        let (title, body) = StoryText.split(clean)
        let edit = editingId
        submitting = true
        error = nil
        Task {
            do {
                if edit > 0 {
                    let run = attached?.kept == true ? nil : attached?.run
                    let runId = run.flatMap { $0.id > 0 ? $0.id : nil }
                    try await server.storyUpdate(postId: edit, title: title, body: body, place: chosen,
                                                 runChange: runChanged && (run == nil || runId != nil), runId: runId)
                    StoriesStore.shared.notice = .edited(edit)
                } else {
                    let runId = attached.flatMap { $0.run.id > 0 ? $0.run.id : nil }
                    let id = try await server.storyCreate(title: title, body: body, place: chosen, runId: runId, clientKey: clientKey)
                    StoriesStore.shared.notice = .posted(id)
                }
                StoriesStore.shared.rememberPlace(owner, chosen)
                await feed?.refreshPosts()
                if let draft = StoriesStore.shared.draft(owner), draft.editingId == edit { StoriesStore.shared.saveDraft(owner, nil) }
                submitting = false
                onDone()
            } catch let failure as TogetherServer.Failure {
                submitting = false
                if failure.message.contains("run_expired") {
                    problem = .expired
                } else if failure.message.contains("run_invalid") {
                    problem = .invalid
                } else {
                    error = failure.message.contains("28000") || failure.message.contains("JWT") ? .signIn : .failed
                }
            } catch {
                submitting = false
                self.error = .failed
            }
        }
    }

    /// 임시저장하고 나가기
    func saveDraft(notify: Bool = true) {
        StoriesStore.shared.saveDraft(owner, StoryDraft(text: text, place: place, editingId: editingId, savedAt: RunController.nowMs(),
                                                        run: attachment, runChanged: runChanged, clientKey: clientKey))
        if notify { StoriesStore.shared.notice = .draftSaved(editingId) }
    }

    /// 삭제하고 나가기 — 이어 쓰던 임시저장도 지운다
    func discard() {
        if let draft = StoriesStore.shared.draft(owner), draft.editingId == editingId { StoriesStore.shared.saveDraft(owner, nil) }
    }
}
