package com.stepup.android.ui.screens.community.chat

import com.stepup.android.data.repo.ChatRoomsState
import com.stepup.android.domain.ChatRole
import com.stepup.android.domain.ChatRoomSummary
import org.junit.Assert.assertEquals
import org.junit.Test

/** 함께 뛰기 위 탭 "채팅" 옆 수 — 채팅 목록의 방별 미확인 수를 더한다 */
class ChatUnreadTotalTest {
    private fun room(id: String, unread: Int) = ChatRoomSummary(
        crewId = id, name = id, imageBg = null, imageVer = 0, hasImage = false, ownerId = null, role = ChatRole.MEMBER,
        memberCount = 3, last = null, unread = unread, createdAt = 0L,
    )

    @Test fun 받은_목록의_미확인_수를_더한다() {
        assertEquals(4, ChatRoomsState.Ready(listOf(room("a", 3), room("b", 0), room("c", 1))).unreadTotal())
    }

    @Test fun 목록을_아직_못_받았으면_0() {
        assertEquals(0, ChatRoomsState.Loading.unreadTotal())
        assertEquals(0, ChatRoomsState.SignIn.unreadTotal())
        assertEquals(0, ChatRoomsState.Failed("offline").unreadTotal())
    }

    @Test fun 음수는_세지_않는다() {
        assertEquals(2, ChatRoomsState.Ready(listOf(room("a", -1), room("b", 2))).unreadTotal())
    }
}
