import SwiftUI
import XCTest
@testable import StepUp

/// 신발 탭 · 아이템 탭 — 안드로이드 `ShoesV3AShotsTest` · `ItemsV3ShotsTest` 와 같은 장면 이름 · 같은 견본 값.
/// 숫자는 화면 확인용 견본이다(앱은 서버 값만 쓴다).
final class ShoesItemsShotsTests: ShotTestCase {
    /// 안드로이드 견본 `shoe(id, rarity, level, model, now, max, equipped, eff, comfort)`
    private func shoe(_ id: Int64, _ rarity: String, _ level: Int, _ model: Int, _ now: Int, _ max: Int,
                      equipped: Bool = false, eff: Int = 600, comfort: Int = 300) -> ServerSneaker {
        ServerSneaker(JSONObject([
            "id": NSNumber(value: id), "faction": "NONE", "rarity": rarity, "variant": NSNumber(value: 0), "level": NSNumber(value: level),
            "max_level": NSNumber(value: 20), "efficiency_bps": NSNumber(value: eff), "comfort_bps": NSNumber(value: comfort),
            "durability": NSNumber(value: Double(now) * 100 / Double(max)), "equipped": NSNumber(value: equipped), "origin": "FREE_DRAW",
            "chain_state": "APP", "status": "OWNED", "mint_number": NSNumber(value: 5_000 + id % 100), "model_id": NSNumber(value: model),
            "durability_now": NSNumber(value: now), "durability_max": NSNumber(value: max), "points_total": NSNumber(value: 0),
            "repair_cost_per_unit": NSNumber(value: 0.12),
        ]))!
    }

    private var shoes: [ServerSneaker] {
        // 안드로이드 견본 id 1 ~ 6(받은 때 = 기준 − id × 1초 — 1 이 가장 최근). iOS 는 서버 번호가 클수록 최근이라 10 − k 로 둔다
        [
            shoe(9, "COMMON", 1, 1112, 145, 150, equipped: true, eff: 500, comfort: 470),
            shoe(8, "RARE", 2, 1107, 130, 160, eff: 900),
            shoe(7, "EPIC", 3, 1201, 95, 210, eff: 1_400, comfort: 580),
            shoe(6, "RARE", 1, 1110, 155, 160, eff: 700),
            shoe(5, "LEGENDARY", 4, 1301, 40, 300, eff: 2_200),
            shoe(4, "RARE", 1, 1115, 120, 160),
        ]
    }

    /// 5판 견본(안드로이드 id k: 행운 = 12 + k × 9, 착화감 +2 + k %) — k = 10 − 서버 번호
    private func v5(_ s: ServerSneaker) -> StatV5Snapshot.Shoe {
        let k = Double(10 - s.id)
        return StatV5Snapshot.Shoe(luck: 12 + k * 9, pointsLuck: 0, comfortPct: 2 + k, damaged: false)
    }

    @MainActor func testMine() {
        let list = shoes
        shotBoth("SHOES_A_01_mine") {
            VStack(spacing: 0) {
                StepUpTabs(items: [L("shoes_section_mine"), L("tab_draw")], selected: 0) { _ in }
                    .padding(.horizontal, 20).padding(.top, 6)
                MyShoesList(
                    shoes: list, equipped: list.first { $0.equipped },
                    name: { ShoesStore.modelName($0) },
                    stats: { ShoeStats.v3($0, tops: ShoeGradeTops.fallback, v5: self.v5($0)) },
                    sort: .recent, filter: .constant(nil), onOpen: { _ in }, onRepair: { _ in }, onSort: {}, onOpenDex: {}
                )
            }
            .background(StepUpColors.background)
            .ignoresSafeArea(edges: .top)
        }
    }

