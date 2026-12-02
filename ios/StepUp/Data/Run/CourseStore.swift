import Foundation
import Observation

/// 게시판 읽기 상태(안드로이드 `BoardSyncState`)
enum CourseBoardSync: Equatable, Sendable {
    case idle
    case loading
    case ready
    case signInRequired
    case failed(String)

    var isFailed: Bool {
        switch self {
        case .failed, .signInRequired: return true
        default: return false
        }
    }
}

/// 코스 순위 창(안드로이드 `CourseRankingState`)
enum CourseRankingState: Equatable, Sendable {
    case loading(String)
    case ready(String, [CourseRankRowDTO])
    case failed(String, signIn: Bool)

    var courseName: String {
        switch self {
        case .loading(let name), .ready(let name, _), .failed(let name, _): return name
        }
    }
}

/// 이 폰의 코스 묶음 파일 — 내가 뛰어 만든 코스 · 기본 공원 코스 · 게시판에서 받아 둔 코스(안드로이드 Room `courses`)
struct CourseFile: Codable, Equatable, Sendable {
    var seedVersion = 0
    var nextId: Int64 = 1
    var courses: [RunCourse] = []
}

/// 러닝 코스 — 선택 · 내 코스 등록 · 게시판 공유 · 좋아요 · 순위(안드로이드 `CourseRepository` + `CourseHubViewModel`).
///
/// 게시판의 서버 코스는 [RunCourse.serverIdBase] 를 더한 번호로 다닌다. 달리기로 고르면 폰에 한 벌 받아 두고 그 번호로 고른다 —
/// 러닝 화면과 완주는 폰의 코스만 본다. 완주 보상은 서버가 정한다(course_run_submit — 폰은 적립을 적지 않는다).
@MainActor
@Observable
final class CourseStore {
    private(set) var courses: [RunCourse] = []
    private(set) var remote: [CourseRowDTO] = []
    private(set) var boardSync: CourseBoardSync = .idle
    private(set) var selectedId: Int64 = -1
    /// 코스 녹화 중 — "코스 기록 시작"을 누르고 아직 저장하지 않은 상태
    private(set) var recording = false
    /// 방금 한 일이 서버에서 막혔다(signIn 이면 로그인 글) — 화면이 한 번 띄우고 비운다
    var problem: Bool?
    private(set) var ranking: CourseRankingState?

    @ObservationIgnored private let api: CourseAPI?
    @ObservationIgnored private let directory: URL
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var rankingTask: Task<Void, Never>?

    static let selectedKey = "course_selected_id"
    static let recordingKey = "course_recording"

    init(api: CourseAPI?, directory: URL? = nil, defaults: UserDefaults = .standard) {
        self.api = api
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        self.directory = directory ?? base.appendingPathComponent("courses", isDirectory: true)
        self.defaults = defaults
        selectedId = defaults.object(forKey: Self.selectedKey) as? Int64 ?? -1
        recording = defaults.bool(forKey: Self.recordingKey)
        ensureSeeded()
    }

    // MARK: - 보이는 값

    /// 게시판 — 서버의 공유 코스와, 아직 서버에 없는 폰의 공유 코스(기본 공원 코스, 올리지 못한 내 코스). 같은 길이 둘 다면 서버 쪽
    var board: [RunCourse] {
        let onServer = Set(remote.map(\.track))
        return remote.map(\.course) + courses.filter { $0.shared && !onServer.contains($0.encode()) }
    }

    /// 지금 달리기로 고른 코스
    var selected: RunCourse? {
        courses.first { $0.id == selectedId }
    }

    /// 고른 코스의 길 — 게시판의 서버 코스는 번호가 달라서 받아 둔 코스인지 길로 알아본다
    var selectedTrack: String? { selected?.encode() }

    func course(id: Int64) -> RunCourse? {
        courses.first { $0.id == id } ?? board.first { $0.id == id }
    }

    /// 이 코스가 고른 코스인가(같은 길이면 게시판 줄도)
    func isSelected(_ course: RunCourse) -> Bool {
        if course.id == selectedId { return true }
        guard let track = selectedTrack else { return false }
        return course.encode() == track
    }

    // MARK: - 게시판

    func refreshBoard() async {
        guard let api else { return }
        let before = boardSync
        if remote.isEmpty { boardSync = .loading }
        let answer = await api.board()
        if Task.isCancelled {
            if boardSync == .loading { boardSync = before }
            return
        }
        switch answer {
        case .ok(let rows):
            remote = rows
            boardSync = .ready
        case .signInRequired:
            boardSync = .signInRequired
        case .rejected(let reason), .retry(let reason):
            boardSync = .failed(reason)
        }
    }

    // MARK: - 고르기

    /// 고르기 · 풀기(같은 코스를 다시 누르면 푼다). 없어진 서버 코스면 false
    @discardableResult
    func toggleSelect(_ id: Int64) -> Bool {
        guard let local = localId(for: id) else {
            FeedbackCue.error.play()
            return false
        }
        setSelected(selectedId == local ? -1 : local)
        FeedbackCue.select.play()
        return true
    }

