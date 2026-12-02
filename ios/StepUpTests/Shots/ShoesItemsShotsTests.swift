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

    private func detail(_ target: ServerSneaker) -> some View {
        ShoeDetailContent(
            shoe: target, name: ShoesStore.modelName(target), stats: ShoeStats.v3(target, tops: ShoeGradeTops.fallback, v5: v5(target)),
            xpPct: 38, anyWorn: false, wearing: target.equipped, toast: nil,
            onBack: {}, onMore: {}, onRename: {}, onRepair: {}, onUpgrade: {}, onPoints: {}, onLuck: {}, onWear: {}
        )
        .background(StepUpColors.background)
    }

    @MainActor func testDetail() {
        let list = shoes
        shotBoth("SHOES_A_02_detail") { self.detail(list[1]).ignoresSafeArea(edges: .top) }
        shotBoth("SHOES_A_02b_detail_worn") { self.detail(list[0]).ignoresSafeArea(edges: .top) }
    }

    @MainActor func testRename() {
        let list = shoes
        shotBoth("SHOES_A_09_rename") {
            ZStack(alignment: .bottom) {
                self.detail(list[1])
                StepUpColors.sheetScrim
                VStack(spacing: 0) {
                    ShoeRenameContent(shoe: list[1], original: "스플릿 힐 로드 러너", draft: .constant("출근길 러너"), hasNickname: true,
                                      onSave: {}, onReset: {})
                }
                .padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 34)
                .frame(maxWidth: .infinity)
                .background(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).fill(StepUpColors.card))
            }
            .ignoresSafeArea()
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
}
