import SwiftUI
import XCTest
@testable import StepUp

/// 러닝 탭 — 안드로이드 `HomeV3ShotsTest` 와 같은 장면 이름 · 같은 견본 값(H_home-* · H_start-*).
/// 숫자는 화면 확인용 견본이다(앱은 서버 값만 쓴다).
final class RunShotsTests: ShotTestCase {
    private let now = Int64(Date().timeIntervalSince1970 * 1000)

    private func decode<T: Decodable>(_ type: T.Type, _ json: [String: Any]) -> T {
        try! JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func iso(_ ms: Int64) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
    }

    /// 안드로이드 견본 신발 — 레어 Lv1 · 모델 1112 · 효율 500 · 착화감 300 · 내구도 225 / 300
    private var shoe: ServerSneaker {
        ServerSneaker(JSONObject([
            "id": NSNumber(value: 9_401), "faction": "NONE", "rarity": "RARE", "variant": NSNumber(value: 0), "level": NSNumber(value: 1),
            "max_level": NSNumber(value: 20), "efficiency_bps": NSNumber(value: 500), "comfort_bps": NSNumber(value: 300),
            "durability": NSNumber(value: 75.0), "equipped": NSNumber(value: true), "origin": "FREE", "chain_state": "APP", "status": "OWNED",
            "mint_number": NSNumber(value: 1_284), "model_id": NSNumber(value: 1112),
            "durability_now": NSNumber(value: 225), "durability_max": NSNumber(value: 300), "repair_cost_per_unit": NSNumber(value: 0.12),
        ]))!
    }

