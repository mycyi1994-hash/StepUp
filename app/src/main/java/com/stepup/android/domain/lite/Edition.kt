package com.stepup.android.domain.lite

/**
 * 앱 판 — PRO(지금까지 만든 앱: NFT 신발 · SUP · 뽑기 · 아이템 · 지갑) · LITE(블록체인 없이 인앱결제 · 광고, 2026-12-01 사용자 결정).
 *
 * 앱은 하나, 계정은 따로다 — 같은 구글 로그인 아래 두 판이 있고 기록 · 포인트 · 신발은 섞이지 않는다(서버는 라이트 데이터를 라이트 표에만).
 * 이 폰이 어느 판을 보이는지만 폰에 적는다(UserPrefs "edition"). 바꾸기는 내 정보에서만.
 */
enum class Edition {
    PRO,
    LITE;

    companion object {
        /**
         * 적어 둔 값 → 판. LITE 를 쓸 수 없는 빌드([available] = false — 스토어 판)는 늘 PRO, 모르는 값 · 아직 고른 적 없으면 PRO.
         */
        fun of(stored: String?, available: Boolean = LiteFeature.AVAILABLE): Edition =
            if (available && stored == LITE.name) LITE else PRO
    }
}

/** LITE 는 테스트 판(debug · qa)에서만 보인다 — 스토어 판은 지금처럼 PRO 만(LITE 로 가는 길이 없다) */
object LiteFeature {
    val AVAILABLE: Boolean get() = com.stepup.android.BuildConfig.TEST_TOOLS
}

/**
 * 프로의 뒤 일을 할 판인가(2026-12-01 라이트 점검) — 프로 경제 동기화(잔고 · 신발 · 첫 신발 · 무료 뽑기 만들기 · 앱 출석 · 하루 걸음 체인 기록 ·
 * 걸음 상자 · 프로 알림)는 프로 판에서만 한다. 라이트로 쓰는 사람의 프로 계정을 만들거나 체인에 남기지 않게.
 * 푸시 주소 · 러닝 올리기(라이트 줄은 lite_record_run)는 판과 상관없이 한다. 판을 읽지 못하면 프로로 본다(지금까지의 앱 그대로).
 */
object EditionGate {
    suspend fun proWork(edition: suspend () -> Edition): Boolean {
        val now = try {
            edition()
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            Edition.PRO
        }
        return now == Edition.PRO
    }

    /** 프로 판일 때만 [work] 를 한다 — 했으면 true */
    suspend fun ifPro(edition: suspend () -> Edition, work: suspend () -> Unit): Boolean {
        if (!proWork(edition)) return false
        work()
        return true
    }
}
