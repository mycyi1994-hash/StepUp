import XCTest
@testable import StepUp

/// 신발 · 뽑기 · 강화 · 아이템의 서버 답 읽기와 규칙 — 안드로이드 `DrawOddsTest` · `ShoeDrawStatusTest` · `ShoeNicknameTest` · `ItemsTest` 와 같은 값
final class EconomyModelsTests: XCTestCase {
    private func object(_ json: String) -> JSONObject {
        guard let value = JSONObject(data: Data(json.utf8)) else {
            XCTFail("JSON 을 읽지 못했다: \(json)")
            return JSONObject([:])
        }
        return value
    }

    // MARK: - JSON

    func testJsonReadsNumbersAsTextAndSkipsBooleans() {
        let o = object(#"{"a": "12.5", "b": 3, "c": true, "d": null, "e": "1000001"}"#)
        XCTAssertEqual(o.double("a"), 12.5)
        XCTAssertEqual(o.int("b"), 3)
        XCTAssertNil(o.double("c"))
        XCTAssertEqual(o.bool("c"), true)
        XCTAssertNil(o.int("d"))
        XCTAssertFalse(o.has("d"))
        XCTAssertEqual(o.int64("e"), 1_000_001)
    }

    func testJsonTakesFirstRowOfTable() {
        let o = object(#"[{"balance": 10.5, "energy_max": 10, "energy_left": 4.25, "equipped_id": 77}]"#)
        let state = EconomyState(o)
        XCTAssertEqual(state?.balance, 10.5)
        XCTAssertEqual(state?.energyLeft, 4.25)
        XCTAssertEqual(state?.equippedId, 77)
    }

    func testIsoMillis() {
        XCTAssertEqual(EconomyTime.millis("1970-01-01T00:00:01.500+00:00"), 1_500)
        XCTAssertEqual(EconomyTime.millis("1970-01-01 00:00:02+00"), 2_000)
        XCTAssertNil(EconomyTime.millis("어제"))
    }

    // MARK: - 신발

    private let sneakerJSON = #"""
    [{"id": 41, "faction": "NONE", "rarity": "EPIC", "variant": 1, "level": 3, "max_level": 26,
      "efficiency_bps": 2500, "comfort_bps": 2000, "durability": 60, "equipped": true, "origin": "FREE_DRAW",
      "chain_state": "APP", "status": "OWNED", "mint_number": 12, "model_id": 1203, "km_run": 1.5, "lock_km": 5,
      "durability_now": 600, "durability_max": 1000, "points_total": 6, "points_free": 2, "points_efficiency": 2,
      "points_comfort": 1, "points_durability": 1, "points_respec": false, "repair_cost_per_unit": 0.0123}]
    """#

    func testSneakerRow() throws {
        let rows = try XCTUnwrap(JSONObject.rows(Data(sneakerJSON.utf8)))
        let shoe = try XCTUnwrap(rows.compactMap { ServerSneaker($0) }.first)
        XCTAssertEqual(shoe.id, 41)
        XCTAssertEqual(shoe.rarity, .epic)
        XCTAssertEqual(shoe.modelId, 1203)
        XCTAssertEqual(shoe.missingDurability, 400)
        // 서버 repair_core 와 같은 반올림(소수 넷째 자리)
        XCTAssertEqual(shoe.fullRepairCost, 4.92, accuracy: 0.00001)
        XCTAssertEqual(shoe.minutesLeft, 120)
        XCTAssertEqual(shoe.minutesFull, 200)
        XCTAssertEqual(shoe.durabilityPercent, 60)
        XCTAssertEqual(shoe.efficiencyIndex, 125)
        XCTAssertEqual(shoe.comfortIndex, 125)
        XCTAssertTrue(shoe.hasPoints)
        XCTAssertTrue(shoe.inApp)
        XCTAssertEqual(PointsDraft.capacity(shoe, luck: 0), 6)
        XCTAssertEqual(PointsDraft.floor(shoe, luck: 0), PointsDraft(efficiency: 2, comfort: 1, durability: 1, luck: 0))
    }

    func testShoeArtAndNameKeys() {
        XCTAssertEqual(ShoeArt.imageName(modelId: 1203, rarity: .epic, variant: 0), "shoe_1203")
        // 일반 신발(도감 모델 없음)은 예전 도감의 불 그림 — 일반 변형 0 ~ 3 은 10 ~ 13 번
        XCTAssertEqual(ShoeArt.imageName(modelId: nil, rarity: .common, variant: 2), "sneaker_fire_12")
        XCTAssertEqual(ShoeArt.imageName(modelId: nil, rarity: .common, variant: 9), "sneaker_fire_13")
        XCTAssertEqual(ShoeArt.legacyIndex(rarity: .finish, variant: 1), 2)
        XCTAssertEqual(ShoeArt.nameKey(modelId: nil, faction: "NONE", rarity: .common, variant: 0), "nft_fire_10")
        XCTAssertEqual(ShoeArt.nameKey(modelId: nil, faction: "WATER", rarity: .rare, variant: 1), "nft_water_07")
        XCTAssertEqual(ShoeArt.nameKey(modelId: 1330, faction: "NONE", rarity: .finish, variant: 0), "shoe_1330")
        // 앱이 모르는 새 모델 — 다른 신발 이름을 쓰지 않는다
        XCTAssertNil(ShoeArt.nameKey(modelId: 1401, faction: "NONE", rarity: .finish, variant: 0))
        XCTAssertEqual(ShoeArt.imageName(modelId: 1401, rarity: .finish, variant: 0), "sneaker_fire_01")
        // 예전 도감의 다른 속성 그림
        XCTAssertEqual(ShoeArt.imageName(modelId: nil, faction: "WATER", rarity: .rare, variant: 1), "sneaker_water_07")
        XCTAssertEqual(ShoeArt.imageName(modelId: nil, faction: "LIGHTNING", rarity: .epic, variant: 0), "sneaker_lightning_03")
        XCTAssertEqual(ShoeArt.grade(.common).front, nil)
        XCTAssertEqual(ShoeArt.grade(.redline, small: true).frame, "shoe_grade_redline_frame_small")
    }

    func testNicknameRules() {
        XCTAssertNil(ShoeNickname.clean("   \n\t "))
        XCTAssertEqual(ShoeNickname.clean("  새벽\n강변   러너 "), "새벽 강변 러너")
        XCTAssertEqual(ShoeNickname.clean(String(repeating: "가", count: 30))?.count, ShoeNickname.maxLength)
        let encoded = ShoeNickname.encode([7: "빨강", 3: "파랑"])
        XCTAssertEqual(encoded, "3\t파랑\n7\t빨강")
        XCTAssertEqual(ShoeNickname.decode(encoded), [3: "파랑", 7: "빨강"])
        XCTAssertEqual(ShoeNickname.decode("x\t이름\n5\t \n9\t좋아"), [9: "좋아"])
    }

    func testRepairAnswer() {
        let changed = RepairResult(object(#"{"ok": false, "code": "QUOTE_CHANGED", "cost": 3.5, "free": false, "units": 100}"#))
        XCTAssertEqual(changed?.ok, false)
        XCTAssertEqual(changed?.code, "QUOTE_CHANGED")
        let done = RepairResult(object(#"{"ok": true, "durability": 100, "units": 400, "cost": 0, "free": true, "balance": 12}"#))
        XCTAssertEqual(done?.free, true)
        XCTAssertEqual(done?.balance, 12)
    }

    func testPointsPreviewNeedsOkAndMatchingShoe() throws {
        XCTAssertNil(PointsPreview(object(#"{"ok": false}"#)))
        let preview = try XCTUnwrap(PointsPreview(object(#"""
        {"ok": true, "basis": {"source": "MINE", "runs": 4, "days": 3}, "total": 6,
         "now": {"efficiency": 2, "comfort": 1, "durability": 1},
         "per_point": {"efficiency": 0.8, "comfort": -1, "durability": 0.2},
         "recommend": {"efficiency": 2, "comfort": 0, "durability": 0}}
        """#)))
        XCTAssertEqual(preview.mine, true)
        XCTAssertEqual(preview.perComfort, 0)
        XCTAssertEqual(preview.recommend?.sum, 2)
        let shoe = try XCTUnwrap(JSONObject.rows(Data(sneakerJSON.utf8))?.compactMap { ServerSneaker($0) }.first)
        XCTAssertTrue(preview.matches(shoe))
    }

    func testStatV5OnlyWhenRuleIsV5() {
        let off = StatV5Snapshot(object(#"{"rule": "V4", "shoes": [{"id": 41, "luck": 12, "points_luck": 0}]}"#))
        XCTAssertNil(off?.shoe(41))
        let on = StatV5Snapshot(object(#"{"rule": "V5", "shoes": [{"id": 41, "luck": 12, "points_luck": 2, "damaged": true}]}"#))
        XCTAssertEqual(on?.shoe(41)?.pointsLuck, 2)
        XCTAssertEqual(on?.shoe(41)?.damaged, true)
    }

    // MARK: - 뽑기

    func testDrawOddsReadsServerTable() throws {
        let odds = try XCTUnwrap(DrawOdds(object(#"""
        {"pools": [{"pool": "FREE", "odds": [{"rarity": "COMMON", "permille": 790}, {"rarity": "RARE", "permille": 200},
                                             {"rarity": "EPIC", "permille": 10}]},
                   {"pool": "PREMIUM", "odds": [{"rarity": "RARE", "permille": 600}, {"rarity": "REDLINE", "permille": 25},
                                                {"rarity": "FINISH", "permille": 5}, {"rarity": "NOPE", "permille": 1}]}]}
        """#)))
        XCTAssertEqual(odds.free.map { $0.1 }, [790, 200, 10])
        XCTAssertEqual(odds.premium.map { $0.0 }, [.rare, .redline, .finish])
        XCTAssertEqual(DrawOdds.percent(790), "79")
        XCTAssertEqual(DrawOdds.percent(25), "2.5")
        XCTAssertEqual(DrawOdds.percent(5), "0.5")
        XCTAssertNil(DrawOdds(object(#"{"pools": []}"#)))
    }

    func testStoreEditionPremiumIsGiftOnly() {
        // 지갑 혜택 줄(gift · run)이 남아 있어도 스토어 판은 선물(reward_left)만 보이고 뽑는다
        let status = DrawStatus(dailyLeft: 1, dailyTotal: 1, signupLeft: 3, giftLeft: 2, runLeft: 1, rewardLeft: 0)
        XCTAssertEqual(status.freeLeft, 4)
        XCTAssertEqual(status.shownLeft(.premium), 0)
        XCTAssertFalse(status.canDraw(.premium))
        XCTAssertEqual(status.left(.premium), 3)
        let gift = DrawStatus(rewardLeft: 2)
        XCTAssertTrue(gift.canDraw(.premium))
        XCTAssertFalse(gift.canDraw(.free))
    }

    private func shoe(_ id: Int64, origin: String) -> ServerSneaker? {
        ServerSneaker(JSONObject(["id": NSNumber(value: id), "origin": origin, "rarity": "RARE"]))
    }

    func testJudgePending() {
        let marker = PendingDraw(kind: .free, newestBefore: 10, leftBefore: 3, startedAt: 0, account: "u1")
        let shoes = [shoe(9, origin: "FREE_DRAW"), shoe(11, origin: "BONUS_DRAW"), shoe(12, origin: "FREE_DRAW")].compactMap { $0 }
        XCTAssertEqual(DrawRules.judge(marker, shoes: shoes, status: nil), .found(12))
        let none = [shoe(9, origin: "FREE_DRAW")].compactMap { $0 }
        XCTAssertEqual(DrawRules.judge(marker, shoes: none, status: DrawStatus(dailyLeft: 3)), .notStarted)
        // 수는 줄었는데 신발이 없다 — 단정하지 않는다
        XCTAssertEqual(DrawRules.judge(marker, shoes: none, status: DrawStatus(dailyLeft: 2)), .unknown)
        XCTAssertEqual(DrawRules.judge(marker, shoes: none, status: nil), .unknown)
        var numbered = marker
        numbered.shoeId = 50
        XCTAssertEqual(DrawRules.judge(numbered, shoes: none, status: nil), .gone)
    }

    func testDrawStopFromRefusal() {
        XCTAssertEqual(DrawStop.of(rejection: "무료 뽑기가 남아 있지 않습니다 (23514)"), .noFree)
        XCTAssertEqual(DrawStop.of(rejection: "먼저 지갑을 연결해 주세요"), .noPremium)
        XCTAssertEqual(DrawStop.of(rejection: "다른 까닭"), .other)
    }

    func testBoxBlocks() throws {
        let boxes = try XCTUnwrap(BoxStatus(object(#"""
        {"daily_free": 1, "normal_price": 40, "normal_limit": 3, "normal_bought": 3, "premium_price": 600,
         "premium_limit": 1, "premium_bought": 0, "balance": 100, "run_boxes": [{"steps": 3000, "got": true}, {"steps": 6000}]}
        """#)))
        XCTAssertEqual(boxes.block(.normal), .limit)
        XCTAssertEqual(boxes.block(.premium), .balance)
        XCTAssertEqual(boxes.runBoxes.filter(\.got).count, 1)
        XCTAssertEqual(DrawStore.boxRefusalKey("SUP가 부족합니다"), "boxes_refused_not_enough")
        XCTAssertEqual(DrawStore.boxRefusalKey("상급 상자는 한 주에 1개까지 살 수 있어요"), "boxes_block_limit_week")
    }

    // MARK: - 강화

    func testForgeAnswers() throws {
        XCTAssertEqual(ForgeXp.materials(object(#"{"error": "RUNNING"}"#)), .error("RUNNING"))
        guard case .ok(let materials)? = ForgeXp.materials(object(#"""
        {"ok": true, "target": {"level": 2, "max_level": 20, "need": 4000, "pct": 12.5},
         "items": [{"id": 5, "rarity": "COMMON", "level": 1, "value": 900, "pct": 22.5, "precious": []},
                   {"id": 6, "rarity": "RARE", "level": 3, "value": 3100, "precious": ["LEVELED"]},
                   {"id": 7, "rarity": "COMMON", "level": 1, "value": 0, "block": "EQUIPPED"},
                   {"id": 8, "rarity": "COMMON", "level": 1, "value": 800}],
         "crit": {"chance": 0.1, "mult": 2}, "max_materials": 10}
        """#)) else { return XCTFail("재료를 읽지 못했다") }
        XCTAssertEqual(materials.targetNeed, 4000)
        XCTAssertEqual(materials.items.count, 4)
        // 남는 신발 넣기 — 막힌 · 아까운 신발은 빼고 값이 낮은 것부터
        XCTAssertEqual(ForgeXp.bulkPick(materials.items, max: 10), [8, 5])
        XCTAssertEqual(ForgeXp.bulkPick(materials.items, max: 1), [8])

        guard case .ok(let quote)? = ForgeXp.quote(object(#"""
        {"ok": true, "quote_version": "abc", "before": {"level": 2, "need": 4000},
         "after": {"level": 3, "pct": 4.1, "levels": 1}, "gain": 4200, "overflow_possible": false}
        """#)) else { return XCTFail("견적을 읽지 못했다") }
        XCTAssertEqual(quote.quoteVersion, "abc")
        XCTAssertEqual(quote.levels, 1)
        XCTAssertEqual(ForgeXp.tenths(quote.gain, need: quote.needBefore), 1050)
        XCTAssertEqual(ForgeXp.formatGain(1050), "+105.0%")
        XCTAssertEqual(ForgeXp.formatChance(0.1), "10%")
        XCTAssertEqual(ForgeXp.formatChance(0.125), "12.5%")
        XCTAssertEqual(ForgeXp.formatMult(2), "2")
        XCTAssertEqual(ForgeXp.formatMult(1.5), "1.5")

        XCTAssertEqual(ForgeXp.quote(object(#"{"error": "QUOTE_CHANGED"}"#)), .error("QUOTE_CHANGED"))
        guard case .ok(let result)? = ForgeXp.result(object(#"""
        {"ok": true, "kind": "XP", "level_before": 2, "level_after": 3, "levels": 1, "gain": 4200, "pct_after": 4.1,
         "crits": 1, "overflow": 0, "level_boxes": []}
        """#)) else { return XCTFail("결과를 읽지 못했다") }
        XCTAssertEqual(result.levelAfter, 3)
        XCTAssertEqual(result.crits, 1)
    }

    // MARK: - 아이템

    private func bag(booster: Int = 1, double: Int = 1, drink: Int = 1, event: Double? = nil) -> Bag {
        Bag(items: [
            BagItem(kind: .runBooster, value: 1.5, qty: booster),
            BagItem(kind: .rewardDouble, value: 2, qty: double),
            BagItem(kind: .energyDrink, value: 0.5, qty: drink),
            BagItem(kind: .durabilityReset, value: nil, qty: 1),
        ], event: event.map { RewardEvent(title: "e", mult: $0, endsAtMs: 10_000) }, boostUntilMs: nil)
    }

    func testBagReadsServerAndSkipsUnknownKinds() throws {
        let read = try XCTUnwrap(Bag(object(#"""
        {"items": [{"kind": "RUN_BOOSTER", "value": 1.5, "qty": 2}, {"kind": "NEW_THING", "qty": 3},
                   {"kind": "ENERGY_RESET", "qty": 1}],
         "event": {"title": "주말", "mult": 2, "ends_at": "1970-01-01T00:00:10+00:00"}, "boost_until": null}
        """#)))
        XCTAssertEqual(read.items.map(\.kind), [.runBooster, .energyReset])
        XCTAssertEqual(read.total, 3)
        XCTAssertEqual(read.event?.endsAtMs, 10_000)
        XCTAssertEqual(read.activeRewardMult(now: 5_000), 2)
        XCTAssertEqual(read.activeRewardMult(now: 20_000), 1)
    }

    func testRunItemPicks() {
        var picks: Set<ItemKind> = []
        picks = RunItemPicks.toggle(picks, .runBooster)
        picks = RunItemPicks.toggle(picks, .energyDrink)
        XCTAssertEqual(picks, [.runBooster, .energyDrink])
        // 같은 묶음의 다른 것을 누르면 바꾼다
        picks = RunItemPicks.toggle(picks, .rewardDouble)
        XCTAssertEqual(picks, [.rewardDouble, .energyDrink])
        // 바로 쓰는 아이템은 고르지 않는다
        XCTAssertEqual(RunItemPicks.toggle(picks, .durabilityReset), picks)
        XCTAssertEqual(RunItemPicks.toggle(picks, .rewardDouble), [.energyDrink])
        XCTAssertEqual(RunItemPicks.rewardMult([.rewardDouble], bag: bag()), 2)
        XCTAssertEqual(RunItemPicks.energyFactor([.energyDrink], bag: bag()), 0.5)
        // 보상 ×2 이벤트가 켜져 있으면 ×1.5 · ×2 아이템은 쓸모가 없다
        XCTAssertTrue(RunItemPicks.covered(.runBooster, bag: bag(event: 2), now: 0))
        XCTAssertTrue(RunItemPicks.covered(.rewardDouble, bag: bag(event: 2), now: 0))
        XCTAssertFalse(RunItemPicks.covered(.rewardDouble, bag: bag(event: 1.5), now: 0))
        XCTAssertEqual(RunItemPicks.keepUseful([.runBooster, .energyDrink], bag: bag(drink: 0), now: 0), [.runBooster])
    }

    func testItemUseErrors() {
        XCTAssertEqual(ItemUseError.key("내구도가 이미 가득합니다"), "bag_err_full")
        XCTAssertEqual(ItemUseError.key("오늘 쓴 에너지가 없습니다"), "bag_err_no_energy")
        XCTAssertEqual(ItemUseError.key("뭔가"), "bag_err_generic")
    }
}