    private var level: RunnerLevel {
        RunnerLevel.parse(Data(#"{"enabled":true,"level":3,"max_level":30,"steps":24200,"level_steps":10000,"level_from":20000,"next_at":30000,"to_next":5800,"energy_minutes":24,"boxes":{"free":2,"gift":0},"rewards":{"energy_minutes_per_level":2,"free_every_level":1,"gift_every":5,"badge_levels":[10,20,30]}}"#.utf8))!
    }

    private func home(name: String, level: RunnerLevel?, earn: HomeEarnTime = HomeEarnTime(minutesLeft: 14, fraction: 0.58, dailyMinutes: 24),
                      steps: Int? = 3_240, permission: Bool = true) -> some View {
        let s = shoe
        return WithTabs {
            RunHomeContent(
                level: level, earn: earn, today: HomeTodaySteps(steps: permission ? steps : nil, goal: 6_000),
                needsPermission: !permission, shoe: s, shoeName: name, v5: nil, urgent: false, runItem: nil,
                rules: .fallback, running: false, balance: nil, bellUnread: 2
            )
        }
    }

    @MainActor func testHome() {
        let name = ShoesStore.modelName(shoe)
        shotBoth("H_home-01_main") { self.home(name: name, level: self.level) }
        shot("H_home-02_energy-empty", dark: true) {
            self.home(name: name, level: self.level, earn: HomeEarnTime(minutesLeft: 0, fraction: 0, dailyMinutes: 24), steps: 9_120)
        }
        shot("H_home-03_unknown", dark: false) {
            self.home(name: name, level: nil, earn: HomeEarnTime(minutesLeft: nil, fraction: 0, dailyMinutes: nil), permission: false)
        }
    }

    // ── 달리는 중(안드로이드 RunLiveShotsTest R3 — 12:34 · 2.05km · 6'07\" · 신발 25/60분) ──

    @MainActor func testRunLive() {
        let s = shoe
        let name = ShoesStore.modelName(s)
        shotBoth("R3_혼자러닝_달리는중") {
            RunLiveSoloContent(time: "12:34", distance: "2.05", pace: "6'07\"", km: 2.05, paused: false, band: nil,
                               shoe: s, shoeName: name, shoePercent: 42) {
                LinearGradient(colors: [Color(white: 0.86), Color(white: 0.93)], startPoint: .top, endPoint: .bottom)
            }
        }
        shot("R5_혼자러닝_정지길게누르는중", dark: false) {
            RunLiveSoloContent(time: "12:34", distance: "2.05", pace: "6'07\"", km: 2.05, paused: false, band: nil,
                               shoe: s, shoeName: name, shoePercent: 42, previewHolding: true) {
                LinearGradient(colors: [Color(white: 0.86), Color(white: 0.93)], startPoint: .top, endPoint: .bottom)
            }
        }
    }

    // ── 결과(안드로이드 AfterRunShotsTest 02 · 04 — 5.12km · 31:40 · 6′11″ · 5,380 · +40.07 · 레어 Lv6 186 / 300 · 42%) ──

    private var resultShoe: ServerSneaker {
        ServerSneaker(JSONObject([
            "id": NSNumber(value: 9_401), "faction": "NONE", "rarity": "RARE", "variant": NSNumber(value: 0), "level": NSNumber(value: 6),
            "max_level": NSNumber(value: 20), "efficiency_bps": NSNumber(value: 900), "comfort_bps": NSNumber(value: 300),
            "durability": NSNumber(value: 62.0), "equipped": NSNumber(value: true), "origin": "FREE", "chain_state": "APP", "status": "OWNED",
            "mint_number": NSNumber(value: 1_284), "model_id": NSNumber(value: 1112),
            "durability_now": NSNumber(value: 186), "durability_max": NSNumber(value: 300), "repair_cost_per_unit": NSNumber(value: 0.12),
        ]))!
    }

    private func result(name: String) -> RunV3ResultContent {
        RunV3ResultContent(
            ui: RunV3ResultUi(title: L("run_result_title"), pill: L("rv3_chip_solo"), distance: "5.12", time: "31:40",
                              pace: RunV3ResultUi.pacePrime(371), steps: "5,380"),
            reward: RunV3Reward(label: L("result_reward"), amount: "+40.07", settle: .done),
            shoe: resultShoe, shoeName: name, shoePercent: 42,
            actions: RunV3ResultActions(onRepair: {}),
            map: { AnyView(ShotRouteMap()) }
        )
    }

    @MainActor func testResult() {
        let name = ShoesStore.modelName(resultShoe)
        shotBoth("02_자유러닝결과") { self.result(name: name) }
        shotBoth("04_더보기시트") {
            ZStack(alignment: .bottom) {
                self.result(name: name)
                Color.black.opacity(0.32)
                RunV3ResultMoreSheet(shareText: "", onRecords: {}, onDelete: {}, onClose: {})
                    .background(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).fill(RunTone.sheet))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
            }
        }
    }

    // ── 출발 전 신발 확인(안드로이드 SoloStartShotsTest solo01 · solo02 — 일반 Lv1 225 / 300 · 부스터 2 · 2배권 1 · 드링크 0) ──

    private var soloShoe: ServerSneaker {
        ServerSneaker(JSONObject([
            "id": NSNumber(value: 9_401), "faction": "NONE", "rarity": "COMMON", "variant": NSNumber(value: 0), "level": NSNumber(value: 1),
            "max_level": NSNumber(value: 20), "efficiency_bps": NSNumber(value: 500), "comfort_bps": NSNumber(value: 300),
            "durability": NSNumber(value: 75.0), "equipped": NSNumber(value: true), "origin": "FREE", "chain_state": "APP", "status": "OWNED",
            "mint_number": NSNumber(value: 1_284), "model_id": NSNumber(value: 1112),
            "durability_now": NSNumber(value: 225), "durability_max": NSNumber(value: 300), "repair_cost_per_unit": NSNumber(value: 0.12),
        ]))!
    }

    private func soloSheet(name: String, picked: Set<ItemKind>) -> some View {
        let bag = [BagItem(kind: .runBooster, value: 1.5, qty: 2), BagItem(kind: .rewardDouble, value: 2.0, qty: 1),
                   BagItem(kind: .energyDrink, value: 0.5, qty: 0)]
        let s = soloShoe
        return ZStack(alignment: .bottom) {
            Color(argb: 0xFFE6EAF0)
            Color.black.opacity(0.32)
            RunSheetPanel(onClose: {}) {
                RunShoeCheckContent(
                    shoe: s, name: name, line: .ready, lineText: L("run_free_check_ready"), v5: nil, rules: .fallback,
                    energyEmpty: false, items: bag, picked: picked, covered: { _ in false }, wearing: false, animate: false,
                    canChange: true, onChange: {}, onRepair: { _ in }, onPick: { _ in }, onGo: {}
                )
            }
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
        }
    }

    @MainActor func testSoloCheck() {
        let name = ShoesStore.modelName(soloShoe)
        shotBoth("solo01_출발전확인_아이템없음") { self.soloSheet(name: name, picked: []) }
        shot("solo02_출발전확인_아이템1", dark: false) { self.soloSheet(name: name, picked: [.runBooster]) }
    }

    // ── 내 기록(안드로이드 HomeV3ShotsTest H_records-01 — 2026-11-30 주 · 오늘 금요일) ──

    @MainActor func testRecords() {
        let c = RecordPeriod.calendar
        let monday = c.date(from: DateComponents(timeZone: c.timeZone, year: 2026, month: 11, day: 30))!
        func row(_ id: Int64, _ day: Int, _ hour: Int, _ km: Double, _ sec: Int64, crew: String = "", party: Int = 1) -> RecordItem {
            let d = c.date(byAdding: DateComponents(day: day, hour: hour, minute: 10), to: monday)!
            return RecordItem(id: id, startedAt: Int64(d.timeIntervalSince1970 * 1000), seconds: sec, meters: km * 1000, crewId: crew, partySize: party)
        }
        let rows = [row(4, 4, 20, 4.3, 1_690, crew: "afterwork", party: 4), row(3, 2, 19, 5.0, 1_900, party: 5), row(2, 0, 7, 3.1, 1_195),
                    row(1, -3, 21, 5.0, 1_842, crew: "afterwork", party: 3)]
        let today = c.date(byAdding: .day, value: 4, to: monday)!
        shotBoth("H_records-01") {
            WithTabs {
                RecordsContent(period: .week(monday), all: rows, today: today,
                               crewOf: { $0 == "afterwork" ? RecordCrew(name: "퇴근런 크루", bg: 0) : nil }, onStats: {})
            }
        }
    }

    // ── 크루 순위(안드로이드 H_ranking-01) ──

    @MainActor func testRanking() {
        func e(_ id: String, _ name: String, _ rank: Int, _ km: Double, _ tint: Int, me: Bool = false) -> CrewRankEntry {
            CrewRankEntry(id: id, name: name, mark: String(name.prefix(1)), rank: rank, km: km, isMe: me, tint: tint)
        }
        let board = CrewRankBoard(
            total: 5,
            top: [e("hangang", "한강 새벽런", 1, 210.4, 1), e("yeouido", "여의도 나이트런", 2, 188.2, 3),
                  e("afterwork", "퇴근런 크루", 3, 142.3, 0, me: true), e("gongdeok", "공덕 점심런", 4, 131.0, 2),
                  e("mangwon", "망원 한강런", 5, 118.6, 4)],
            mine: e("afterwork", "퇴근런 크루", 3, 142.3, 0, me: true),
            nearby: []
        )
        shotBoth("H_ranking-01") { WithTabs { CrewRankContent(state: .ready(board)) } }
    }

    // ── 러닝 시작 ──

    private func crew(_ id: String, _ name: String, _ bg: Int, _ members: Int, joined: Bool = false) -> CrewRow {
        decode(CrewRow.self, ["id": id, "name": name, "area": "마포구", "member_count": members, "joined": joined,
                              "recruiting": true, "image_bg": bg])
    }

    private var myCrew: CrewRow { crew("afterwork", "퇴근런 크루", 0, 25, joined: true) }
    private var nearby: [CrewRow] { [crew("afterwork", "퇴근런 크루", 0, 25), crew("hangang", "한강 새벽런", 1, 48), crew("gongdeok", "공덕 점심런", 2, 8)] }

    private var room: PartyRoomRow {
        var plan = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: Date())!
        if plan < Date() { plan = plan.addingTimeInterval(86_400) }
        return decode(PartyRoomRow.self, [
            "id": 8801, "name": "공덕 한 바퀴", "status": "LOBBY", "host_name": "준호", "members_count": 4, "ready_count": 0, "capacity": 10,
            "course_name": "공덕 한 바퀴", "course_km": 3.2, "mine": false, "kicked": false, "run_mode": "TOGETHER",
            "meet_place": "공덕역 2번 출구", "plan_at": iso(Int64(plan.timeIntervalSince1970 * 1000)),
        ])
    }