    @MainActor func testItemsTab() {
        let cards: [ItemsTabView.Card] = [
            .item(.runBooster, qty: 2, value: 1.5, noShoe: false),
            .item(.rewardDouble, qty: 1, value: 2, noShoe: false),
            .item(.energyDrink, qty: 1, value: 0.5, noShoe: false),
            .item(.durabilityReset, qty: 1, value: nil, noShoe: false),
            .item(.energyReset, qty: 0, value: nil, noShoe: false),
            .box(.free, qty: 3, canOpen: true, checking: false),
        ]
        shotBoth("ITEMS_01_tab") {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("tab_items")).font(StepUpFont.sans(30, .extraBold)).tracking(-0.045 * 30)
                        .foregroundStyle(StepUpColors.label).padding(.horizontal, 20).padding(.top, 6)
                    BagHeadCard(total: 8, filter: .constant(.all)).padding(.horizontal, 16).padding(.top, 12)
                    ForEach(0..<2, id: \.self) { row in
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(cards[row * 3..<row * 3 + 3]) { card in
                                BagCardView(card: card, onTap: {}, onAction: {})
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                        .padding(.top, row == 0 ? 16 : 10)
                    }
                }
            }
            .background(StepUpColors.background)
            .ignoresSafeArea(edges: .top)
        }
    }

    @MainActor func testDex() {
        let list = shoes
        shotBoth("SHOES_A_13_dex") {
            SneakerDexView(shoes: list, name: { ShoesStore.modelName($0) }, onOpen: { _ in })
                .ignoresSafeArea(edges: .top)
        }
    }

    // MARK: - 신발 상세 · 이름 바꾸기 · 뽑기 · 기회 내역

    @MainActor private func detail(_ target: ServerSneaker) -> some View {
        ShoeDetailContent(
            shoe: target, name: ShoesStore.modelName(target), stats: ShoeStats.v3(target, tops: ShoeGradeTops.fallback, v5: v5(target)),
            xpPct: 38, anyWorn: true, wearing: target.equipped, toast: nil,
            onBack: {}, onMore: {}, onRename: {}, onRepair: {}, onUpgrade: {}, onPoints: {}, onLuck: {}, onWear: {}
        )
        .background(StepUpColors.background)
    }

    @MainActor func testDetail() {
        let list = shoes
        shotBoth("SHOES_A_02_detail") { self.detail(list[1]).ignoresSafeArea(edges: .top) }
        shotBoth("SHOES_A_02b_detail_worn") { self.detail(list[0]).ignoresSafeArea(edges: .top) }
    }

    /// 상세 위 시트(안드로이드 `OverDetail` — 어둡게 덮고 아래 둥근 판)
    @MainActor private func overDetail<Sheet: View>(_ target: ServerSneaker, @ViewBuilder _ sheet: () -> Sheet) -> some View {
        ZStack(alignment: .bottom) {
            detail(target)
            StepUpColors.sheetScrim
            VStack(spacing: 0) {
                Capsule().fill(StepUpColors.handle).frame(width: 36, height: 5).padding(.top, 8)
                VStack(alignment: .leading, spacing: 0, content: sheet)
                    .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 34)
            }
            .frame(maxWidth: .infinity)
            .background(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).fill(StepUpColors.card))
        }
        .ignoresSafeArea()
    }

    @MainActor func testRename() {
        let list = shoes
        shotBoth("SHOES_A_09_rename") {
            self.overDetail(list[1]) {
                ShoeRenameContent(shoe: list[1], original: "스플릿 힐 로드 러너", draft: .constant("출근길 러너"), hasNickname: true,
                                  onSave: {}, onReset: {})
            }
        }
    }

    @MainActor func testLuck() throws {
        let json = #"""
        {"luck": 42, "start": 0.12, "find": 0.08, "reward": 0.15, "tiers": [0.7, 0.25, 0.05],
         "loot": {"S": {"XP300": 0.6, "BOX": 0.4}, "M": {"XP600": 1}, "L": {"XP3100": 1}},
         "damage_mult": 1, "find_daily_cap": 6, "effects": [{"kind": "CRIT", "chance": 0.05, "size": 3}]}
        """#
        let odds = try XCTUnwrap(LuckOdds(data: Data(json.utf8)))
        let list = shoes
        shotBoth("SHOES_A_10_luck") {
            self.overDetail(list[1]) { LuckOddsContent(odds: odds, loaded: true, onClose: {}) }
        }
    }

    private var drawStatus: DrawStatus {
        DrawStatus(dailyLeft: 3, dailyTotal: 3, signupLeft: 3, giftLeft: 9, runLeft: 1, rewardLeft: 10, runToday: 1, walletLinked: true)
    }

    private var boxStatus: BoxStatus? {
        BoxStatus(JSONObject([
            "daily_free": NSNumber(value: 3), "reward_steps_today": NSNumber(value: 2_860),
            "run_boxes": [["steps": NSNumber(value: 2_000), "got": NSNumber(value: true)], ["steps": NSNumber(value: 4_000), "got": NSNumber(value: false)]],
            "steps_week": NSNumber(value: 12_400), "week_target": NSNumber(value: 25_000), "week_got": NSNumber(value: false),
            "streak_days": NSNumber(value: 7), "levels_got": [NSNumber(value: 5)], "normal_price": NSNumber(value: 40), "normal_limit": NSNumber(value: 3),
            "normal_bought": NSNumber(value: 1), "premium_price": NSNumber(value: 600), "premium_limit": NSNumber(value: 2),
            "premium_bought": NSNumber(value: 1), "free_left": NSNumber(value: 6), "gift_left": NSNumber(value: 1), "balance": NSNumber(value: 48.2),
        ]))
    }

    @MainActor func testDrawHome() {
        let status = drawStatus
        let boxes = boxStatus
        shotBoth("SHOEB_03_draw") {
            VStack(spacing: 0) {
                ShellHeader(balance: 48.2, bell: true, bellUnread: 2)
                StepUpTabs(items: [L("shoes_section_mine"), L("tab_draw")], selected: 1) { _ in }.padding(.horizontal, 20).padding(.top, 6)
                DrawHomeContent(
                    status: status, boxes: boxes, pendingKind: nil, statusFailed: false, signInRequired: false, tab: .constant(.free),
                    onDraw: { _, _ in }, onCheck: {}, onBoxes: {}, onOdds: {}, onFreeInfo: {}, onReload: {}, onBuy: { _ in }, onHistory: {}
                )
            }
            .background(StepUpColors.background)
        }
        // 상급 기회 0 · 지갑 연결 전인 새 계정 — 상급 탭은 늘 있고(DrawPanels), 무대의 버튼은 "지갑 주소 연결하고 10회 받기"
        let fresh = DrawStatus(dailyLeft: 3, dailyTotal: 3, signupLeft: 7, giftOnLink: 10)
        shotBoth("SHOEB_03b_draw_premium_empty") {
            VStack(spacing: 0) {
                ShellHeader(balance: 48.2, bell: true, bellUnread: 0)
                StepUpTabs(items: [L("shoes_section_mine"), L("tab_draw")], selected: 1) { _ in }.padding(.horizontal, 20).padding(.top, 6)
                DrawHomeContent(
                    status: fresh, boxes: boxes, pendingKind: nil, statusFailed: false, signInRequired: false, tab: .constant(.premium),
                    onDraw: { _, _ in }, onCheck: {}, onBoxes: {}, onOdds: {}, onFreeInfo: {}, onReload: {}, onBuy: { _ in }, onHistory: {}
                )
            }
            .background(StepUpColors.background)
        }
        // 연결한 적 있고 상급 기회 0 — 무대의 버튼은 "기회 받는 방법"
        let linkedEmpty = DrawStatus(dailyLeft: 3, dailyTotal: 3, signupLeft: 7, walletLinked: true)
        shotBoth("SHOEB_03c_draw_premium_linked_empty") {
            VStack(spacing: 0) {
                ShellHeader(balance: 48.2, bell: true, bellUnread: 0)
                StepUpTabs(items: [L("shoes_section_mine"), L("tab_draw")], selected: 1) { _ in }.padding(.horizontal, 20).padding(.top, 6)
                DrawHomeContent(
                    status: linkedEmpty, boxes: boxes, pendingKind: nil, statusFailed: false, signInRequired: false, tab: .constant(.premium),
                    onDraw: { _, _ in }, onCheck: {}, onBoxes: {}, onOdds: {}, onFreeInfo: {}, onReload: {}, onBuy: { _ in }, onHistory: {}
                )
            }
            .background(StepUpColors.background)
        }
    }

    @MainActor func testHistory() {
        // 안드로이드 견본: 오늘 2026-12-01 — 러닝 상자 07:58 · 어제 19:40 · 18:02 · 사흘 전 레벨 21:10 · 한 주 08:04
        func at(_ daysAgo: Int, _ h: Int, _ m: Int) -> Int64 {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = RunGameDay.zone
            let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1 - daysAgo, hour: h, minute: m))!
            return Int64(date.timeIntervalSince1970 * 1000)
        }
        let recent = [
            RecentReward(day: nil, kind: .runBox, atMs: at(0, 7, 58)),
            RecentReward(day: nil, kind: .runBox, atMs: at(1, 19, 40)),
            RecentReward(day: nil, kind: .runBox, atMs: at(1, 18, 2)),
            RecentReward(day: nil, kind: .levelBox, atMs: at(3, 21, 10)),
            RecentReward(day: nil, kind: .weekBox, atMs: at(3, 8, 4)),
        ]
        let now = at(0, 12, 0)
        shotBoth("SHOEB_17_history") {
            ChanceHistoryContent(freeLeft: 6, premiumLeft: 10, premiumShown: true, recent: recent, onKind: { _ in }, onClose: {}, nowMs: now)
        }
    }

    @MainActor func testBottle() {
        // 안드로이드 견본: 통 1,786 / 2,880 · 3,600 / 9,000 · 144 / 2,880 · 518 / 2,880
        let targets = [shoe(9_521, "RARE", 2, 1101, 150, 160), shoe(9_522, "EPIC", 3, 1203, 200, 210),
                       shoe(9_523, "RARE", 1, 1112, 150, 160), shoe(9_524, "RARE", 1, 1110, 150, 160)]
        let pct: [Int64: Double] = [9_521: 62, 9_522: 40, 9_523: 5, 9_524: 18]
        let tanks: [Int64: ShoeXpTank] = [9_521: ShoeXpTank(xp: 1_786, need: 2_880), 9_522: ShoeXpTank(xp: 3_600, need: 9_000),
                                          9_523: ShoeXpTank(xp: 144, need: 2_880), 9_524: ShoeXpTank(xp: 518, need: 2_880)]
        shotBoth("SHOE_C_11_bottle") {
            XpBottleContent(bottleXp: 12_400, targets: targets, selected: 9_521, busy: false, message: nil,
                            name: { ShoesStore.modelName($0) }, xpPct: { pct[$0.id] }, tank: { tanks[$0.id] },
                            onSelect: { _ in }, onPour: {}, onBack: {})
        }
    }

    @MainActor func testForge() throws {
        // 안드로이드 견본: 레어 1101 Lv.2 통 1,740 / 2,880 · 레어 Lv.1 넷(500점) 가운데 둘 · 신은 신발은 막힘
        func item(_ id: Int, _ model: Int, block: String? = nil) -> [String: Any] {
            var row: [String: Any] = ["id": NSNumber(value: id), "rarity": "RARE", "level": NSNumber(value: 1), "model_id": NSNumber(value: model),
                                      "variant": NSNumber(value: 0), "stars": NSNumber(value: 0), "durability_pct": NSNumber(value: 100),
                                      "value": NSNumber(value: 500), "pct": NSNumber(value: 17.4)]
            if let block { row["block"] = block }
            return row
        }
        let json = JSONObject([
            "ok": NSNumber(value: true),
            "target": ["level": NSNumber(value: 2), "max_level": NSNumber(value: 20), "xp": NSNumber(value: 1_740), "need": NSNumber(value: 2_880)],
            "crit": ["chance": NSNumber(value: 0.1), "mult": NSNumber(value: 2)], "max_materials": NSNumber(value: 10),
            "items": [item(9_511, 1112), item(9_512, 1110), item(9_513, 1108), item(9_514, 1104, block: "EQUIPPED")],
        ])
        guard case .ok(let materials)? = ForgeXp.materials(json) else { return XCTFail("견본") }
        let target = shoe(9_510, "RARE", 2, 1101, 150, 160)
        shotBoth("SHOE_C_08_forge") {
            ForgeEditContent(
                shoe: target, name: ShoesStore.modelName(target), materials: materials, selected: [9_511, 9_512], quote: nil,
                quoting: false, sending: false, unknown: false, message: nil,
                itemName: { ShoesStore.modelName(modelId: $0.modelId, faction: "NONE", rarity: $0.rarity, variant: $0.variant) },
                precious: { _ in false }, onToggle: { _ in }, onBulk: {}, onPrimary: {}
            )
            .background(StepUpColors.background)
        }
    }

    @MainActor func testItemsUsedAndBox() {
        let target = shoe(2, "RARE", 6, 1112, 66, 300)
        shotBoth("ITEMS_05_used") {
            BagUsedScreen(headline: L("iv3_used_durability"), big: "100%", sub: "스태빌리티 로드 러너", shoe: target,
                          kind: .durabilityReset, onOk: {})
        }
        shot("ITEMS_06_box_open", dark: false) {
            BoxOpenScene(kind: .free, left: 3, phase: .ready, onOpen: {}, onCheck: {}, onMore: {}, onClose: {}, still: true)
        }
        shot("ITEMS_07_box_result", dark: false) {
            BoxOpenScene(kind: .free, left: 2, phase: .result(target, name: "스태빌리티 로드 러너", canMore: true),
                         onOpen: {}, onCheck: {}, onMore: {}, onClose: {}, still: true)
        }
    }

    @MainActor func testBoxSources() {
        let boxes = boxStatus
        // 안드로이드 견본: 오늘 2026-12-01 · 연속 7일 가운데 3칸(오늘 아직) · 하루 걸음 상자 6,000 가운데 4,120(서버 step_box_claim)
        let streak = BoxStreak(start: "2026-11-28", done: 3, need: 7)
        let list = shoes
        shotBoth("SHOEB_04_boxes") {
            self.overDetail(list[1]) {
                Text(L("boxes_title")).ui(24, .extraBold).foregroundStyle(StepUpColors.label)
                ScrollView {
                    BoxSourcesContent(boxes: boxes, loading: false, failed: false, streak: streak,
                                      stepBox: RunStepBox(on: true, need: 6_000, got: false, isNew: false, steps: 4_120), runnerOn: false, onShop: {})
                        .padding(.top, 16).padding(.horizontal, 16)
                }
                .padding(.horizontal, -22)
                .frame(maxHeight: 740)
            }
        }
    }

    // MARK: - 강화 결과(안드로이드 ForgeResultShotsTest 견본)

    private func epic(level: Int, points: Int) -> ServerSneaker {
        ServerSneaker(JSONObject([
            "id": NSNumber(value: 9_601), "faction": "NONE", "rarity": "EPIC", "variant": NSNumber(value: 0), "level": NSNumber(value: level),
            "max_level": NSNumber(value: 26), "efficiency_bps": NSNumber(value: 3_800), "comfort_bps": NSNumber(value: 2_600),
            "durability": NSNumber(value: 100), "equipped": NSNumber(value: false), "origin": "FREE_DRAW", "chain_state": "APP",
            "status": "OWNED", "mint_number": NSNumber(value: 7_536), "model_id": NSNumber(value: 1_203),
            "durability_now": NSNumber(value: 300), "durability_max": NSNumber(value: 300), "points_total": NSNumber(value: points),
            "repair_cost_per_unit": NSNumber(value: 0.12),
        ]))!
    }

    private func forgeItem(_ id: Int, _ rarity: String, _ model: Int?, _ value: Int) -> ForgeXp.Item {
        ForgeXp.Item(id: Int64(id), rarity: ShoeRarity.of(rarity), level: 1, modelId: model, variant: 0, stars: 2, durabilityPct: 100,
                     value: value, pct: nil, block: nil, precious: [])
    }

    private func forgeResult(_ json: [String: Any]) -> ForgeXp.Result? {
        if case .ok(let r)? = ForgeXp.result(JSONObject(json)) { return r }
        return nil
    }

    private func mat(_ id: Int, _ own: Int, crit: Bool, _ value: Int) -> [String: Any] {
        ["id": NSNumber(value: id), "own": NSNumber(value: own), "inherit": NSNumber(value: 0), "crit": NSNumber(value: crit), "value": NSNumber(value: value)]
    }

    @MainActor func testForgeDone() throws {
        let before = epic(level: 12, points: 40)
        let items = [forgeItem(9_611, "COMMON", nil, 1_007), forgeItem(9_612, "RARE", 1_112, 4_400), forgeItem(9_613, "COMMON", nil, 1_007),
                     forgeItem(9_614, "RARE", 1_105, 3_100), forgeItem(9_615, "COMMON", nil, 1_007)]
        let level = try XCTUnwrap(forgeResult([
            "ok": NSNumber(value: true), "level_before": NSNumber(value: 12), "level_after": NSNumber(value: 13), "levels": NSNumber(value: 1),
            "gain": NSNumber(value: 6_407), "pct_after": NSNumber(value: 52.8), "need_after": NSNumber(value: 9_860), "crits": NSNumber(value: 1),
            "overflow": NSNumber(value: 0), "materials": [mat(9_611, 1_007, crit: true, 2_014), mat(9_612, 4_400, crit: false, 4_400)],
        ]))
        let xp = try XCTUnwrap(forgeResult([
            "ok": NSNumber(value: true), "level_before": NSNumber(value: 12), "level_after": NSNumber(value: 12), "levels": NSNumber(value: 0),
            "gain": NSNumber(value: 1_007), "pct_after": NSNumber(value: 97.8), "need_after": NSNumber(value: 9_000), "crits": NSNumber(value: 0),
            "overflow": NSNumber(value: 0), "materials": [mat(9_611, 1_007, crit: false, 1_007)],
        ]))
        let many = try XCTUnwrap(forgeResult([
            "ok": NSNumber(value: true), "level_before": NSNumber(value: 12), "level_after": NSNumber(value: 14), "levels": NSNumber(value: 2),
            "gain": NSNumber(value: 13_635), "pct_after": NSNumber(value: 26.1), "need_after": NSNumber(value: 10_700), "crits": NSNumber(value: 2),
            "overflow": NSNumber(value: 0),
            "materials": [mat(9_611, 1_007, crit: true, 2_014), mat(9_612, 4_400, crit: false, 4_400), mat(9_613, 1_007, crit: false, 1_007),
                          mat(9_614, 3_100, crit: true, 6_200), mat(9_615, 1_007, crit: false, 1_007)],
        ]))
        func done(_ r: ForgeXp.Result, _ shown: [ForgeXp.Item], points: Int) -> some View {
            ForgeDoneContent(
                result: r, before: before, after: self.epic(level: r.levelAfter, points: points), name: "템포 로커 트레이너", maxLevel: 26,
                needBefore: 9_000, critMult: 2, items: shown,
                itemName: { ShoesStore.modelName(modelId: $0.modelId, faction: "NONE", rarity: $0.rarity, variant: $0.variant) },
                onDetail: {}, onMore: {}
            )
            .background(StepUpColors.background)
        }
        shotBoth("FORGE_DONE_ko_level") { done(level, Array(items.prefix(2)), points: 44) }
        shot("FORGE_DONE_ko_xp", dark: false) { done(xp, Array(items.prefix(1)), points: 40) }
        shotBoth("FORGE_DONE_ko_many") { done(many, items, points: 48) }
    }

    @MainActor func testRules() throws {
        func odd(_ r: String, _ p: Int) -> [String: Any] { ["rarity": r, "permille": NSNumber(value: p)] }
        let odds = try XCTUnwrap(DrawOdds(JSONObject(["pools": [
            ["pool": "FREE", "odds": [odd("COMMON", 790), odd("RARE", 200), odd("EPIC", 10)]],
            ["pool": "PREMIUM", "odds": [odd("RARE", 600), odd("EPIC", 280), odd("LEGENDARY", 90), odd("REDLINE", 25), odd("FINISH", 5)]],
        ]])))
        let list = shoes
        // 안드로이드 캡처는 WEB3 판(지갑 · 러닝 줄) — 스토어 판은 상급 상자 줄만
        shotBoth("SHOEB_05_odds") {
            self.overDetail(list[1]) {
                Text(L("dv2_rules_title")).ui(24, .extraBold).foregroundStyle(StepUpColors.label)
                DrawRulesContent(dailyTotal: 3, odds: odds, premiumShown: true, initialKind: .premium).padding(.top, 16).padding(.horizontal, -6)
            }
        }
        // 지갑 주소를 연결한 적 없는 계정 — 상급의 받는 길에 "지갑 주소 처음 연결 +10회"
        shotBoth("SHOEB_05b_odds_link_gift") {
            self.overDetail(list[1]) {
                Text(L("dv2_rules_title")).ui(24, .extraBold).foregroundStyle(StepUpColors.label)
                DrawRulesContent(dailyTotal: 3, odds: odds, premiumShown: true, initialKind: .premium, linkGift: 10)
                    .padding(.top, 16).padding(.horizontal, -6)
            }
        }
    }

    // MARK: - 거래소 · 상자 사기(안드로이드 ShoeCareV3ShotsTest.Market · ShoesDrawShotsTest.Shop 견본)

    @MainActor func testMarket() {
        func q(_ rarity: String, _ model: Int, _ last: Double?) -> MarketQuote {
            MarketQuote(key: MarketModelKey(faction: "NONE", rarity: rarity, variant: 0, modelId: model), supply: 10, lastPrice: last)
        }
        let board = MarketBoardState(loading: false, problem: nil,
                                     quotes: [q("RARE", 1101, 84.2), q("EPIC", 1203, 420), q("RARE", 1108, 96.5), q("RARE", 1110, 12.8), q("RARE", 1112, nil)],
                                     tradable: 48.2)
        shotBoth("SHOE_C_18_market") {
            MarketBoardContent(board: board, message: nil, listingName: { _ in nil }, onBack: {}, onOpenModel: { _ in },
                               onCancelListing: { _ in }, onCancelBid: { _ in }, onRetry: {}, onConsumeMessage: {})
        }
    }

    @MainActor func testShop() {
        let boxes = boxStatus
        shotBoth("SHOEB_16_shop") {
            BoxShopContent(boxes: boxes, loading: false, failed: false, note: nil, onAsk: { _ in }, onReload: {}, onClose: {})
        }
    }

    // MARK: - 수리 · 뽑기 결과(안드로이드 ShoeCareV3ShotsTest.Repair · ShoesDrawShotsTest.Result · Ten 견본)

    @MainActor func testRepair() {
        // 안드로이드 견본: 레어 1107 Lv.6 내구도 78 / 300 · 1점 0.12 → 26.64 SUP, 잔고 48.2
        let worn = shoe(9_502, "RARE", 6, 1107, 78, 300)
        let behind = list(1)
        func sheet(_ free: Bool) -> some View {
            ZStack(alignment: .bottom) {
                self.detail(behind)
                StepUpColors.sheetScrim
                ShoeRepairContent(current: worn, name: ShoesStore.modelName(worn), free: free, cost: free ? 0 : worn.fullRepairCost,
                                  balance: 48.2, partial: nil, unsentRuns: false, freeNextMs: nil, stage: .ready, wasPartial: false,
                                  onSend: { _, _ in }, onClose: {})
                    .frame(height: 700)
                    .background(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).fill(StepUpColors.card))
            }
            .ignoresSafeArea()
        }
        shotBoth("SHOE_C_07_repair") { sheet(false) }
        shot("SHOE_C_07b_repair_free", dark: false) { sheet(true) }
    }

    private func list(_ i: Int) -> ServerSneaker { shoes[i] }

    @MainActor func testDrawResult() {
        func drawn(_ id: Int64, _ rarity: String, _ model: Int?) -> ServerSneaker {
            let s = shoe(id, rarity, 1, model ?? 0, 130, 130, eff: 1_500, comfort: 600)
            return model == nil ? ServerSneaker(JSONObject(["id": NSNumber(value: id), "faction": "NONE", "rarity": rarity,
                "variant": NSNumber(value: 0), "level": NSNumber(value: 1), "max_level": NSNumber(value: 20),
                "efficiency_bps": NSNumber(value: 1_500), "comfort_bps": NSNumber(value: 600), "durability": NSNumber(value: 100),
                "equipped": NSNumber(value: false), "origin": "FREE_DRAW", "chain_state": "APP", "status": "OWNED",
                "mint_number": NSNumber(value: 5_021), "durability_now": NSNumber(value: 130), "durability_max": NSNumber(value: 130),
                "points_total": NSNumber(value: 0), "repair_cost_per_unit": NSNumber(value: 0.12)]))! : s
        }
        func result(_ s: ServerSneaker) -> some View {
            DrawResultView(outcome: DrawStore.Outcome(kind: .free, total: 1, shoeIds: [s.id], stop: nil, unsure: false, left: 5),
                           shoe: s, name: ShoesStore.modelName(s), stats: ShoeStats.v3(s, tops: ShoeGradeTops.fallback, v5: nil),
                           canAgain: true, onAgain: {}, openShoe: { _ in }, close: {})
        }
        shotBoth("SHOEB_14_result") { result(drawn(1, "RARE", 1109)) }
        shot("SHOEB_14c_result_common", dark: false) { result(drawn(1, "COMMON", nil)) }
        shot("SHOEB_14e_result_epic", dark: false) { result(drawn(1, "EPIC", 1203)) }
        shot("SHOEB_14l_result_legendary", dark: false) { result(drawn(1, "LEGENDARY", 1306)) }
        let got: [ServerSneaker] = [drawn(11, "EPIC", 1201), drawn(12, "RARE", 1105), drawn(13, "RARE", 1113)]
            + (14...20).map { drawn(Int64($0), "COMMON", nil) }
        shotBoth("SHOEB_15_ten") {
            DrawBatchResultView(outcome: DrawStore.Outcome(kind: .free, total: 10, shoeIds: got.map(\.id), stop: nil, unsure: false, left: 0),
                                shoes: got, name: { ShoesStore.modelName($0) }, again: 0, onAgain: { _ in }, openShoe: { _ in }, close: {})
        }
    }

    // MARK: - 포인트 나누기(안드로이드 ShoeCareV3ShotsTest.PointsV4 견본)

    @MainActor func testPoints() throws {
        // 레어 1112 Lv.4 · 포인트 6 남음 · 효율 4 · 내구도 2 를 고른 채, 하루 미리보기 1포인트 0.2 · 0.1 · 0.2, 추천 3 · 1 · 2
        let target = try XCTUnwrap(ServerSneaker(JSONObject([
            "id": NSNumber(value: 9_501), "faction": "NONE", "rarity": "RARE", "variant": NSNumber(value: 0), "level": NSNumber(value: 4),
            "max_level": NSNumber(value: 20), "efficiency_bps": NSNumber(value: 3_800), "comfort_bps": NSNumber(value: 2_600),
            "durability": NSNumber(value: 100), "equipped": NSNumber(value: false), "origin": "FREE_DRAW", "chain_state": "APP",
            "status": "OWNED", "mint_number": NSNumber(value: 1_284), "model_id": NSNumber(value: 1_112),
            "durability_now": NSNumber(value: 300), "durability_max": NSNumber(value: 300), "durability_base": NSNumber(value: 280),
            "points_total": NSNumber(value: 6), "points_free": NSNumber(value: 6), "repair_cost_per_unit": NSNumber(value: 0.12),
        ])))
        let preview = try XCTUnwrap(PointsPreview(JSONObject([
            "ok": NSNumber(value: true), "basis": ["source": "MINE", "runs": NSNumber(value: 9), "avg_min": NSNumber(value: 28)],
            "total": NSNumber(value: 6), "per_point": ["efficiency": NSNumber(value: 0.2), "comfort": NSNumber(value: 0.1), "durability": NSNumber(value: 0.2)],
            "recommend": ["efficiency": NSNumber(value: 3), "comfort": NSNumber(value: 1), "durability": NSNumber(value: 2)],
            "now": ["efficiency": NSNumber(value: 0), "comfort": NSNumber(value: 0), "durability": NSNumber(value: 0)],
        ])))
        shotBoth("SHOE_C_06_points") {
            ZStack(alignment: .bottom) {
                StepUpColors.background
                VStack {
                    RoundedRectangle(cornerRadius: 28).fill(ShoePalette.rgb(0x2453E6)).frame(height: 320)
                        .padding(.horizontal, 16).padding(.top, 60)
                    Spacer()
                }
                StepUpColors.sheetScrim
                ShoePointsContent(shoe: target, name: ShoesStore.modelName(target), luckNow: 0, v5On: false, preview: preview,
                                  sending: false, message: nil,
                                  draft: .constant(PointsDraft(efficiency: 4, comfort: 0, durability: 2, luck: 0)),
                                  step: .constant(.edit), onSend: {}, onClose: {})
                    .frame(height: 720)
                    .background(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).fill(StepUpColors.card))
            }
            .ignoresSafeArea()
        }
    }
}
