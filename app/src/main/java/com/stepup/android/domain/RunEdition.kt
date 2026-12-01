package com.stepup.android.domain

/**
 * 러닝을 적은 판(2026-12-01 라이트 / 프로) — 프로는 지금까지의 앱(SUP · NFT 신발 · 크루 · 아이템), 라이트는 블록체인 없이 포인트만.
 * 두 판의 기록은 섞이지 않는다: 폰 DB(walk_sessions.edition)와 러닝 서비스 상태에 이 이름을 그대로 적고, 프로 화면 · 프로 올리기
 * (record_session)는 [PRO] 줄만, 라이트 올리기(lite_record_run)는 [LITE] 줄만 읽는다.
 */
enum class RunEdition {
    PRO,
    LITE;

    companion object {
        /** 폰 DB · 저장본에 적힌 이름 — 모르는 이름(옛 줄 · 깨진 값)은 프로로 본다(판 24 전의 줄은 모두 프로였다) */
        fun of(name: String?): RunEdition = entries.firstOrNull { it.name == name } ?: PRO
    }
}
