import XCTest
@testable import StepUp

/// 러닝 홈 · 출발 전 점검 · 달리는 중 규칙 — 안드로이드 `RunnerLevel` · `DailyRewardsBar` · `RunV4Lines` · `ShoeLowAlert` · `GpsSignal` 과 같은 값
final class RunHomeRulesTests: XCTestCase {
    private func data(_ json: String) -> Data { Data(json.utf8) }

    // MARK: - 러너 레벨

    func testRunnerLevelParsesServerValues() throws {
        let level = try XCTUnwrap(RunRunnerLevel.parse(data("""
        {"enabled":true,"level":3,"max_level":30,"steps":25000,"level_steps":10000,"level_from":20000,"next_at":30000,"to_next":5000,"energy_max":6.6,"energy_minutes":24}
        """)))
        XCTAssertEqual(level.level, 3)
        XCTAssertEqual(level.stepsToNext, 5000)
        XCTAssertEqual(level.progress, 0.5, accuracy: 1e-9)
        XCTAssertEqual(level.energyMinutes, 24)
        XCTAssertFalse(level.isMax)
    }

    func testRunnerLevelFillsMissingFieldsByContract() throws {
        // 레벨이 없으면 걸음으로 — 1 + 걸음 ÷ 1만, 다음 레벨은 레벨 × 1만
        let level = try XCTUnwrap(RunRunnerLevel.parse(data(#"{"steps":12345}"#)))
        XCTAssertEqual(level.level, 2)
        XCTAssertEqual(level.levelFrom, 10_000)
        XCTAssertEqual(level.nextAt, 20_000)
        XCTAssertEqual(level.stepsToNext, 7_655)
    }

    func testRunnerLevelMaxHasNoNext() throws {
        let level = try XCTUnwrap(RunRunnerLevel.parse(data(#"{"level":30,"max_level":30,"steps":400000,"next_at":null,"to_next":null}"#)))
        XCTAssertTrue(level.isMax)
        XCTAssertNil(level.stepsToNext)
        XCTAssertEqual(level.progress, 1)
        XCTAssertNil(RunRunnerLevel.parse(data("[]")))
    }

    // MARK: - 오늘의 보상

    func testDailyRewardsParseAndBar() throws {
        let state = try XCTUnwrap(RunDailyRewards.parse(data("""
        {"rule":"REWARD_STEPS","day":"2026-12-02","reward_steps_today":3000,"goal":6000,"goal_bonus":15,"streak":3,
         "ticks":[{"steps":2000,"kind":"BOX","got":true},{"steps":4000,"kind":"BOX","got":false},{"steps":6000,"kind":"GOAL","got":false}]}
        """), fetchedAt: 0))
        let bar = RunDailyBar.of(state, today: "2026-12-02", pendingSteps: 500)
        XCTAssertTrue(bar.known)
        XCTAssertEqual(bar.slots.map(\.position), [1.0 / 3, 2.0 / 3, 1.0])
        // 2,000(1/3) 과 4,000(2/3) 사이의 절반
        XCTAssertEqual(bar.confirmedFraction, 0.5, accuracy: 1e-9)
        XCTAssertGreaterThan(bar.pendingFraction, bar.confirmedFraction)
        XCTAssertEqual(bar.next, RunDailyBar.Next(stepsLeft: 1000, box: true, goal: false, bonus: nil))
        XCTAssertFalse(bar.allGot)
        XCTAssertEqual(bar.streak, 3)
    }

    func testDailyRewardsOtherDayIsUnknown() throws {
        let state = try XCTUnwrap(RunDailyRewards.parse(data(#"{"day":"2026-12-01","reward_steps_today":9000,"goal":6000,"ticks":[{"steps":6000,"kind":"GOAL","got":true}]}"#), fetchedAt: 0))
        let bar = RunDailyBar.of(state, today: "2026-12-02", pendingSteps: 0)
        XCTAssertFalse(bar.known)
        XCTAssertEqual(bar.rewardSteps, 0)
        XCTAssertFalse(bar.slots.contains { $0.got })
        XCTAssertNil(bar.next)
    }

    func testDailyRewardsOldRuleOrOldServerHidesBar() {
        XCTAssertNil(RunDailyRewards.parse(data(#"{"rule":"OLD","reward_steps_today":10}"#), fetchedAt: 0))
        XCTAssertNil(RunDailyRewards.parse(data(#"{"steps_day":10}"#), fetchedAt: 0))
    }

    func testDailyRewardsLegacyTicksFromRunBoxes() throws {
        let state = try XCTUnwrap(RunDailyRewards.parse(data(#"{"day":"2026-12-02","reward_steps_today":7000,"goal":6000,"goal_paid":15,"run_boxes":[{"steps":3000,"got":true}]}"#), fetchedAt: 0))
        XCTAssertEqual(state.ticks, [
            RunDailyRewards.Tick(steps: 3000, kind: .box, got: true),
            RunDailyRewards.Tick(steps: 6000, kind: .goal, got: true),
        ])
        XCTAssertTrue(RunDailyBar.of(state, today: "2026-12-02", pendingSteps: 0).allGot)
    }

    func testSupTextRoundsDown() {
        XCTAssertEqual(RunDailyBar.supText(24), "24")
        XCTAssertEqual(RunDailyBar.supText(20.5), "20.5")
        XCTAssertEqual(RunDailyBar.supText(16.259), "16.25")
        XCTAssertEqual(RunDailyBar.supText(1234.5), "1,234.5")
    }

    // MARK: - 신발

    private func shoe(now: Int, max: Int, percent: Double, comfort: Int = 0, efficiency: Int = 0, faction: String = "NONE") -> RunShoe {
        RunShoe(id: 7, faction: faction, rarity: "COMMON", level: 1, efficiencyBps: efficiency, comfortBps: comfort,
                durability: percent, durabilityNow: now, durabilityMax: max)
    }

    func testShoeMinutesAndLowWarning() {
        // 1분마다 5 — 내구도 1 = 12초
        let full = shoe(now: 1200, max: 1200, percent: 100)
        XCTAssertEqual(full.earnMinutes, 240)
        XCTAssertNil(full.lowMinutes)
        let low = shoe(now: 40, max: 1200, percent: 3)
        XCTAssertEqual(low.earnMinutes, 8)
        XCTAssertEqual(low.lowMinutes, 8)
        XCTAssertTrue(low.repairUrgent)
        XCTAssertTrue(shoe(now: 0, max: 1200, percent: 0).wornOut)
    }

    func testCheckLinePicksWhatEndsFirst() {
        let full = shoe(now: 1200, max: 1200, percent: 100)
        // 에너지를 모르면 분을 약속하지 않는다
        XCTAssertEqual(RunShoeCheckLine.of(shoe: full, energySteps: nil), .ready)
        // 에너지 5.5 = 3,300보 = 20분 — 신발 240분보다 먼저
        XCTAssertEqual(RunShoeCheckLine.of(shoe: full, energySteps: RunEnergy.earnableSteps(energy: 5.5)), .energyEnds(minutes: 20))
        XCTAssertEqual(RunShoeCheckLine.of(shoe: full, energySteps: 100_000), .earns(minutes: 240))
        XCTAssertEqual(RunShoeCheckLine.of(shoe: shoe(now: 0, max: 1200, percent: 0), energySteps: 0), .wornNoEnergy)
        XCTAssertEqual(RunShoeCheckLine.of(shoe: shoe(now: 0, max: 1200, percent: 0), energySteps: 500), .wornOut)
        XCTAssertEqual(RunShoeCheckLine.of(shoe: full, energySteps: 0), .ready)
    }

    func testEnergyMinutes() {
        XCTAssertEqual(RunEnergy.earnableSteps(energy: 10), 6000)
        // 착화감 20% — 같은 에너지로 더 걷는다
        XCTAssertEqual(RunEnergy.earnableSteps(energy: 10, efficiency: 0.8), 7500)
        XCTAssertEqual(RunEnergy.minutesLeft(energy: 10, shoe: nil), 36)
        XCTAssertEqual(RunEnergy.minutesLeft(energy: 0, shoe: nil), 0)
        XCTAssertNil(RunEnergy.minutesLeft(energy: nil, shoe: nil))
    }

    func testBoostAndFactionLikeAndroid() {
        XCTAssertEqual(shoe(now: 10, max: 10, percent: 100, efficiency: 450).boostBps, 450)
        // 다 닳으면 배수 0 → 0
        XCTAssertEqual(shoe(now: 0, max: 10, percent: 0, efficiency: 450).boostBps, 0)
        XCTAssertEqual(shoe(now: 10, max: 10, percent: 100).serverFaction, "FIRE")
        XCTAssertEqual(shoe(now: 10, max: 10, percent: 100, faction: "WIND").serverFaction, "WIND")
    }

    func testShoeDecodesServerRow() throws {
        let rows = try JSONDecoder().decode([RunShoe].self, from: data("""
        [{"id":3,"faction":"NONE","rarity":"EPIC","level":4,"efficiency_bps":1200,"comfort_bps":300,"durability":55.5,
          "equipped":true,"model_id":1311,"durability_now":555,"durability_max":1000,"token_id":null}]
        """))
        XCTAssertEqual(rows.first?.percent, 55)
        XCTAssertEqual(rows.first?.nameKey, "shoe_1311")
        XCTAssertEqual(rows.first?.tierKey, "shoe_tier_epic")
    }

    // MARK: - 달리는 중

    func testWearPreviewAndLowAlerts() {
        let wear = RunShoeWear(durabilityNow: 100, durabilityMax: 500)
        XCTAssertEqual(wear.percentAt(0), 20)
        // 다 채운 1분마다 5
        XCTAssertEqual(wear.percentAt(59), 20)
        XCTAssertEqual(wear.percentAt(600), 10)
        XCTAssertEqual(wear.lifeSec, 1200)
        XCTAssertTrue(wear.wornOut(activeSec: 1200))
        XCTAssertEqual(RunShoeLowAlert.startFloor(startPercent: 20), 20)
        XCTAssertEqual(RunShoeLowAlert.startFloor(startPercent: 50), RunShoeLowAlert.none)
        XCTAssertEqual(RunShoeLowAlert.crossed(floor: RunShoeLowAlert.none, nowPercent: 19), 20)
        XCTAssertEqual(RunShoeLowAlert.crossed(floor: RunShoeLowAlert.none, nowPercent: 9), 10)
        XCTAssertNil(RunShoeLowAlert.crossed(floor: 10, nowPercent: 9))
        XCTAssertNil(RunShoeLowAlert.crossed(floor: RunShoeLowAlert.none, nowPercent: 0))
    }

    func testGpsSignalAndLaps() {
        XCTAssertFalse(RunGpsSignal.isLost(sinceFixMs: 30_000, stepsSinceFix: 100))
        XCTAssertFalse(RunGpsSignal.isLost(sinceFixMs: 40_000, stepsSinceFix: 39))
        XCTAssertTrue(RunGpsSignal.isLost(sinceFixMs: 40_000, stepsSinceFix: 40))
        XCTAssertEqual(RunLaps.crossed(count: 0, km: 0.99), 0)
        XCTAssertEqual(RunLaps.crossed(count: 1, km: 3.2), 2)
        XCTAssertEqual(RunLaps.splits([300_000, 610_400]), [300, 310])
    }

    func testEngineRecordsLapsFromStepDistance() {
        var engine = RunEngine(startedAt: 0)
        // 경로가 없으면 걸음 거리 — 1km 를 넘을 만큼 걷는다
        engine.onPedometer(total: 2_000, now: 60_000)
        XCTAssertGreaterThanOrEqual(engine.liveKm, 1)
        XCTAssertEqual(engine.recordLaps(now: 300_000), Int(engine.liveKm.rounded(.down)))
        XCTAssertEqual(engine.recordLaps(now: 310_000), 0)
        XCTAssertEqual(engine.lastSplitSec.map { $0 > 0 }, true)
    }

    // MARK: - 하루 걸음

    func testDailyStepsSendsOnlyChangedDays() {
        let today = RunDaySteps(epochDay: 20_000, steps: 5_000, goal: 6_000)
        let yesterday = RunDaySteps(epochDay: 19_999, steps: 8_000, goal: 6_000)
        let zero = RunDaySteps(epochDay: 20_001, steps: 0, goal: 6_000)
        XCTAssertEqual(RunDailyStepsPlan.toSend([yesterday, today, zero], sent: [19_999: yesterday]), [today])
        let body = String(decoding: RunDailyStepsPlan.body([today]), as: UTF8.self)
        XCTAssertEqual(body, #"{"p_days":[{"epoch_day":20000,"goal":6000,"steps":5000}]}"#)
    }

    func testEpochDayIsLocalDate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        // 2026-12-02 00:30 KST = 2026-12-01 15:30 UTC — 이 폰 날짜(12-02)로 센다
        let date = Date(timeIntervalSince1970: 1_796_139_000)
        XCTAssertEqual(RunDailyStepsPlan.epochDay(date, calendar: calendar), 20_789)
        XCTAssertEqual(RunGameDay.of(1_796_139_000_000), "2026-12-02")
    }

    func testStepBoxParse() {
        XCTAssertEqual(RunStepBox.parse(data(#"{"on":true,"need":6000,"steps":7000,"got":true,"new":true}"#)),
                       RunStepBox(on: true, need: 6000, got: true, isNew: true, steps: 7000))
        XCTAssertEqual(RunStepBox.parse(data(#"{"on":false}"#))?.on, false)
    }

    func testRecordBodyCarriesShoeValues() {
        var run = SavedRun(owner: "u1", startedAt: 0, endedAt: 600_000, steps: 1000, durationSec: 600, elapsedSec: 600,
                           countedSteps: 1000, distanceMeters: 700, track: "", mockLocation: false, sneakerId: 3,
                           localVerdict: .clean, overspeedStopped: false)
        XCTAssertEqual(SupabaseRunServer.recordBody(run, withSneaker: true)["p_boost_bps"] as? Int, 0)
        XCTAssertEqual(SupabaseRunServer.recordBody(run, withSneaker: true)["p_faction"] as? String, "")
        run.boostBps = 450
        run.faction = "FIRE"
        XCTAssertEqual(SupabaseRunServer.recordBody(run, withSneaker: true)["p_boost_bps"] as? Int, 450)
        XCTAssertEqual(SupabaseRunServer.recordBody(run, withSneaker: true)["p_faction"] as? String, "FIRE")
    }

    func testCountdownTimeline() {
        XCTAssertEqual(RunCountdownTimeline.digit(at: 0), 3)
        XCTAssertEqual(RunCountdownTimeline.digit(at: 1_500), 2)
        XCTAssertEqual(RunCountdownTimeline.digit(at: 2_999), 1)
        XCTAssertEqual(RunCountdownTimeline.digit(at: 3_100), 0)
        XCTAssertNil(RunCountdownTimeline.digit(at: 3_200))
    }
}

/// 2차: 서버 규칙(shoe_rules_v4) 그대로의 수명 · 에너지 · 목표 · 러너 레벨 알림
final class RunServerRulesTests: XCTestCase {
    private func data(_ json: String) -> Data { Data(json.utf8) }

    private let rulesJSON = """
    {"grades":[{"rarity":"COMMON","point_rate_bps":100},{"rarity":"RARE","point_rate_bps":150}],
     "stats":{"worn_rate":0.3,"eff_wear_exp":1,"eff_energy_exp":1,"wear_per_minute":5,"steps_per_energy":600},
     "goal":{"min":4000,"max":20000,"default":6000,"step":500}}
    """

    func testLifeUsesEfficiencyPointMultiplier() throws {
        let rules = try XCTUnwrap(RunShoeRules.parse(data(rulesJSON)))
        // 150 · 포인트당 1% · 효율 포인트 50 이면 배수 1.5 → 1,200초(안드로이드 `lifeSecOf` 의 예)
        var shoe = RunShoe(id: 1, rarity: "COMMON", level: 5, durability: 10, durabilityNow: 150, durabilityMax: 1_500)
        shoe.pointsEfficiency = 50
        let applied = rules.apply(shoe, v5: false)
        XCTAssertEqual(applied.wearMult, 1.5, accuracy: 1e-9)
        XCTAssertEqual(applied.lifeSec(150), 1_200)
        XCTAssertEqual(applied.earnMinutes, 20)
        XCTAssertEqual(applied.wear?.lifeSec, 1_200)
        // 5판 신발 · 예전 신발은 배수 1
        XCTAssertEqual(rules.apply(shoe, v5: true).lifeSec(150), 1_800)
        shoe.origin = "IMPORT"
        XCTAssertEqual(rules.apply(shoe, v5: false).wearMult, 1)
    }

    func testEnergyMultiplierShortensEarnableSteps() {
        XCTAssertEqual(RunEnergy.earnableSteps(energy: 10, multiplier: 1.5), 4_000)
        XCTAssertEqual(RunEnergy.earnableSteps(energy: 10, multiplier: 0.5), 6_000)
    }

    func testLegacyServerHasNoPointSideEffects() throws {
        let rules = try XCTUnwrap(RunShoeRules.parse(data(#"{"grades":[{"rarity":"COMMON","point_rate_bps":100}]}"#)))
        XCTAssertEqual(rules.wornRate, 0)
        var shoe = RunShoe(id: 1, rarity: "COMMON", level: 5, durability: 10, durabilityNow: 150, durabilityMax: 1_500)
        shoe.pointsEfficiency = 50
        XCTAssertEqual(rules.apply(shoe, v5: false).wearMult, 1)
    }

    func testGoalFitLikeServer() {
        let goal = RunShoeRules.fallback.goal
        XCTAssertEqual(goal.fit(6_240), 6_000)
        XCTAssertEqual(goal.fit(6_260), 6_500)
        XCTAssertEqual(goal.fit(1_000), 4_000)
        XCTAssertEqual(goal.fit(99_999), 20_000)
    }

    private func level(_ json: String) -> RunnerLevel { RunnerLevel.parse(Data(json.utf8))! }

    func testRunnerLevelNotices() {
        let fresh = level(#"{"level":1,"steps":100,"boxes":{"free":0,"gift":0}}"#)
        XCTAssertNil(RunnerLevelNotices.of(seen: nil, now: fresh))
        let veteran = level(#"{"level":4,"steps":35000,"energy_minutes":26,"boxes":{"free":3,"gift":0}}"#)
        XCTAssertEqual(RunnerLevelNotices.of(seen: nil, now: veteran),
                       .welcome(level: 4, freeBoxes: 3, giftBoxes: 0, snapshot: RunnerSeen.of(veteran)))
        let seen = RunnerSeen(level: 9, freeBoxes: 8, giftBoxes: 1, energyMinutes: 36)
        let up = level(#"{"level":10,"steps":95000,"energy_minutes":36,"boxes":{"free":9,"gift":2}}"#)
        guard case .levelUp(let from, let to, let ef, let et, let free, let gift, let badge, _)? = RunnerLevelNotices.of(seen: seen, now: up) else {
            return XCTFail("레벨업이어야 한다")
        }
        XCTAssertEqual([from, to, free, gift], [9, 10, 1, 1])
        XCTAssertNil(ef)
        XCTAssertNil(et)
        XCTAssertEqual(badge, 10)
        XCTAssertNil(RunnerLevelNotices.of(seen: RunnerSeen.of(up), now: up))
        XCTAssertEqual(RunnerSeen.decode(seen.encode()), seen)
        XCTAssertNil(RunnerSeen.decode("x,1,2,"))
    }

    func testDailyRewardsWeekFields() throws {
        let state = try XCTUnwrap(RunDailyRewards.parse(data("""
        {"day":"2026-12-02","reward_steps_today":100,"goal":6000,"streak":3,"streak_best":9,"streak_box_in":4,
         "steps_week":20000,"week_target":42000,"week_got":false,"surge":{"steps":20000,"target":50000,"reward":30,"claimed":false},"ticks":[]}
        """), fetchedAt: 0))
        XCTAssertEqual(state.streakNow(today: "2026-12-02"), 2)
        XCTAssertNil(state.streakNow(today: "2026-12-03"))
        XCTAssertEqual(state.weekTarget, 42_000)
        XCTAssertEqual(state.surgeTarget, 50_000)
        XCTAssertEqual(state.streakBest, 9)
    }
}
