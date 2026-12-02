import StoreKit
import SwiftUI

/// 설정(안드로이드 `SettingsHomeScreen` 3판 — 시안 06): 러닝(알림 · 개인정보와 앱 권한) · 앱(언어 · 화면 테마 · 소리, 진동, 동작) ·
/// 계정(연결된 계정 · 베타 초대 코드 — 만들 수 있는 사람만) · 도움(도움말과 문의 · 업데이트 내역 · StepUp 평가하기), 맨 아래 판.
/// 스토어 판이라 지갑 · 체인 · 데모 · 친구 초대(멈춤) · 모드 · LITE 줄은 없다. 하루 러닝 목표는 러닝 일꾼이 홈 목표와 함께 만든다.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var canIssueCodes = false
    @State private var theme = AccountPrefs.themeMode

    var body: some View {
        SettingsPage(title: L("profile_tab_settings")) {
            SettingsGroup(title: L("pv3_group_running")) {
                SettingsLinkRow(title: L("set_notifications"), systemImage: "bell.fill", tint: .red) { NotificationSettingsView() }
                SettingsDivider()
                SettingsLinkRow(title: L("set_privacy"), systemImage: "lock.fill", tint: .gray) { PrivacySettingsView() }
            }
            SettingsGroup(title: L("pv3_group_app")) {
                // iOS 는 앱별 언어를 휴대폰 설정에서 고른다
                SettingsNavRow(title: L("set_language"), systemImage: "globe", tint: .blue, value: Self.languageName) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                SettingsDivider()
                SettingsLinkRow(title: L("set_theme"), systemImage: "circle.lefthalf.filled", tint: .violet, value: L(theme.titleKey)) {
                    ThemeSettingsView(theme: $theme)
                }
                SettingsDivider()
                SettingsLinkRow(title: L("set_experience"), systemImage: "speaker.wave.2.fill", tint: .amber) { ExperienceSettingsView() }
            }
            SettingsGroup(title: L("pv3_group_account")) {
                SettingsLinkRow(title: L("set_connected"), systemImage: "person.crop.circle", tint: .green) { ConnectedAccountsView() }
                if canIssueCodes {
                    SettingsDivider()
                    SettingsLinkRow(title: L("beta_codes_title"), systemImage: "ticket.fill", tint: .blue) { BetaCodesView() }
                }
            }
            SettingsGroup(title: L("pv3_group_help")) {
                SettingsNavRow(title: L("set_contact_mail"), systemImage: "envelope.fill", tint: .blue) {
                    if let url = Self.mailURL { openURL(url) }
                }
                SettingsDivider()
                SettingsLinkRow(title: L("pn_settings_row"), systemImage: "sparkles", tint: .violet) { PatchNotesView() }
                SettingsDivider()
                ReviewRow()
            }
            HStack {
                Text(L("about_version")).stepUpText(StepUpType.caption)
                Spacer()
                Text(model.service.config.marketingVersion).font(StepUpFont.number(15))
            }
            .foregroundStyle(StepUpColors.secondaryLabel)
            .padding(.horizontal, 8)
        }
        .task {
            canIssueCodes = await AccountAPI(service: model.service).betaCodeStatus()?.canIssue ?? false
        }
    }

    /// 지금 앱 언어 이름(그 언어로)
    static var languageName: String? {
        guard let code = Bundle.main.preferredLocalizations.first else { return nil }
        return Locale(identifier: code).localizedString(forIdentifier: code)
    }

    static var mailURL: URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = L("support_email")
        parts.queryItems = [URLQueryItem(name: "subject", value: L("set_mail_subject"))]
        return parts.url
    }
}

/// "StepUp 평가하기" — App Store 의 리뷰 쓰기 화면. 앱 번호가 아직 없으면 시스템 리뷰 요청(직접 만든 리뷰 요청 창은 쓰지 않는다 — 가이드라인 5.6.1)
private struct ReviewRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        SettingsNavRow(title: L("review_settings_row"), systemImage: "star.fill", tint: .amber) {
            if let url = ReviewRequest.writeReviewURL(appStoreID: model.service.config.appStoreID) {
                openURL(url)
            } else {
                requestReview()
            }
        }
    }
}

/// 리뷰 요청(가이드라인 5.6.1) — 때는 안드로이드 `ReviewPrompt` 그대로, 띄우는 것은 시스템(`requestReview` — 1년 3번까지 시스템이 줄인다).
/// 러닝 결과 화면(서버가 확인한 러닝)이나 러닝 홈이 [shouldAskAfterRun] · [shouldAskOnHome] 을 보고 `@Environment(\.requestReview)` 를 부른 뒤 [markShown].
enum ReviewRequest {
    static func writeReviewURL(appStoreID: String) -> URL? {
        guard !appStoreID.isEmpty, appStoreID.allSatisfy(\.isNumber) else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review")
    }

    static func shouldAskAfterRun(runs: Int, confirmed: Bool, today: Int64 = AccountPrefs.epochDay()) -> Bool {
        ReviewPrompt.afterRun(lastShownDay: AccountPrefs.int64(AccountPrefs.Key.reviewShownDay), today: today, runs: runs, confirmed: confirmed)
    }

    static func shouldAskOnHome(running: Bool, today: Int64 = AccountPrefs.epochDay()) -> Bool {
        ReviewPrompt.onHome(
            lastShownDay: AccountPrefs.int64(AccountPrefs.Key.reviewShownDay),
            today: today,
            firstOpenDay: AccountPrefs.int64(AccountPrefs.Key.reviewFirstDay),
            openDays: Int(AccountPrefs.int64(AccountPrefs.Key.reviewOpenDays) ?? 0),
            running: running
        )
    }

    static func markShown(today: Int64 = AccountPrefs.epochDay()) {
        AccountPrefs.set(today, AccountPrefs.Key.reviewShownDay)
    }
}