    private func flash(_ id: Int64, _ author: String, minutes: Int64, joined: Int, seconds: Int64 = 0) -> PostRow {
        decode(PostRow.self, [
            "id": id, "category": "FLASH", "author": author, "title": "\(author)님의 번개러닝", "body": "", "created_at": iso(now - 600_000),
            "meet_at": iso(now + minutes * 60_000 + seconds * 1000), "capacity": 10, "joined_count": joined, "joined": false, "mine": false,
            "run_mode": "REMOTE",
        ])
    }

    private var flashes: [PostRow] { [flash(1, "소라", minutes: 7, joined: 4, seconds: 42), flash(2, "준호", minutes: 13, joined: 2, seconds: 5), flash(3, "지연", minutes: 18, joined: 3)] }

    private func start(_ state: RunStartCrew, _ list: [PostRow]? = nil) -> some View {
        let shown = list ?? flashes
        let t = now
        return WithTabs { RunStartMenuContent(state: state, flashes: shown, now: t, balance: 48.2) }
    }

    @MainActor func testStart() {
        shotBoth("H_start-01_crew-next") { self.start(.next(self.myCrew, self.room)) }
        shotBoth("H_start-02_crew-none") { self.start(.noRoom(self.myCrew, doneToday: false, failed: false)) }
        shotBoth("H_start-03_no-crew") { self.start(.noCrew(self.nearby), Array(self.flashes.prefix(3))) }
        shotBoth("H_start-04_first") { self.start(.firstTime(self.flashes.first, self.nearby.first)) }
        shot("H_start-04_first-none", dark: false) { self.start(.firstTime(nil, self.nearby.first), []) }
        shot("H_start-02b_no-flash", dark: false) { self.start(.noRoom(self.myCrew, doneToday: false, failed: false), []) }
    }
}

