import Foundation
import Observation
import Supabase

/// 서버(Supabase) 한 곳 — 안드로이드 `StepUpServer` · `SupabaseAuth` · `AccessApi` 의 iOS 판.
///
/// - 로그인 세션은 supabase-swift 기본 저장소(키체인)에 남는다.
/// - 요청마다 `x-stepup-version`(스토어 번호)을 보낸다 — 서버 0120 강제 업데이트.
/// - 서버 문지기가 막은 답(426 `update_required` · 403 `access_required`)은 거절로 굳히지 않고 앱 상태로 올린다.
@MainActor
@Observable
final class SupabaseService {
    let config: AppConfig
    let client: SupabaseClient?

    /// 강제 업데이트(0120) — 서버가 이 판을 더는 받지 않는다. 서버가 다시 받아 주면(성공 답) 풀린다
    private(set) var updateRequired = false
    @ObservationIgnored private var updateBlockedAt: Date?

    /// 접속 코드 문이 요청을 막았을 때 — 앱이 권한을 다시 묻게 한다
    @ObservationIgnored var onAccessRequired: (() -> Void)?

    /// 426 을 받은 뒤 다시 서버에 물어보기까지(안드로이드 UPDATE_RECHECK_MS 5분)
    static let updateRecheck: TimeInterval = 5 * 60

    init(config: AppConfig = .current) {
        self.config = config
        if let url = config.supabaseURL, !config.supabaseKey.isEmpty {
            client = SupabaseClient(
                supabaseURL: url,
                supabaseKey: config.supabaseKey,
                options: SupabaseClientOptions(
                    // 저장된 세션을 곧바로 알린다(만료됐으면 라이브러리가 새로 받아 다시 알린다)
                    auth: .init(emitLocalSessionAsInitialSession: true),
                    global: .init(headers: AppVersion.headers(storeNumber: config.storeNumber))
                )
            )
        } else {
            client = nil
        }
    }

    enum ServiceError: Error {
        case notConfigured
        /// 업데이트가 필요하다고 들은 지 얼마 안 됐다 — 서버를 두드리지 않는다
        case holdingForUpdate
        case missingToken
    }

    // MARK: - 로그인

    func signInWithGoogle(idToken: String, accessToken: String?, nonce: String) async throws {
        try await send { client in
            _ = try await client.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(provider: .google, idToken: idToken, accessToken: accessToken, nonce: nonce)
            )
        }
    }

    func signInWithApple(idToken: String, nonce: String) async throws {
        try await send { client in
            _ = try await client.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: nonce)
            )
        }
    }

    /// 이 폰의 로그인만 지운다(다른 기기는 그대로 — 안드로이드 로그아웃과 같다)
    func signOut() async {
        try? await client?.auth.signOut(scope: .local)
    }

    // MARK: - 접속 코드(0079)

    /// 로그인 전에도 — 지금 문(OPEN · CLOSED_BETA · OPEN_BETA)
    func accessMode() async throws -> String {
        try await send { client in try await client.rpc("access_mode").execute().value }
    }

    func accessStatus() async throws -> AccessStatus {
        try await send { client in try await client.rpc("access_status").execute().value }
    }

    func redeem(code: String) async throws -> AccessRedeemResult {
        try await send { client in try await client.rpc("access_redeem", params: ["p_code": code]).execute().value }
    }

    // MARK: - 공통

    /// 모든 서버 부름이 지난다 — 강제 업데이트 · 접속 코드 문을 앱 상태로 올린다
    func send<T>(_ work: (SupabaseClient) async throws -> T) async throws -> T {
        guard let client else { throw ServiceError.notConfigured }
        if updateRequired, let at = updateBlockedAt, Date().timeIntervalSince(at) < Self.updateRecheck {
            throw ServiceError.holdingForUpdate
        }
        do {
            let value = try await work(client)
            if updateRequired { updateRequired = false }
            return value
        } catch {
            switch ServerGate.of(error) {
            case .updateRequired:
                updateBlockedAt = Date()
                updateRequired = true
            case .accessRequired:
                onAccessRequired?()
            case nil:
                break
            }
            throw error
        }
    }
}
