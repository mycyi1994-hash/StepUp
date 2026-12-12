import SwiftUI
import XCTest
@testable import StepUp

/// 내 정보 · 설정 3판 — 안드로이드 `ProfileV3ShotsTest.kt` 와 같은 장면 이름 · 같은 값(PROFILE_01 ~ 17).
/// 04b 지갑 고르기 · 14b 앱 사용 안내는 안드로이드에 장면이 없다(iOS 만 — docs/ios/SHOTS.md 의 표).
final class ProfileV3ShotsTests: ShotTestCase {
    /// 안드로이드 장면과 같은 시각(ProfileV3ShotsTest `now`)
    private let now: Int64 = 1_796_000_000_000

    private var level: RunnerLevel {
        RunnerLevel.parse(Data("""
        {"enabled":true,"level":3,"max_level":30,"steps":24200,"level_steps":10000,"level_from":20000,"next_at":30000,"to_next":5800,
         "energy_minutes":24,"badge":0,"boxes":{"free":2,"gift":0},
         "rewards":{"energy_minutes_per_level":2,"free_every_level":1,"gift_every":5,"badge_levels":[10,20,30]}}
        """.utf8))!
    }

    private var shoe: ServerSneaker? {
        JSONObject.rows(Data(#"""
        [{"id": 9401, "faction": "NONE", "rarity": "RARE", "variant": 0, "level": 6, "max_level": 20,
          "efficiency_bps": 2500, "comfort_bps": 2000, "durability": 22, "equipped": true, "origin": "FREE_DRAW",
          "chain_state": "APP", "status": "OWNED", "mint_number": 1284, "model_id": 1112, "km_run": 1.5, "lock_km": 5,
          "durability_now": 220, "durability_max": 1000, "points_total": 6, "points_free": 2, "points_efficiency": 2,
          "points_comfort": 1, "points_durability": 1, "points_respec": false, "repair_cost_per_unit": 0.0123}]
        """#.utf8))?.compactMap { ServerSneaker($0) }.first
    }

    @MainActor
    private func profile(avatarId: Int? = nil) -> ProfileModel {
        let day: Int64 = 86_400_000
        return ProfileModel(
            preview: "CHRIS KRCYI", balance: 48.2, runnerLevel: level, records: .ready(meters: 42_300, runs: 18), weekMeters: 8_240,
            recent: [
                .init(id: 1, kind: .solo, crewName: nil, startedAt: now - day, distanceMeters: 5_200, durationSec: 1_934),
                .init(id: 2, kind: .crew, crewName: "퇴근런 크루", startedAt: now - 3 * day, distanceMeters: 3_040, durationSec: 1_180),
                .init(id: 3, kind: .flash, crewName: nil, startedAt: now - 5 * day, distanceMeters: 6_810, durationSec: 2_462),
            ],
            avatarId: avatarId, equipped: shoe
        )
    }

    /// 아래에서 올라온 시트 — 뒤를 흐리게(sheetScrim) · 아래에 붙은 둥근 판(28)
    @MainActor
    private func sheet<V: View>(_ content: V) -> some View {
        ZStack(alignment: .bottom) {
            StepUpColors.sheetScrim
            content
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
        }
    }

    @MainActor func testP01() { shotBoth("PROFILE_01_home") { ProfileHomeContent(profile: self.profile(), unread: 2, achievements: (12, 100)) } }
    @MainActor func testP01b() { shot("PROFILE_01b_home_picked", dark: true) { ProfileHomeContent(profile: self.profile(avatarId: 12), unread: 2, achievements: (12, 100)) } }

    @MainActor func testP02() {
        shotBoth("PROFILE_02_level") {
            self.sheet(StepUpSheet(title: L("rl_info_title")) { RunnerLevelSheetBody(level: self.level) } actions: { EmptyView() })
        }
    }

    @MainActor func testP03() {
        shotBoth("PROFILE_03_edit") {
            ProfileEditContent(face: .emoji(AvatarEmojis.all[0]), name: .constant("CHRIS KRCYI"), stored: "CHRIS")
        }
    }

    @MainActor func testP04() {
        let day: Int64 = 86_400_000
        // 안드로이드 장면 값(잔액 48.2 · 모은 312.4 · 쓴 264.2) — iOS 는 합을 줄에서 세므로 오래된 두 줄을 더해 같은 합을 만든다(화면 아래)
        let rows: [SupEntry] = [
            .init(id: 1, timestamp: now - day, type: "EARN_WALK", amount: 14.2, description: ""),
            .init(id: 2, timestamp: now - 86_000_000, type: "SPEND_UPGRADE", amount: -3.1, description: ""),
            .init(id: 3, timestamp: now - 2 * day, type: "EARN_WALK", amount: 8.1, description: ""),
            .init(id: 4, timestamp: now - 3 * day, type: "BONUS_GOAL", amount: 2.4, description: ""),
            .init(id: 5, timestamp: now - 4 * day, type: "EARN_WALK", amount: 18.6, description: ""),
            .init(id: 0, timestamp: now - 30 * day, type: "EARN_WALK", amount: 269.1, description: ""),
            .init(id: -1, timestamp: now - 31 * day, type: "SPEND_DRAW", amount: -261.1, description: ""),
        ]
        shotBoth("PROFILE_04_sup_history") {
            NavigationStack {
                SupHistoryContent(load: .ready(rows), linkState: .linked, zone: TimeZone(identifier: "Asia/Seoul") ?? .current)
            }
        }
    }

    @MainActor func testP04b() {
        shotBoth("PROFILE_04b_wallet_address") { self.sheet(WalletAddressContent(phase: .pick)) }
        // 아직 지갑을 연결한 적 없는 계정 — 서버 gift_on_link 10 이면 첫 연결 선물 한 줄(0137)
        shotBoth("PROFILE_04c_wallet_address_gift") { self.sheet(WalletAddressContent(phase: .pick, gift: 10)) }
        // 연결 완료 — 선물을 받았을 때(상급 뽑기 하러 가기 · 확인) · 연결한 적 있는 계정(확인만)
        shotBoth("PROFILE_04d_wallet_linked_gift") {
            self.sheet(WalletAddressContent(phase: .linked, picked: .metamask, linkedAddress: "0x1234…abcd", received: 10))
        }
        shotBoth("PROFILE_04e_wallet_linked") {
            self.sheet(WalletAddressContent(phase: .linked, picked: .okx, linkedAddress: "0x9f3c…07e2"))
        }
    }

    @MainActor func testP05() {
        // 안드로이드 장면 값(steps 60,000 · 42.3km · 18번 · 연속 4 · 312 SUP · 뽑기 10 · 크루 1 · 글 1 · 신발 Lv2)
        let list = AchievementBook.build(AchievementMetrics(steps: 60_000, km: 42.3, sessions: 18, streak: 4, supEarned: 312, mints: 10,
                                                           crews: 1, posts: 1, maxSneakerLevel: 2))
        shotBoth("PROFILE_05_achievements") { NavigationStack { AchievementsContent(list: list, group: .all) } }
    }

    @MainActor func testP06() {
        shotBoth("PROFILE_06_settings") {
            NavigationStack {
                SettingsHomeContent(goal: 6_000, google: true, canIssue: true, theme: .system, version: "1.23.0")
            }
        }
    }

    @MainActor func testP07() {
        shotBoth("PROFILE_07_goal") {
            self.sheet(StepUpSheet(title: L("set_goal")) {
                GoalSheetBody(current: 6_000, rule: RunShoeRules.fallback.goal, note: "바꾼 목표는 내일부터예요", failed: false)
            } actions: { EmptyView() })
        }
    }

    @MainActor func testP08() {
        shotBoth("PROFILE_08_notif_settings") {
            NavigationStack {
                NotificationSettingsContent(push: .constant(true), goal: .constant(true), invite: .constant(true), event: .constant(false))
            }
        }
    }

    @MainActor func testP09() {
        shotBoth("PROFILE_09_privacy") {
            NavigationStack {
                PrivacyContent(permissions: PermissionSnapshot(activity: true, preciseLocation: true, approximateLocation: true, notifications: false))
            }
        }
    }

    @MainActor func testP10() {
        shotBoth("PROFILE_10_sound") {
            NavigationStack {
                ExperienceContent(sounds: .constant(true), ambience: .constant(false), tapSounds: .constant(false),
                                  haptics: .constant(true), reducedMotion: .constant(false), weather: .constant(true))
            }
        }
    }

    @MainActor func testP11() { shotBoth("PROFILE_11_theme") { NavigationStack { ThemeContent(selected: .system) } } }
    @MainActor func testP12() { shotBoth("PROFILE_12_language") { NavigationStack { LanguageContent(selected: "") } } }

    @MainActor func testP13() {
        shotBoth("PROFILE_13_accounts") {
            NavigationStack { ConnectedAccountsContent(signedIn: true, account: "runner@example.org", wallet: .linked) }
        }
    }

    @MainActor func testP14() { shotBoth("PROFILE_14_support") { NavigationStack { SupportContent() } } }
    @MainActor func testP14b() { shotBoth("PROFILE_14b_guide") { NavigationStack { GuideReplayContent() } } }
    @MainActor func testP15() { shotBoth("PROFILE_15_patch_notes") { NavigationStack { PatchNotesContent(current: "1.23.0") } } }

    @MainActor func testP16() {
        let hour: Int64 = 3_600_000, day: Int64 = 86_400_000
        let items = [
            InboxItem(id: 1, timestamp: now - 600_000, type: InboxType.partyInvite, argText: "퇴근런 크루", argAmount: 0, argExtra: "", read: false, actioned: false),
            InboxItem(id: 2, timestamp: now - hour, type: InboxType.crewInvite, argText: "번개러닝", argAmount: 0, argExtra: "", read: false, actioned: false),
            InboxItem(id: 3, timestamp: now - day, type: InboxType.eventClaimed, argText: "하루 목표", argAmount: 2.4, argExtra: "", read: true, actioned: true),
            InboxItem(id: 4, timestamp: now - 87_000_000, type: InboxType.commentReply, argText: "민지", argAmount: 0, argExtra: "", read: true, actioned: false),
            InboxItem(id: 5, timestamp: now - 3 * day, type: InboxType.courseComplete, argText: "한강 코스", argAmount: 0, argExtra: "", read: true, actioned: false),
        ]
        shotBoth("PROFILE_16_inbox") {
            NavigationStack { InboxContent(tab: .inbox, items: items, unread: 2, notices: nil, now: self.now) }
        }
    }

    @MainActor func testP17() {
        let status = BetaCodeStatus(canIssue: true, dailyLimit: 1, issuedToday: 0, weeklyLimit: 1, issuedWeek: 0, leftToday: 1, leftWeek: 1)
        let codes = BetaCodeRow.parseList(Data(#"""
        [{"code":"K7QX-2M9P","status":"OPEN","created_at":"2026-12-01T01:00:00+00:00","expires_at":"2026-12-08T01:00:00+00:00"},
         {"code":"H3RT-8WZL","status":"USED","created_at":"2026-11-23T01:00:00+00:00"},
         {"code":"P5NB-4YCE","status":"EXPIRED","created_at":"2026-11-15T01:00:00+00:00"}]
        """#.utf8))
        shotBoth("PROFILE_17_beta_codes") {
            NavigationStack { BetaCodesContent(status: status, codes: codes, failed: false, busy: false, message: nil) }
        }
    }
}

/// 로그인 · 접속 코드 · 강제 업데이트 · 시작 — 안드로이드에는 이 장면 캡처가 아직 없다(이름은 iOS 가 정함 — SHOTS.md)
final class EntryShotsTests: ShotTestCase {
    @MainActor func testLogin() { shotBoth("ENTRY_01_login") { LoginContent(busy: false, notice: nil) } }
    @MainActor func testLoginOffline() { shot("ENTRY_01b_login_offline", dark: false) { LoginContent(busy: false, notice: .offline) } }
    @MainActor func testLoginVerifying() { shot("ENTRY_01c_login_verifying", dark: false) { LoginContent(busy: true, notice: nil) } }

    @MainActor func testAccess() {
        shotBoth("ENTRY_02_access_code") {
            ZStack {
                LoginContent(busy: false, notice: nil)
                Color.black.opacity(0.32)
                AccessCodeModalContent(status: AccessStatus(), code: .constant(""), busy: false, errorKey: nil, failed: false)
            }
        }
    }

    @MainActor func testUpdate() { shotBoth("ENTRY_03_update_required") { UpdateRequiredContent() } }
    @MainActor func testLaunch() { shotBoth("ENTRY_04_launch") { LaunchView(animated: false) } }
    @MainActor func testSetup() { shotBoth("EDITION_chooser") { EditionChooserContent() } }
    @MainActor func testSetupSoon() { shot("EDITION_lite_soon", dark: true) { EditionChooserContent(notice: L("edition_lite_soon")) } }
}
