import XCTest
@testable import StepUp

/// 안드로이드와 같은 규칙인지 — 서버 문지기 · 판 머리글 · 첫 화면 갈래 · 접속 코드
final class AppVersionTests: XCTestCase {
    func testStoreNumberIsLastThreeDigits() {
        XCTAssertEqual(AppVersion.storeNumber(build: 32), 32)
        // 안드로이드 테스트 빌드(데이터베이스 판 × 1000 + 스토어 번호)와 같은 셈
        XCTAssertEqual(AppVersion.storeNumber(build: 24_032), 32)
        XCTAssertEqual(AppVersion.storeNumber(build: -1), 999)
    }

    func testBundleVersionParsing() {
        XCTAssertEqual(AppVersion.storeNumber(bundleVersion: "32"), 32)
        XCTAssertEqual(AppVersion.storeNumber(bundleVersion: "32.1"), 32)
        XCTAssertEqual(AppVersion.storeNumber(bundleVersion: ""), 0)
        XCTAssertEqual(AppVersion.storeNumber(bundleVersion: nil), 0)
    }

    func testHeaders() {
        XCTAssertEqual(AppVersion.headers(storeNumber: 32)["x-stepup-version"], "32")
    }
}

final class ServerGateTests: XCTestCase {
    func testUpdateRequired() {
        XCTAssertEqual(ServerGate.classify(status: 426, message: nil, hint: nil), .updateRequired)
        XCTAssertEqual(ServerGate.classify(status: nil, message: "update_required", hint: "update_required"), .updateRequired)
        // 다른 오류 글 안에 같은 낱말이 섞였을 뿐이면 아니다
        XCTAssertNil(ServerGate.classify(status: 400, message: "not update_required really", hint: nil))
        XCTAssertNil(ServerGate.classify(status: 500, message: "update_required", hint: nil))
    }

    func testAccessRequired() {
        XCTAssertEqual(ServerGate.classify(status: 403, message: "access_required", hint: "access_required"), .accessRequired)
        // 0126 구글이 아닌 로그인 — 글은 access_required, 갈래는 email_not_allowed
        XCTAssertEqual(ServerGate.classify(status: nil, message: "access_required", hint: "email_not_allowed"), .accessRequired)
        XCTAssertNil(ServerGate.classify(status: 401, message: "access_required", hint: nil))
    }

    func testBody() {
        let body = Data(#"{"code":"PT426","message":"update_required","hint":"update_required"}"#.utf8)
        XCTAssertEqual(ServerGate.classify(status: 426, body: body), .updateRequired)
    }

    func testReadsFieldsByName() {
        struct FakePostgrestError: Error {
            let code: String?
            let message: String
            let hint: String?
        }
        XCTAssertEqual(ServerGate.of(FakePostgrestError(code: "PT403", message: "access_required", hint: "access_required")), .accessRequired)
        XCTAssertNil(ServerGate.of(FakePostgrestError(code: "22023", message: "SUP가 부족합니다", hint: nil)))
    }
}

final class RootStageTests: XCTestCase {
    func testOrder() {
        var s = RootStage.Inputs()
        XCTAssertEqual(RootStage.resolve(s), .launching)
        s.sessionChecked = true
        XCTAssertEqual(RootStage.resolve(s), .login)
        s.signedIn = true
        // 첫 답을 기다린다
        XCTAssertEqual(RootStage.resolve(s), .accessWaiting)
        s.access = AccessStatus(mode: "CLOSED_BETA", granted: false)
        s.accessChecked = true
        XCTAssertEqual(RootStage.resolve(s), .accessCode)
        s.access = AccessStatus(mode: "CLOSED_BETA", granted: true)
        XCTAssertEqual(RootStage.resolve(s), .main)
    }

    func testOpenDoorDoesNotWait() {
        let s = RootStage.Inputs(sessionChecked: true, signedIn: true, access: AccessStatus(mode: "OPEN", granted: true))
        XCTAssertEqual(RootStage.resolve(s), .main)
    }

    func testUpdateWaitsForRun() {
        var s = RootStage.Inputs(sessionChecked: true, updateRequired: true)
        XCTAssertEqual(RootStage.resolve(s), .updateRequired)
        s.runBusy = true
        XCTAssertEqual(RootStage.resolve(s), .login)
    }

    func testGiveUpWaiting() {
        let s = RootStage.Inputs(sessionChecked: true, signedIn: true, accessWaitOver: true)
        XCTAssertEqual(RootStage.resolve(s), .main)
    }
}

final class AccessTests: XCTestCase {
    func testDecodeDefaults() throws {
        let status = try JSONDecoder().decode(AccessStatus.self, from: Data(#"{"mode":"CLOSED_BETA","granted":false}"#.utf8))
        XCTAssertTrue(status.blocked)
        XCTAssertFalse(try JSONDecoder().decode(AccessStatus.self, from: Data("{}".utf8)).blocked)
    }

    func testPastedCode() {
        XCTAssertEqual(AccessCodeText.pasted("ABCD-1234"), "ABCD-1234")
        XCTAssertEqual(AccessCodeText.pasted("StepUp 베타 코드: ABCD-1234 받아 가세요"), "ABCD-1234")
        XCTAssertEqual(AccessCodeText.pasted("코드는 ABCD1234 예요"), "ABCD1234")
        XCTAssertTrue(AccessCodeText.ready("ABCD-12"))
        XCTAssertFalse(AccessCodeText.ready("AB-12"))
    }

    func testRedeemErrorKeys() {
        XCTAssertEqual(AccessRedeemResult.errorKey("not_found"), "access_error_not_found")
        XCTAssertEqual(AccessRedeemResult.errorKey("blocked"), "access_body_revoked")
        XCTAssertEqual(AccessRedeemResult.errorKey(nil), "access_error_network")
    }
}

final class AppConfigTests: XCTestCase {
    func testReadsInfo() {
        let config = AppConfig(info: [
            "StepUpSupabaseURL": "https://example.supabase.co",
            "StepUpSupabaseKey": "sb_publishable_x",
            "GIDClientID": "PLACEHOLDER.apps.googleusercontent.com",
            "CFBundleVersion": "32",
        ])
        XCTAssertTrue(config.isConfigured)
        XCTAssertFalse(config.googleConfigured)
        XCTAssertEqual(config.storeNumber, 32)
        XCTAssertNil(config.appStoreURL)
    }

    func testMissingURLIsNotConfigured() {
        XCTAssertFalse(AppConfig(info: [:]).isConfigured)
    }

    /// 들어간 앱의 Info.plist 에 서버 값이 채워졌는가(xcconfig 의 https:/$()/ 가 풀렸는가)
    func testBundleConfig() {
        XCTAssertTrue(AppConfig.current.isConfigured)
        XCTAssertGreaterThan(AppConfig.current.storeNumber, 0)
    }

    func testStringsImported() {
        XCTAssertNotEqual(L("tab_run"), "tab_run")
    }
}