/// 앱 틀의 하단 탭 자리(모양만 — 안드로이드 `FakeTabs` 높이 80)
private struct WithTabs<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content().frame(maxHeight: .infinity)
            HStack {
                ForEach(Array(["figure.run", "person.3", "shoe", "shippingbox", "person.crop.circle"].enumerated()), id: \.offset) { i, icon in
                    VStack(spacing: 2) {
                        Image(systemName: icon).font(.system(size: 22))
                        Text(L(["tab_run", "tab_community", "tab_customize", "tab_items", "tab_me"][i])).font(StepUpFont.sans(12, .regular))
                    }
                    .foregroundStyle(i == 0 ? StepUpColors.primary : StepUpColors.secondaryLabel)
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 80)
            .background(StepUpColors.card)
        }
    }
}

/// 캡처용 지도 자리 — 지도 타일 없이 옅은 바탕 위에 왕복 경로(MapKit 은 캡처에서 타일을 그리지 않는다)
private struct ShotRouteMap: View {
    var body: some View {
        GeometryReader { p in
            let w = p.size.width, h = p.size.height
            ZStack {
                LinearGradient(colors: [Color(white: 0.88), Color(white: 0.94)], startPoint: .top, endPoint: .bottom)
                Path { path in
                    path.move(to: CGPoint(x: w * 0.07, y: h * 0.62))
                    path.addCurve(to: CGPoint(x: w * 0.94, y: h * 0.36), control1: CGPoint(x: w * 0.35, y: h * 0.45), control2: CGPoint(x: w * 0.6, y: h * 0.5))
                    path.addLine(to: CGPoint(x: w * 0.94, y: h * 0.42))
                    path.addCurve(to: CGPoint(x: w * 0.07, y: h * 0.68), control1: CGPoint(x: w * 0.6, y: h * 0.55), control2: CGPoint(x: w * 0.35, y: h * 0.58))
                }
                .stroke(Color(argb: 0xFF2F6BFF), style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
