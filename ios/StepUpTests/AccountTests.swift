import XCTest
@testable import StepUp

/// 링크 · 푸시 자리(안드로이드 `InviteLinksTest` 와 같은 모양)
final class AppLinkTests: XCTestCase {
    private let crew = "0f8fad5b-d9cb-469f-a165-70867728950e"

    func testPushLinks() {
        XCTAssertEqual(AppLink.ofPush("post/12"), .post(12))
        XCTAssertEqual(AppLink.ofPush("/flash/7/"), .flash(7))
        XCTAssertEqual(AppLink.ofPush("room/\(crew.uppercased())/3"), .room(crewId: crew, partyId: 3))
        XCTAssertEqual(AppLink.ofPush("crew/\(crew)"), .crew(crew))
        XCTAssertEqual(AppLink.ofPush("crew/\(crew)/requests"), .crewRequests(crew))
        XCTAssertEqual(AppLink.ofPush("crew-chat/\(crew)"), .crewChat(crew))
        XCTAssertEqual(AppLink.ofPush("bag"), .bag)
        XCTAssertEqual(AppLink.ofPush("run"), .run)
        XCTAssertEqual(AppLink.ofPush("shoes"), .shoes)
        XCTAssertEqual(AppLink.ofPush("draw"), .draw)
    }

    func testPushLinksRejectOddShapes() {
        XCTAssertNil(AppLink.ofPush(nil))
        XCTAssertNil(AppLink.ofPush("post/012"))
        XCTAssertNil(AppLink.ofPush("post/-1"))
        XCTAssertNil(AppLink.ofPush("post/1234567890123456789"))
        XCTAssertNil(AppLink.ofPush("crew/not-a-uuid"))
        XCTAssertNil(AppLink.ofPush("room/\(crew)"))
        XCTAssertNil(AppLink.ofPush("post//1"))
        XCTAssertNil(AppLink.ofPush("wallet"))
    }

    func testUniversalLinks() throws {
        XCTAssertEqual(AppLink.ofURL(try XCTUnwrap(URL(string: "https://stepupcrew.com/f/42"))), .flash(42))
        XCTAssertEqual(AppLink.ofURL(try XCTUnwrap(URL(string: "https://www.stepupcrew.com/c/\(crew)"))), .crew(crew))
        XCTAssertNil(AppLink.ofURL(try XCTUnwrap(URL(string: "http://stepupcrew.com/f/42"))))
        XCTAssertNil(AppLink.ofURL(try XCTUnwrap(URL(string: "https://evil.example/f/42"))))
        XCTAssertNil(AppLink.ofURL(try XCTUnwrap(URL(string: "https://stepupcrew.com/f/42/x"))))
    }

    func testTabs() {
        XCTAssertEqual(AppLink.bag.tab, .items)
        XCTAssertEqual(AppLink.post(1).tab, .together)
        XCTAssertEqual(AppLink.draw.tab, .shoes)
        XCTAssertEqual(AppLink.records.tab, .run)
        XCTAssertEqual(AppLink.record(5).tab, .run)
    }
}

/// 러너 레벨(안드로이드 `RunnerLevelTest` 의 응답 읽기)
final class RunnerLevelTests: XCTestCase {
    private func parse(_ json: String) -> RunnerLevel? { RunnerLevel.parse(Data(json.utf8)) }

    func testFullAnswer() throws {
        let level = try XCTUnwrap(parse("""
        {"enabled":true,"level":3,"max_level":30,"steps":24200,"level_steps":10000,"level_from":20000,"next_at":30000,"to_next":5800,
         "energy_minutes":24,"badge":0,"boxes":{"free":2,"gift":0},
         "rewards":{"energy_minutes_per_level":2,"free_every_level":1,"gift_every":5,"badge_levels":[10,20,30]}}
        """))
        XCTAssertEqual(level.level, 3)
        XCTAssertEqual(level.stepsToNext, 5800)
        XCTAssertEqual(level.progress, 0.42, accuracy: 0.0001)
        XCTAssertEqual(level.intoLevel?.into, 4200)
        XCTAssertEqual(level.intoLevel?.span, 10000)
        XCTAssertEqual(level.energyMinutes, 24)
        XCTAssertEqual(level.freeBoxes, 2)
        let next = level.nextRewards
        XCTAssertEqual(next.map { $0.level }, [4, 5, 10])
        XCTAssertEqual(next.map { $0.kind }, [.freeBox, .giftBox, .badge])
    }