    func clearSelection() { setSelected(-1) }

    /// 게시판 번호를 폰의 코스 번호로 — 서버 코스면 폰에 한 벌 받아 둔다(같은 길이 이미 있으면 그걸 쓴다)
    func localId(for id: Int64) -> Int64? {
        if id < RunCourse.serverIdBase { return id }
        guard let row = remote.first(where: { $0.id == id - RunCourse.serverIdBase }) else { return nil }
        if let existing = courses.first(where: { $0.encode() == row.track }) { return existing.id }
        let points = RunCourse.decode(row.track)
        guard points.count >= 2 else { return nil }
        var copy = row.course
        // 받아 둔 코스는 게시판에 다시 올라가지 않는다 — 원래 코스가 거기 있다
        copy.mine = false
        copy.shared = false
        return insert(copy)
    }

    private func setSelected(_ id: Int64) {
        selectedId = id
        defaults.set(id, forKey: Self.selectedKey)
    }

    // MARK: - 녹화 · 만들기

    /// 녹화 시작 — 다음 러닝이 코스가 된다. 고른 코스는 푼다
    func beginRecording() {
        setSelected(-1)
        setRecording(true)
    }

    func cancelRecording() { setRecording(false) }

    private func setRecording(_ on: Bool) {
        recording = on
        defaults.set(on, forKey: Self.recordingKey)
    }

    /// 녹화한 트랙을 코스로 저장하고 녹화를 끝낸다 — 새 코스 id(트랙이 짧으면 nil)
    @discardableResult
    func saveRecorded(name: String, area: String, track: [GeoPoint], shared: Bool) async -> Int64? {
        let id = await create(name: name, area: area, track: track, shared: shared)
        setRecording(false)
        return id
    }

    /// 달린 GPS 트랙을 코스로 등록한다. [shared] 면 서버에도 올린다 — 못 올리면 폰에만 남고 공유는 꺼진다
    @discardableResult
    func create(name: String, area: String, track: [GeoPoint], shared: Bool) async -> Int64? {
        let slim = RunCourseGeo.simplify(track)
        let km = RunCourseGeo.trackDistanceKm(slim)
        guard slim.count >= 2, km >= RunCourseRules.minCourseKm else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let course = RunCourse(id: 0, name: trimmed.isEmpty ? "Course" : trimmed, area: area.trimmingCharacters(in: .whitespacesAndNewlines),
                               distanceKm: km, elevationM: Int(km * 8), points: slim, author: "", mine: true, shared: false,
                               likes: 0, liked: false, runCount: 0, createdAt: Int64(Date().timeIntervalSince1970 * 1000))
        let id = insert(course)
        if shared { _ = await setShared(id, true) }
        return id
    }

    /// 만들기 탭에서 등록 — 등록되면 고른다(안드로이드 `CourseHubViewModel.create`)
    func createAndSelect(name: String, area: String, track: [GeoPoint], shared: Bool) async {
        if let id = await create(name: name, area: area, track: track, shared: shared) {
            setSelected(id)
            FeedbackCue.success.play()
        } else {
            FeedbackCue.error.play()
        }
    }

    // MARK: - 공유 · 좋아요 · 지우기

    /// 내 코스를 게시판에 올리거나 내린다 — 서버가 받아 준 뒤에야 표시를 바꾼다
    @discardableResult
    func setShared(_ id: Int64, _ shared: Bool) async -> Bool {
        guard let api, let entity = courses.first(where: { $0.id == id }), entity.mine else { return report(signIn: false) }
        let failed: Bool?
        if shared {
            failed = Self.failure(await api.share(name: entity.name, area: entity.area, distanceKm: entity.distanceKm,
                                                  elevationM: entity.elevationM, track: entity.encode()))
        } else {
            failed = Self.failure(await api.unshare(track: entity.encode()))
        }
        if let signIn = failed { return report(signIn: signIn) }
        update(id) { $0.shared = shared }
        await refreshBoard()
        return true
    }

    /// 하트 — 게시판의 서버 코스는 서버에, 폰에만 있는 코스(기본 공원 코스 · 받아 둔 코스)는 나만 보는 표시
    func toggleLike(_ id: Int64) async {
        if id >= RunCourse.serverIdBase {
            guard let api else { return }
            let serverId = id - RunCourse.serverIdBase
            let answer = await api.toggleLike(courseId: serverId)
            guard case .ok(let liked) = answer else {
                _ = report(signIn: Self.failure(answer) ?? false)
                return
            }
            remote = remote.map { row in
                guard row.id == serverId, row.liked != liked else { return row }
                return row.with(liked: liked, likes: max(0, row.likes + (liked ? 1 : -1)))
            }
            return
        }
        update(id) { course in
            course.likes = max(0, course.likes + (course.liked ? -1 : 1))
            course.liked.toggle()
        }
    }

