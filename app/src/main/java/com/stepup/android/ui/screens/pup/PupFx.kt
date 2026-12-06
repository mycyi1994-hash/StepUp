package com.stepup.android.ui.screens.pup

import androidx.compose.runtime.staticCompositionLocalOf

/*
 * 스댕이 소리 · 진동 · 배경음의 얇은 문(기획서 23 · 31장). 화면은 "무슨 일이 일어났는가"만 이름으로 알리고,
 * 실제로 무엇을 낼지(파일 · 음량 · 차례 · 진동 세기 · 무음 · 방해 금지)는 소리 갈래(B)가 이 문 뒤에서 정한다.
 * 기본은 아무것도 하지 않는다 — B 가 `LocalPupFx provides …` 로 바꿔 끼운다.
 *
 * 화면이 내는 이름(어디서 내는지):
 *  - PupBasket       P-03 · P-23 바구니 흔들기 시작(바구니 · 「열어 보기」를 눌렀을 때)
 *  - PupHelloBaby    P-03 바구니가 열려 hello 가 돌 때(로티 표식이 오면 표식으로도 온다)
 *  - PupClaim        받기 결과 팝업이 뜰 때(P-09 출석 · 미션 · 모두 받기 · 어제 것, P-03 첫 만남 선물)
 *  - PupBallPick     쌓인 공 받기(P-10 메뉴 첫 칸 · 방 바닥 공)
 *  - PupKibble       밥 주기 답이 온 뒤(P-11, 그릇이 차오를 때)
 *  - PupTouch        쓰다듬기(P-13, 낮) · PupTouchPlain 쓰다듬기(P-13, 밤 — 잠 깨지 않게)
 *  - PupTap          메뉴 칸 · 선물 칸 · 그릇 줄 누름(버튼 누름 소리 설정을 따른다)
 *  - PupCall         하루 첫 방문에 방이 열릴 때(stage 와 함께)
 *  - PupGrow         게이지가 다 찼을 때(P-12 답에서 단계가 오를 때, 단계 오름 무대 전)
 *  - PupLevelUp      단계 오름 무대(P-19, stage 와 함께)
 *  - PupGraduate     졸업 무대(P-20)
 *  - PupGift         졸업 선물 카드가 열릴 때(P-20)
 *  - PupName         이름 저장 · 바꾸기 성공(P-04)
 *  - PupLeash        「러닝하고 오기」 · 미션 「하러 가기」로 러닝에 갈 때
 *  - PupWalked       같이 산책 연출(P-16)
 * 진동(haptic): "claim" · "eat" · "play" · "pet" · "levelup" · "graduate" · "error".
 * 배경음(bgm): "PupRoom" 계열은 단계로 B 가 고른다 — 방이 보이는 동안 room(stage, night), 나가면 room(null).
 */
interface PupFx {
    /** 효과음 하나 — [stage] 는 단계마다 다른 소리(PupCall.<단계> · PupLevelUp.<단계>)를 고를 때 */
    fun cue(name: String, stage: Int? = null) {}

    /** 로티 표식(f14 hello 등)을 그대로 넘긴다 — 표식 이름 → 소리는 B 의 표 */
    fun marker(name: String, stage: Int) {}

    /** 스스로 하는 행동(30.6 — 소품 자율 행동)의 표식 — 소리를 더 작게 · 드물게(B 의 autonomous 길). 기본은 보통 표식과 같다 */
    fun marker(name: String, stage: Int, autonomous: Boolean) = marker(name, stage)

    fun haptic(name: String) {}

    /** 방 배경음 — null 이면 줄이며 멈춘다 */
    fun room(stage: Int?, night: Boolean) {}

    /** 시트 · 팝업이 열려 배경음을 잠깐 낮춘다 */
    fun duck(on: Boolean) {}

    companion object {
        val None: PupFx = object : PupFx {}
    }
}

val LocalPupFx = staticCompositionLocalOf { PupFx.None }

object PupCue {
    const val BASKET = "PupBasket"
    const val HELLO_BABY = "PupHelloBaby"
    const val CLAIM = "PupClaim"
    const val BALL_PICK = "PupBallPick"
    const val KIBBLE = "PupKibble"
    const val TOUCH = "PupTouch"
    const val TOUCH_PLAIN = "PupTouchPlain"
    const val TAP = "PupTap"
    const val CALL = "PupCall"
    const val GROW = "PupGrow"
    const val LEVEL_UP = "PupLevelUp"
    const val GRADUATE = "PupGraduate"
    const val GIFT = "PupGift"
    const val NAME = "PupName"
    const val LEASH = "PupLeash"
    const val WALKED = "PupWalked"
    /** 꾸미기(1-b, 14장) — 입히기 · 방에 놓기 · 소품 누름 */
    const val DRESS = "PupDress"
    const val PLACE = "PupPlace"
    const val PROP_TAP = "PupPropTap"
}
