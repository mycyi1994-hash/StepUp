package com.stepup.android.ui.screens.pup

import com.stepup.android.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 방 장면 클립 고르기(같이 산책 · 50% · 밤 잠자리) */
class PupSceneTest {

    @Test fun `같이 산책 - 1단계 없음 · 2단계 walked · 러닝이면 zoom`() {
        assertNull(PupScene.walkClip(1, run = true))
        assertEquals("walked", PupScene.walkClip(2, run = true))
        assertEquals("zoom", PupScene.walkClip(3, run = true))
        assertEquals("walked", PupScene.walkClip(5, run = false))
        assertTrue(PupScene.WALK.all { it in PupScene.CLIPS })
    }

    @Test fun `50% 장면 - 단계마다 클립과 말`() {
        assertEquals(listOf("yawn", "teeth", "bark", "proud", "bark", "proud", "bark"), (1..7).map { PupScene.halfClip(it) })
        assertEquals(R.string.pup_half_yawn, PupScene.halfLine(1))
        assertEquals(R.string.pup_half_teeth, PupScene.halfLine(2))
        assertEquals(R.string.pup_half_bark, PupScene.halfLine(7))
        assertEquals(R.string.pup_half_proud, PupScene.halfLine(4))
    }

    @Test fun `밤 잠자리 - 바구니가 그려진 방만`() {
        assertNotNull(PupBed.of(1))
        assertNotNull(PupBed.of(4))
        assertNull(PupBed.of(2))
        assertNull(PupBed.of(7))
    }
}
