package com.stepup.android.ui.screens.profile

import android.view.WindowManager
import com.stepup.android.data.prefs.UserPrefs
import com.stepup.android.ui.components.adjustResizeOf
import org.junit.Assert.assertEquals
import org.junit.Test

/** 2026-12-02 테스터 — 프로필 수정에서 기본 이미지(🚀 등)를 골라도 내 정보 머리는 신은 신발 그대로였다 */
class ProfileFaceTest {
    @Test fun `고른 기본 이미지가 신은 신발보다 먼저다`() {
        assertEquals(ProfileFace.EMOJI, profileFace(avatarId = 12, picked = true, hasPhoto = false, hasShoe = true))
    }

    @Test fun `처음 고른 것이 0번(달리는 사람)이어도 이모지다`() {
        assertEquals(ProfileFace.EMOJI, profileFace(avatarId = 0, picked = true, hasPhoto = false, hasShoe = true))
    }

    @Test fun `고른 적이 없으면 신은 신발, 신발도 없으면 빈 원`() {
        assertEquals(ProfileFace.SHOE, profileFace(avatarId = 0, picked = false, hasPhoto = false, hasShoe = true))
        assertEquals(ProfileFace.EMPTY, profileFace(avatarId = 0, picked = false, hasPhoto = false, hasShoe = false))
    }

    @Test fun `내 사진은 파일이 있을 때만, 없으면 신발`() {
        assertEquals(ProfileFace.PHOTO, profileFace(UserPrefs.AVATAR_CUSTOM, picked = true, hasPhoto = true, hasShoe = true))
        assertEquals(ProfileFace.SHOE, profileFace(UserPrefs.AVATAR_CUSTOM, picked = true, hasPhoto = false, hasShoe = true))
    }

    @Suppress("DEPRECATION")
    @Test fun `채팅 화면은 키보드 상태 칸을 두고 조절만 줄이기로 바꾼다`() {
        val pan = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_PAN or WindowManager.LayoutParams.SOFT_INPUT_STATE_HIDDEN
        assertEquals(
            WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE or WindowManager.LayoutParams.SOFT_INPUT_STATE_HIDDEN,
            adjustResizeOf(pan),
        )
        assertEquals(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE, adjustResizeOf(0))
    }
}