    /// 코스 지우기 — 게시판에 올린 코스면 서버에서도 내린다
    func delete(_ id: Int64) async {
        guard let entity = courses.first(where: { $0.id == id }) else { return }
        if entity.mine && entity.shared {
            guard let api else { return }
            if let signIn = Self.failure(await api.unshare(track: entity.encode())) {
                _ = report(signIn: signIn)
                return
            }
        }
        var file = readFile()
        file.courses.removeAll { $0.id == id }
        save(file)
        if selectedId == id { setSelected(-1) }
        if entity.mine && entity.shared { await refreshBoard() }
    }

    /// 이 거리로 고른 코스를 완주했는가 — 판정만
    func finishedCourse(sessionKm: Double) -> RunCourse? {
        guard let course = selected, RunCourseRules.finished(sessionKm: sessionKm, courseKm: course.distanceKm) else { return nil }
        return course
    }

    /// 완주 횟수를 하나 더한다(보상은 서버가)
    func countCompletion(_ id: Int64) {
        update(id) { $0.runCount += 1 }
    }

    // MARK: - 순위

    func openRanking(_ course: RunCourse) {
        rankingTask?.cancel()
        ranking = .loading(course.name)
        guard let api else { return }
        let track = course.encode()
        let name = course.name
        rankingTask = Task { [weak self] in
            let answer = await api.leaderboard(courseTrack: track)
            guard !Task.isCancelled, let self else { return }
            switch answer {
            case .ok(let rows): self.ranking = .ready(name, rows)
            case .signInRequired: self.ranking = .failed(name, signIn: true)
            case .rejected, .retry: self.ranking = .failed(name, signIn: false)
            }
        }
    }

    func closeRanking() {
        rankingTask?.cancel()
        rankingTask = nil
        ranking = nil
    }

    // MARK: - 안쪽

    private func report(signIn: Bool) -> Bool {
        problem = signIn
        FeedbackCue.error.play()
        return false
    }

    /// 실패면 로그인이 필요한지(true) · 아닌지(false), 성공이면 nil
    private static func failure<T>(_ answer: ServerAnswer<T>) -> Bool? {
        switch answer {
        case .ok: return nil
        case .signInRequired: return true
        case .rejected, .retry: return false
        }
    }

    private func insert(_ course: RunCourse) -> Int64 {
        var file = readFile()
        var copy = course
        copy.id = file.nextId
        file.nextId += 1
        file.courses.append(copy)
        save(file)
        return copy.id
    }

    private func update(_ id: Int64, _ change: (inout RunCourse) -> Void) {
        var file = readFile()
        guard let index = file.courses.firstIndex(where: { $0.id == id }) else { return }
        change(&file.courses[index])
        save(file)
    }

    /// 기본 코스를 심는다 — 판이 다르면 **기본 코스만** 갈아 끼운다(내가 만든 코스는 그대로)
    private func ensureSeeded() {
        var file = readFile()
        if file.seedVersion == DemoCourses.version && !file.courses.isEmpty {
            courses = file.courses
            return
        }
        if file.seedVersion != DemoCourses.version {
            file.courses.removeAll { !$0.mine && $0.author == DemoCourses.author && $0.id < RunCourse.serverIdBase && $0.shared }
            if selectedId >= 0 && !file.courses.contains(where: { $0.id == selectedId }) { setSelected(-1) }
        }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        for park in DemoCourses.parks {
            let points = park.track()
            let km = RunCourseGeo.trackDistanceKm(points)
            file.courses.append(RunCourse(id: file.nextId, name: park.name, area: park.area, distanceKm: km, elevationM: Int(km * 8),
                                          points: points, author: DemoCourses.author, mine: false, shared: true,
                                          likes: 0, liked: false, runCount: 0, createdAt: now))
            file.nextId += 1
        }
        file.seedVersion = DemoCourses.version
        save(file)
    }

    private var fileURL: URL { directory.appendingPathComponent("courses.json") }

    private func readFile() -> CourseFile {
        guard let data = try? Data(contentsOf: fileURL), let file = try? JSONDecoder().decode(CourseFile.self, from: data) else {
            return CourseFile()
        }
        return file
    }

    private func save(_ file: CourseFile) {
        courses = file.courses
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(file).write(to: fileURL, options: .atomic)
        } catch {
            // 다음 저장 때 다시 쓴다
        }
    }
}

extension CourseRowDTO {
    func with(liked: Bool, likes: Int) -> CourseRowDTO {
        CourseRowDTO(id: id, author: author, name: name, area: area, distanceKm: distanceKm, elevationM: elevationM, track: track,
                     runCount: runCount, createdAt: createdAt, likes: likes, liked: liked, mine: mine)
    }

    init(id: Int64, author: String, name: String, area: String, distanceKm: Double, elevationM: Int, track: String,
         runCount: Int, createdAt: String, likes: Int, liked: Bool, mine: Bool) {
        self.id = id
        self.author = author
        self.name = name
        self.area = area
        self.distanceKm = distanceKm
        self.elevationM = elevationM
        self.track = track
        self.runCount = runCount
        self.createdAt = createdAt
        self.likes = likes
        self.liked = liked
        self.mine = mine
    }
}
