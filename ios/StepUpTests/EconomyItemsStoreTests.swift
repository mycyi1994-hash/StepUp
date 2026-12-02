import XCTest
@testable import StepUp

@MainActor
private final class FakeItemsServer: ItemsServer {
    var bagAnswer: ServerAnswer<Bag> = .ok(Bag(items: [
        BagItem(kind: .runBooster, value: 1.5, qty: 2),
        BagItem(kind: .energyDrink, value: 0.5, qty: 1),
        BagItem(kind: .durabilityReset, value: nil, qty: 1),
    ]))
    var bindAnswers: [ServerAnswer<Void>] = []
    var useAnswer: ServerAnswer<Int> = .ok(0)
    var calls: [String] = []

    func bag() async -> ServerAnswer<Bag> {
        calls.append("bag")
        return bagAnswer
    }

    func use(_ kind: ItemKind, request: String, sneakerId: Int64?) async -> ServerAnswer<Int> {
        calls.append("use:\(kind.rawValue):\(sneakerId ?? 0)")
        return useAnswer
    }

    func bind(startedAt: Int64, kinds: [String], owner: String) async -> ServerAnswer<Void> {
        calls.append("bind:\(startedAt):\(kinds.joined(separator: ",")):\(owner)")
        return bindAnswers.isEmpty ? .retry("offline") : bindAnswers.removeFirst()
    }
}

/// 출발 때 고른 아이템 — 안드로이드 `ItemsRepository` 와 같은 규칙(출발을 누른 출발에만 · 러닝보다 먼저 묶기)
final class EconomyItemsStoreTests: XCTestCase {
    private var file: RunItemBindingFile!
    private var clock: Int64 = 1_000_000

    override func setUp() {
        super.setUp()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("items-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("pending.json")
        file = RunItemBindingFile(url: url)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent())
        super.tearDown()
    }

    @MainActor private func makeStore(_ server: FakeItemsServer) -> ItemsStore {
        ItemsStore(server: server, file: file, now: { [unowned self] in self.clock })
    }

    @MainActor func testPicksBindToTheArmedRunAndFlushBeforeUpload() async {
        let server = FakeItemsServer()
        let store = makeStore(server)
        await store.refresh()
        store.toggle(.runBooster)
        store.toggle(.energyDrink)
        store.arm()
        clock += 60_000
        // 첫 묶기는 끊긴다 — 적어 두고, 화면에는 미리 하나씩 빠진다
        await store.startRun(startedAt: clock, owner: "u1")
        XCTAssertTrue(store.picks.isEmpty)
        XCTAssertEqual(file.read(), [RunItemBinding(startedAt: clock, owner: "u1", kinds: ["ENERGY_DRINK", "RUN_BOOSTER"])])
        XCTAssertEqual(store.bag?.qty(.runBooster), 1)
        // 러닝 올리기 전: 끊기면 false(러닝을 보내지 않는다)
        let held = await store.flush(currentOwner: "u1")
        XCTAssertFalse(held)
        server.bindAnswers = [.ok(())]
        let cleared = await store.flush(currentOwner: "u1")
        XCTAssertTrue(cleared)
        XCTAssertTrue(file.read().isEmpty)
    }

    @MainActor func testNotArmedOrStaleRunUsesNothing() async {
        let server = FakeItemsServer()
        let store = makeStore(server)
        await store.refresh()
        store.toggle(.runBooster)
        // 출발을 누르지 않았다
        await store.startRun(startedAt: clock, owner: "u1")
        XCTAssertTrue(file.read().isEmpty)

        store.toggle(.runBooster)
        store.arm()
        clock += ItemsStore.pickFreshMs + 1
        await store.startRun(startedAt: clock, owner: "u1")
        XCTAssertTrue(file.read().isEmpty)
        XCTAssertFalse(server.calls.contains { $0.hasPrefix("bind") })
    }

    @MainActor func testRefusedRowIsDroppedButClockRefusalIsKept() async {
        let server = FakeItemsServer()
        let store = makeStore(server)
        file.add(RunItemBinding(startedAt: clock - 1_000, owner: "u1", kinds: ["RUN_BOOSTER"]))
        file.add(RunItemBinding(startedAt: clock - 2_000, owner: "u1", kinds: ["ENERGY_DRINK"]))
        file.add(RunItemBinding(startedAt: clock, owner: "u2", kinds: ["RUN_BOOSTER"]))
        server.bindAnswers = [.rejected("러닝 시작 시각이 올바르지 않습니다 (22023)"), .rejected("아이템이 없습니다 (23514)")]
        let cleared = await store.flush(currentOwner: "u1")
        XCTAssertFalse(cleared)
        // 시계 탓인 줄은 남고, 다른 까닭으로 거절된 줄은 지운다. 다른 계정의 줄은 건드리지 않는다
        XCTAssertEqual(file.read().map(\.startedAt).sorted(), [clock - 1_000, clock])
    }

    @MainActor func testMissingServerFunctionDoesNotHoldUpload() async {
        let server = FakeItemsServer()
        let store = makeStore(server)
        file.add(RunItemBinding(startedAt: clock, owner: "u1", kinds: ["RUN_BOOSTER"]))
        server.bindAnswers = [.rejected("Could not find the function public.run_items_use (PGRST202)")]
        let cleared = await store.flush(currentOwner: "u1")
        XCTAssertTrue(cleared)
        XCTAssertEqual(file.read().count, 1)
    }

    @MainActor func testUseUpdatesCountAndAsksChangedHook() async {
        let server = FakeItemsServer()
        let store = makeStore(server)
        await store.refresh()
        var changed = 0
        store.onChanged = { changed += 1 }
        server.useAnswer = .ok(0)
        let answer = await store.use(.durabilityReset, request: "r1", sneakerId: 9)
        XCTAssertTrue(answer.isOk)
        XCTAssertEqual(changed, 1)
        XCTAssertTrue(server.calls.contains("use:DURABILITY_RESET:9"))
    }
}
