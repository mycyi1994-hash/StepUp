package com.stepup.android.ui.screens.pup.sound

// 장 번호 대응(기획서 31.19 머리와 같음): 주석의 원본 5장 = 기획서 31.5, 9장 = 31.9, 13장 = 31.19, 2.x = 31.2.x, 16장 R1 = 29장 S8, 16장 W1 = 29장 S10, spec_patch = 기획서 9장과 23장
// cues.json에서 생성(docs/pup14/sound_motion/_tools/fix_docs_1204.py). 손으로 고치지 말고 cues.json을 고친 뒤 다시 만듦
// 길이는 out/av/master WAV 표본 수 / 48 반올림(0.5 올림). PupBark는 sfx_pup_walked 재사용

import androidx.annotation.RawRes
import com.stepup.android.R

object PupCueTable {
    val all = listOf(
        PupCue("PupTap", intArrayOf(R.raw.sfx_pup_tap), intArrayOf(77), PupPrio.TAP, 0..7, cooldownMs = 400),
        PupCue("PupTouch", intArrayOf(R.raw.sfx_pup_touch_1, R.raw.sfx_pup_touch_2, R.raw.sfx_pup_touch_3, R.raw.sfx_pup_touch_4, R.raw.sfx_pup_touch_5), intArrayOf(450, 450, 450, 450, 450), PupPrio.TAP, 1..7, cooldownMs = 400),
        PupCue("PupTouchPlain", intArrayOf(R.raw.sfx_pup_touch_plain), intArrayOf(290), PupPrio.TAP, 1..7, cooldownMs = 400, pitchJitter = 0.03f),
        PupCue("PupPlay1", intArrayOf(R.raw.sfx_pup_play1), intArrayOf(500), PupPrio.ACTION, 1..1, cooldownMs = 400),
        PupCue("PupTug", intArrayOf(R.raw.sfx_pup_tug), intArrayOf(1600), PupPrio.ACTION, 3..3, cooldownMs = 0),
        PupCue("PupStretch", intArrayOf(R.raw.sfx_pup_stretch), intArrayOf(1400), PupPrio.ACTION, 6..6, cooldownMs = 0),
        PupCue("PupHighFive", intArrayOf(R.raw.sfx_pup_highfive), intArrayOf(600), PupPrio.ACTION, 7..7, cooldownMs = 0),
        PupCue("PupHelloBaby", intArrayOf(R.raw.sfx_pup_hello_baby), intArrayOf(600), PupPrio.ACTION, 0..1, cooldownMs = 0),
        PupCue("PupHello", intArrayOf(R.raw.sfx_pup_hello), intArrayOf(600), PupPrio.ACTION, 2..7, cooldownMs = 0),
        PupCue("PupBasket", intArrayOf(R.raw.sfx_pup_basket), intArrayOf(403), PupPrio.ACTION, 0..1, cooldownMs = 400),
        PupCue("PupKibble", intArrayOf(R.raw.sfx_pup_kibble), intArrayOf(540), PupPrio.ACTION, 3..7, cooldownMs = 400),
        PupCue("PupRattle", intArrayOf(R.raw.sfx_pup_rattle_1, R.raw.sfx_pup_rattle_2, R.raw.sfx_pup_rattle_3), intArrayOf(250, 250, 250), PupPrio.ACTION, 2..2, cooldownMs = 0),
        PupCue("PupBallBounce", intArrayOf(R.raw.sfx_pup_ball_bounce_1, R.raw.sfx_pup_ball_bounce_2, R.raw.sfx_pup_ball_bounce_3), intArrayOf(160, 160, 160), PupPrio.ACTION, 1..7, cooldownMs = 0),
        PupCue("PupStep", intArrayOf(R.raw.sfx_pup_step_1, R.raw.sfx_pup_step_2, R.raw.sfx_pup_step_3, R.raw.sfx_pup_step_4), intArrayOf(69, 70, 69, 70), PupPrio.ACTION, 2..7, cooldownMs = 0, pitchJitter = 0.03f),
        PupCue("PupSit", intArrayOf(R.raw.sfx_pup_sit), intArrayOf(900), PupPrio.ACTION, 5..5, cooldownMs = 0),
        PupCue("PupPlace", intArrayOf(R.raw.sfx_pup_place), intArrayOf(250), PupPrio.ACTION, 1..7, cooldownMs = 400),
        PupCue("PupLeash", intArrayOf(R.raw.sfx_pup_leash, R.raw.sfx_pup_leash_long), intArrayOf(450, 600), PupPrio.ACTION, 2..7, cooldownMs = 400),
        PupCue("PupPropTap", intArrayOf(R.raw.sfx_pup_place), intArrayOf(250), PupPrio.ACTION, 1..7, cooldownMs = 400),
        PupCue("PupClaim", intArrayOf(R.raw.sfx_pup_claim_a, R.raw.sfx_pup_claim_b), intArrayOf(567, 557), PupPrio.CLAIM, 0..7, cooldownMs = 400),
        PupCue("PupBallPick", intArrayOf(R.raw.sfx_pup_ball_pick), intArrayOf(814), PupPrio.CLAIM, 1..7, cooldownMs = 400),
        PupCue("PupStamp", intArrayOf(R.raw.sfx_pup_stamp), intArrayOf(256), PupPrio.CLAIM, 1..7, cooldownMs = 400),
        PupCue("PupMedal", intArrayOf(R.raw.sfx_pup_medal), intArrayOf(790), PupPrio.CLAIM, 1..7, cooldownMs = 400),
        PupCue("PupGift", intArrayOf(R.raw.sfx_pup_gift), intArrayOf(930), PupPrio.CLAIM, 1..7, cooldownMs = 0),
        PupCue("PupName", intArrayOf(R.raw.sfx_pup_name), intArrayOf(1103), PupPrio.CLAIM, 0..1, cooldownMs = 400),
        PupCue("PupCall", intArrayOf(R.raw.sfx_pup_call_lv1, R.raw.sfx_pup_call_lv2, R.raw.sfx_pup_call_lv3, R.raw.sfx_pup_call_lv4, R.raw.sfx_pup_call_lv5, R.raw.sfx_pup_call_lv6, R.raw.sfx_pup_call_lv7), intArrayOf(1200, 1298, 1400, 1500, 1500, 1400, 1600), PupPrio.ACTION, 1..7, cooldownMs = 0),
        PupCue("PupGrow", intArrayOf(R.raw.sfx_pup_grow), intArrayOf(1100), PupPrio.JINGLE, 0..7, cooldownMs = 0, exclusiveMs = 600),
        PupCue("PupLevelUp", intArrayOf(R.raw.sfx_pup_levelup_lv1, R.raw.sfx_pup_levelup_lv2, R.raw.sfx_pup_levelup_lv3, R.raw.sfx_pup_levelup_lv4, R.raw.sfx_pup_levelup_lv5, R.raw.sfx_pup_levelup_lv6, R.raw.sfx_pup_levelup_lv7), intArrayOf(2400, 2300, 2300, 2300, 2300, 2300, 2300), PupPrio.JINGLE, 0..7, cooldownMs = 0, exclusiveMs = 1800),
        PupCue("PupGraduate", intArrayOf(R.raw.sfx_pup_graduate), intArrayOf(3400), PupPrio.JINGLE, 7..7, cooldownMs = 0, exclusiveMs = 2500),
        PupCue("PupEatBowl", intArrayOf(R.raw.sfx_pup_eat_bowl_1, R.raw.sfx_pup_eat_bowl_2, R.raw.sfx_pup_eat_bowl_3), intArrayOf(2480, 2600, 2600), PupPrio.ACTION, 3..7, cooldownMs = 0),
        PupCue("PupEatMilk", intArrayOf(R.raw.sfx_pup_eat_milk), intArrayOf(3588), PupPrio.ACTION, 1..2, cooldownMs = 0),
        PupCue("PupYawn", intArrayOf(R.raw.sfx_pup_yawn), intArrayOf(1457), PupPrio.ACTION, 1..7, cooldownMs = 0),
        PupCue("PupSleepBreath", intArrayOf(R.raw.sfx_pup_breath), intArrayOf(1777), PupPrio.ACTION, 1..7, cooldownMs = 0, volume = 0.5f, nightExempt = true),
        PupCue("PupDress", intArrayOf(R.raw.sfx_pup_dress), intArrayOf(1585), PupPrio.ACTION, 2..7, cooldownMs = 0),
        PupCue("PupWalked", intArrayOf(R.raw.sfx_pup_walked), intArrayOf(424), PupPrio.ACTION, 2..7, cooldownMs = 0),
        PupCue("PupBark", intArrayOf(R.raw.sfx_pup_walked), intArrayOf(424), PupPrio.ACTION, 3..7, cooldownMs = 0),
    )

    @RawRes fun bgmFor(level: Int): Int = when (level) {
        0 -> R.raw.bgm_room_common
        1, 2 -> R.raw.bgm_lv1_2
        in 3..5 -> R.raw.bgm_lv3_5
        else -> R.raw.bgm_lv6_7
    }
    @RawRes val night: Int = R.raw.bgm_night
}
