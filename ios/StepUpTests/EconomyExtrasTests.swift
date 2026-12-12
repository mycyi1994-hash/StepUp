import XCTest
@testable import StepUp

/// 2차 — 효과음 이름 · 가진 만큼 수리 · 러닝으로 받은 상급 기회 · 행운 확률 · 경험치 병
final class EconomyExtrasTests: XCTestCase {
    // MARK: - 효과음

    func testEveryCueHasABundledSound() {
        for cue in FeedbackCue.allCases {
            XCTAssertNotNil(Bundle.main.url(forResource: cue.file, withExtension: "caf"), "\(cue) → \(cue.file).caf")
        }
        // 싣는 소리는 이름이 있는 것뿐 — iOS 에 없는 화면(스댕이 방)의 소리 · 배경음은 묶음에 없다
        let names = Set(FeedbackCue.allCases.map(\.file))
        let shipped = (Bundle.main.urls(forResourcesWithExtension: "caf", subdirectory: nil) ?? []).map { $0.deletingPathExtension().lastPathComponent }
        XCTAssertEqual(Set(shipped), names)
        XCTAssertEqual(Bundle.main.urls(forResourcesWithExtension: "m4a", subdirectory: nil) ?? [], [])
    }

    func testCueRulesMatchAndroid() {
        XCTAssertEqual(FeedbackCue.allCases.filter(\.isTap), [.tap, .back])
        XCTAssertEqual(FeedbackCue.allCases.filter(\.loops), [.drawShuffle])
        XCTAssertEqual(FeedbackCue.lap.file, "sfx_run_km")
        XCTAssertEqual(FeedbackCue.runWarning.file, "sfx_run_warning")
        XCTAssertEqual(FeedbackCue.reveal(.common), .drawCommon)
        XCTAssertEqual(FeedbackCue.reveal(.rare), .drawRare)
        XCTAssertEqual(FeedbackCue.reveal(.finish), .drawEpic)
    }

    func testSoundGate() {
        // 효과음은 기본 켬, 누름 소리는 따로 켜야
        XCTAssertTrue(SoundGate.audible(.success, sounds: true, tapSounds: false))
        XCTAssertFalse(SoundGate.audible(.tap, sounds: true, tapSounds: false))
        XCTAssertTrue(SoundGate.audible(.tap, sounds: true, tapSounds: true))
        XCTAssertFalse(SoundGate.audible(.success, sounds: false, tapSounds: true))
        var gate = SoundGate()
        XCTAssertTrue(gate.admit(.success, nowMs: 1_000))
        XCTAssertFalse(gate.admit(.success, nowMs: 1_050))
        // 결과 소리 바로 뒤의 누름 소리는 건너뛴다
        XCTAssertFalse(gate.admit(.tap, nowMs: 1_100))
        XCTAssertTrue(gate.admit(.drawFlip, nowMs: 1_120))
        XCTAssertTrue(gate.admit(.tap, nowMs: 1_400))
    }

    @MainActor func testRunCuesUseAndroidFiles() {
        XCTAssertEqual(RunFeedback.sound(.lap), .lap)
        XCTAssertEqual(RunFeedback.sound(.warning), .runWarning)
        XCTAssertEqual(RunFeedback.sound(.still), .runWarning)
        XCTAssertEqual(RunFeedback.sound(.shoeWorn), .runWarning)
        XCTAssertNil(RunFeedback.sound(.shoeLow))
    }

    // MARK: - 가진 만큼 수리

    func testPartialRepair() throws {
        // 400 점을 0.0123 씩 — 가득 4.92, 잔고 1.00 이면 81 점(0.9963)
        let part = try XCTUnwrap(PartialRepair.of(missing: 400, perUnit: 0.0123, balance: 1.0))
        XCTAssertEqual(part.units, 81)
        XCTAssertEqual(part.cost, 0.9963, accuracy: 0.000_01)
        XCTAssertLessThanOrEqual(part.cost, 1.0)
        // 가득 고칠 만큼 있으면 가진 만큼이 아니다(하나 모자라게까지만)
        XCTAssertEqual(PartialRepair.of(missing: 10, perUnit: 0.1, balance: 5)?.units, 9)
        XCTAssertNil(PartialRepair.of(missing: 400, perUnit: 0.0123, balance: 0.01))
        XCTAssertNil(PartialRepair.of(missing: 400, perUnit: 0, balance: 10))
    }

    // MARK: - 러닝으로 받은 상급 기회