    func testMissingFieldsFollowContract() throws {
        let level = try XCTUnwrap(parse(#"{"steps":15000}"#))
        XCTAssertEqual(level.level, 2)
        XCTAssertEqual(level.levelFrom, 10000)
        XCTAssertEqual(level.nextAt, 20000)
        XCTAssertEqual(level.stepsToNext, 5000)
        XCTAssertNil(level.energyMinutes)
        // 상자 칸을 모르면 상자는 말하지 않고, 배지는 계약의 기본 레벨(10 · 20 · 30)
        XCTAssertEqual(level.nextRewards.map { $0.level }, [10])
    }

    func testMaxLevel() throws {
        let level = try XCTUnwrap(parse(#"{"level":30,"steps":300000,"next_at":null,"to_next":null}"#))
        XCTAssertTrue(level.isMax)
        XCTAssertNil(level.stepsToNext)
        XCTAssertEqual(level.progress, 1)
        XCTAssertEqual(level.badge, 30)
    }

    func testNothingToShow() {
        XCTAssertNil(parse("[]"))
        XCTAssertNil(parse(#"{"enabled":false}"#))
        XCTAssertNil(parse("not json"))
    }
}

final class AccountModelTests: XCTestCase {
    func testBetaCodeStatusTakesSmallerLimit() throws {
        let status = try XCTUnwrap(BetaCodeStatus.parse(Data(#"""
        {"can_issue":true,"daily_limit":1,"issued_today":0,"weekly_limit":1,"issued_week":1,"next_at":"2026-12-05 09:00:00+00"}
        """#.utf8)))
        XCTAssertEqual(status.codesLeftToday, 1)
        XCTAssertEqual(status.codesLeftWeek, 0)
        XCTAssertEqual(status.codesLeft, 0)
        XCTAssertNotNil(status.nextAt)
    }

    func testBetaCodeStatusOldServer() throws {
        let status = try XCTUnwrap(BetaCodeStatus.parse(Data(#"{"can_issue":true,"daily_limit":2,"issued_today":1}"#.utf8)))
        XCTAssertNil(status.codesLeftWeek)
        XCTAssertEqual(status.codesLeft, 1)
    }

    func testBetaCodeRows() throws {
        let rows = try XCTUnwrap(BetaCodeRow.parseList(Data(#"""
        [{"code":"ABCD-1234","status":"OPEN","created_at":"2026-12-01T10:00:00.123456+00:00","expires_at":"2026-12-08T10:00:00+00:00"},
         {"code":"EFGH-5678","status":"USED","created_at":"2026-11-20T10:00:00+00:00"},{"status":"OPEN"}]
        """#.utf8)))
        XCTAssertEqual(rows.count, 2)
        XCTAssertNil(rows[0].statusKey)
        XCTAssertNotNil(rows[0].expiresAt)
        XCTAssertEqual(rows[1].statusKey, "pv3_bc_used")
    }

    func testServerTime() {
        XCTAssertNotNil(AccountTime.parse("2026-12-02T10:11:12.123456+00:00"))
        XCTAssertNotNil(AccountTime.parse("2026-12-02 10:11:12+00"))
        XCTAssertNotNil(AccountTime.parse("2026-12-02T10:11:12Z"))
        XCTAssertNil(AccountTime.parse("tomorrow"))
    }

    func testAccountDeletionOutcome() {
        XCTAssertEqual(AccountDeletion.of(.ok(Data())), .deleted)
        XCTAssertEqual(AccountDeletion.of(.rejected("nope")), .notDeleted)
        XCTAssertEqual(AccountDeletion.of(.signInRequired), .notDeleted)
        XCTAssertEqual(AccountDeletion.of(.retry("not_configured")), .notDeleted)
        // 끊김 · 서버 오류는 처리됐는지 모른다 — 다시 보내지 않는다
        XCTAssertEqual(AccountDeletion.of(.retry("The network connection was lost.")), .unknown)
    }

    func testProfileName() {
        XCTAssertEqual(ProfileName.clean("  러너  "), "러너")
        XCTAssertEqual(ProfileName.clean(String(repeating: "가", count: 20)).count, 16)
    }

    func testMissingFunction() {
        XCTAssertTrue(AccountAPI.missingFunction("Could not find the function public.push_register(p_locale, p_platform, p_token) (PGRST202)"))
        XCTAssertFalse(AccountAPI.missingFunction("알림 토큰이 올바르지 않습니다 (22023)"))
    }

    func testAppleName() {
        var name = PersonNameComponents()
        XCTAssertNil(AppleName.of(nil))
        XCTAssertNil(AppleName.of(name))
        name.givenName = "Minji"
        name.familyName = "Kim"
        let english = AppleName.of(name, locale: Locale(identifier: "en_US"))
        XCTAssertEqual(english, "Minji Kim")
        name.givenName = String(repeating: "a", count: 30)
        XCTAssertEqual(AppleName.of(name, locale: Locale(identifier: "en_US"))?.count, 16)
    }

    func testAppStoreLink() {
        XCTAssertFalse(AppStoreLink.isReal(""))
        XCTAssertFalse(AppStoreLink.isReal(AppStoreLink.placeholderID))
        XCTAssertTrue(AppStoreLink.isReal("1234567890"))
        XCTAssertNil(AppStoreLink.page(id: AppStoreLink.placeholderID))
        XCTAssertEqual(AppStoreLink.update(id: "1234567890").absoluteString, "itms-apps://apps.apple.com/app/id1234567890")
        XCTAssertTrue(AppStoreLink.update(id: AppStoreLink.placeholderID).absoluteString.contains("search"))
        XCTAssertEqual(AppConfig(info: [:]).resolvedAppStoreID, AppStoreLink.placeholderID)
    }

    func testThemeMode() {
        XCTAssertEqual(ThemeMode.of(nil), .system)
        XCTAssertEqual(ThemeMode.of("DARK"), .dark)
        XCTAssertEqual(ThemeMode.of("weird"), .system)
    }
}

/// 리뷰 요청 때(안드로이드 `ReviewPromptTest` 와 같은 값)
final class ReviewPromptTests: XCTestCase {
    func testAfterRun() {
        XCTAssertTrue(ReviewPrompt.afterRun(lastShownDay: nil, today: 100, runs: 3, confirmed: true))
        XCTAssertFalse(ReviewPrompt.afterRun(lastShownDay: nil, today: 100, runs: 2, confirmed: true))
        XCTAssertFalse(ReviewPrompt.afterRun(lastShownDay: nil, today: 100, runs: 5, confirmed: false))
        XCTAssertFalse(ReviewPrompt.afterRun(lastShownDay: 80, today: 100, runs: 5, confirmed: true))
        XCTAssertTrue(ReviewPrompt.afterRun(lastShownDay: 70, today: 100, runs: 5, confirmed: true))
    }

    func testOnHome() {
        XCTAssertTrue(ReviewPrompt.onHome(lastShownDay: nil, today: 107, firstOpenDay: 100, openDays: 3, running: false))
        XCTAssertFalse(ReviewPrompt.onHome(lastShownDay: nil, today: 106, firstOpenDay: 100, openDays: 3, running: false))
        XCTAssertFalse(ReviewPrompt.onHome(lastShownDay: nil, today: 107, firstOpenDay: 100, openDays: 2, running: false))
        XCTAssertFalse(ReviewPrompt.onHome(lastShownDay: nil, today: 107, firstOpenDay: 100, openDays: 3, running: true))
        XCTAssertFalse(ReviewPrompt.onHome(lastShownDay: nil, today: 107, firstOpenDay: nil, openDays: 9, running: false))
    }
}

/// 내 정보 누적 — 이 계정 것만 · 무효 빼고 · 이번 주(월요일부터)
final class ProfileTotalsTests: XCTestCase {
    private func run(_ owner: String, _ startedAt: Date, _ meters: Double, verdict: RunVerdict = .clean, server: String? = nil) -> SavedRun {
        let ms = Int64(startedAt.timeIntervalSince1970 * 1000)
        var saved = SavedRun(owner: owner, startedAt: ms, endedAt: ms + 600_000, steps: 1000, durationSec: 600, elapsedSec: 600,
                             countedSteps: 1000, distanceMeters: meters, track: "", mockLocation: false, sneakerId: 0,
                             localVerdict: verdict, overspeedStopped: false)
        saved.serverVerdict = server
        return saved
    }

    func testTotals() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Seoul"))
        // 2026-12-02 은 수요일
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 12)))
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 8)))
        let lastWeek = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 8)))
        let runs = [
            run("me", monday, 3000),
            run("me", lastWeek, 5000),
            run("me", monday, 9000, verdict: .void),
            run("me", monday, 7000, server: "VOID"),
            run("other", monday, 4000),
        ]
        let totals = ProfileRunTotals.of(runs, owner: "me", now: now, calendar: calendar)
        XCTAssertEqual(totals.runs, 2)
        XCTAssertEqual(totals.meters, 8000)
        XCTAssertEqual(totals.weekMeters, 3000)
    }
}

/// 심사: 권한 창의 사용 목적 글이 네 언어 모두에 있다 · 개인정보 매니페스트가 들어갔다
final class AppReviewBundleTests: XCTestCase {
    func testUsageDescriptionsInEveryLanguage() throws {
        let keys = ["NSLocationWhenInUseUsageDescription", "NSLocationAlwaysAndWhenInUseUsageDescription",
                    "NSMotionUsageDescription", "NSPhotoLibraryUsageDescription"]
        for key in keys {
            XCTAssertNotNil(Bundle.main.object(forInfoDictionaryKey: key), key)
        }
        for lang in ["ko", "en", "ja", "zh-Hans"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: "InfoPlist", ofType: "strings", inDirectory: nil, forLocalization: lang), lang)
            let table = try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String], lang)
            for key in keys {
                XCTAssertFalse((table[key] ?? "").isEmpty, "\(lang) \(key)")
            }
        }
    }

    func testPrivacyManifestIsBundled() {
        XCTAssertNotNil(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    }
}
