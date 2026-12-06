package com.stepup.android.ui.screens.pup.anim

import android.content.Context
import java.io.InputStream

/**
 * 스댕이 그림 · 로티 파일 찾기(기획서 25.10). [rel] 은 납품 05_개발전달 기준 상대 경로
 * (예: "assets/pup/p14/live/placed/lv1/bowl_3.png", "out/pupF_room/rooms/room3.jpg").
 * APK 에 든 것이면 앱 assets 에서, 내려받는 묶음이면 filesDir/pup/v<버전>/ 에서 연다. 없으면 null
 * (부르는 쪽이 대체 그림을 쓴다 — 오류를 띄우지 않는다).
 *
 * 이 파일은 공용 계약이다 — 구현은 애니메이션 갈래가 채운다. 서명은 바꾸지 않는다.
 */
object PupAssetStore {
    fun open(context: Context, rel: String): InputStream? = null

    /** 내려받기를 깨운다(방 진입 뒤). [stage] 지금 단계, [gaugePercent] 다음 단계 미리 받기 판단. */
    fun ensure(context: Context, stage: Int, gaugePercent: Int, persona: String?) {}
}