    func testRunChancesSeenByDay() {
        XCTAssertNil(DrawStatus.seenOn(count: nil, day: "2026-12-01", today: "2026-12-02"))
        XCTAssertEqual(DrawStatus.seenOn(count: 4, day: "2026-12-01", today: "2026-12-02"), 0)
        XCTAssertEqual(DrawStatus.seenOn(count: 4, day: "2026-12-02", today: "2026-12-02"), 4)
        XCTAssertEqual(DrawStatus.seenOn(count: 3, day: nil, today: "2026-12-02"), 3)
        let linked = DrawStatus(runToday: 2, walletLinked: true)
        XCTAssertEqual(DrawStatus.runChancesAdded(seen: 0, now: linked), 2)
        XCTAssertEqual(DrawStatus.runChancesAdded(seen: nil, now: linked), 0)
        XCTAssertEqual(DrawStatus.runChancesAdded(seen: 5, now: linked), 0)
        XCTAssertEqual(DrawStatus.runChancesAdded(seen: 0, now: DrawStatus(runToday: 2, walletLinked: false)), 0)
    }

    func testDrawMemoryRemembersRunChancesPerAccountAndDay() throws {
        let suite = "draw-memory-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let memory = DrawMemory(defaults: defaults)
        XCTAssertNil(memory.seenRunChances(account: "u1", today: "2026-12-02"))
        memory.seeRunChances(account: "u1", count: 3, today: "2026-12-02")
        XCTAssertEqual(memory.seenRunChances(account: "u1", today: "2026-12-02"), 3)
        XCTAssertEqual(memory.seenRunChances(account: "u1", today: "2026-12-03"), 0)
        XCTAssertNil(memory.seenRunChances(account: "u2", today: "2026-12-02"))
    }

    func testDrawStatusReadsRunToday() {
        let status = DrawStatus(JSONObject(["run_today": NSNumber(value: 2), "wallet_linked": NSNumber(value: true), "reward_left": NSNumber(value: 3)]))
        XCTAssertEqual(status.runToday, 2)
        XCTAssertTrue(status.walletLinked)
        XCTAssertEqual(status.rewardLeft, 3)
        XCTAssertEqual(status.giftOnLink, 0)
        XCTAssertEqual(DrawStatus(JSONObject(["gift_on_link": NSNumber(value: 10)])).giftOnLink, 10)
    }

    // MARK: - 행운 · 경험치 병

    func testLuckOddsParse() throws {
        let json = #"""
        {"luck": 42.5, "start": 0.12, "find": 0.085, "reward": 0.3, "tiers": [0.7, 0.25, 0.05],
         "loot": {"S": {"XP300": 0.6, "SHARD1": 0.4}, "L": {"BOX": 1}},
         "damage_mult": 0.5, "find_daily_cap": 6,
         "effects": [{"kind": "CRIT", "chance": 0.1, "size": 3}, {"kind": "LIMIT", "chance": 0.2, "size": 1, "count": 2, "cap": 16}]}
        """#
        let odds = try XCTUnwrap(LuckOdds(data: Data(json.utf8)))
        XCTAssertEqual(odds.luck, 42.5)
        XCTAssertEqual(odds.tiers, [0.7, 0.25, 0.05])
        XCTAssertEqual(odds.loot["S"]?.map { $0.0 }, ["XP300", "SHARD1"])
        XCTAssertEqual(odds.effects.last?.count, 2)
        XCTAssertEqual(LuckOdds.pct(0.12), "12%")
        XCTAssertEqual(LuckOdds.pct(0.085), "8.5%")
        XCTAssertEqual(LuckOdds.num(0.5), "0.50")
        XCTAssertEqual(LuckOdds.num(3), "3")
        XCTAssertNil(LuckOdds(data: Data("{}".utf8)))
    }

    func testBottle() throws {
        let snapshot = try XCTUnwrap(StatV5Snapshot(JSONObject(["rule": "V5", "bottle_xp": NSNumber(value: 1_200), "shoes": [Any]()])))
        XCTAssertEqual(snapshot.bottleXp, 1_200)
        let pour = try XCTUnwrap(BottlePour(JSONObject(["ok": NSNumber(value: true), "poured": NSNumber(value: 1_200), "levels": NSNumber(value: 1)])))
        XCTAssertEqual(pour.poured, 1_200)
        func shoe(_ id: Int64, level: Int, origin: String = "FREE_DRAW", status: String = "OWNED") -> ServerSneaker? {
            ServerSneaker(JSONObject(["id": NSNumber(value: id), "level": NSNumber(value: level), "max_level": NSNumber(value: 20),
                                      "origin": origin, "status": status, "chain_state": "APP"]))
        }
        let shoes = [shoe(1, level: 3), shoe(2, level: 20), shoe(3, level: 5, origin: "IMPORT"), shoe(4, level: 2, status: "LISTED")].compactMap { $0 }
        XCTAssertEqual(BottlePour.targets(shoes).map(\.id), [1])
    }
}
