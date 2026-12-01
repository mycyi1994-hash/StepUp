package com.stepup.android

import com.stepup.android.ui.experience.SoundConditions
import org.junit.Assert.*
import org.junit.Test

class SoundPolicyTest {
    @Test fun everyQuietSettingIndependentlySuppressesSound() {
        // Exhaust all 64 combinations, including mute while returning to the foreground.
        // 음악이 나오는 중은 조건이 아니다 — 끄지 않고 음악을 잠깐 낮춘다(배치표 2026-11-26, SoundDuck)
        for (mask in 0 until 64) {
            val c = SoundConditions(
                mask and 1 != 0, mask and 2 != 0, mask and 4 != 0,
                mask and 8 != 0, mask and 16 != 0, mask and 32 != 0)
            assertEquals("conditions=$mask", mask == 63, c.mayPlay)
        }
    }
}
