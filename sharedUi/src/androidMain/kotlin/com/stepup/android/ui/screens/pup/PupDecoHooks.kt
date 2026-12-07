package com.stepup.android.ui.screens.pup

import kotlinx.coroutines.IO
import com.stepup.android.data.repo.PupDecoRepository
import com.stepup.android.domain.PupDecoCatalog
import com.stepup.android.domain.PupFriend
import com.stepup.android.domain.PupLook
import com.stepup.android.domain.PupPlaced
import com.stepup.android.ui.theme.StepUpColors
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * 꾸미기 갈래가 앨범 · 친구 방(다른 갈래)에 넣는 것.
 * - 졸업 액자(14.12): 앨범의 "액자로 올리기"가 이 단계 방의 빈 선반 · 바닥 자리에 그 시즌 액자를 놓는다.
 * - 친구 방(P-47 ~ P-50): 친구의 방 색 · 테마 · 놓인 소품을 내 방과 같은 그림으로(누르는 곳 없음).
 * 방 사진(이 폰 파일)은 아직 만들지 않는다(14.15 공유는 2단계) — [PupAlbumHooks.photos] 는 비워 둔다.
 */
object PupDecoHooks {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    fun install(repo: () -> PupDecoRepository, stage: () -> Int?, look: () -> PupLook?) {
        PupAlbumHooks.frame = { season ->
            val st = stage()
            val l = look()
            if (st != null && l != null) {
                val spots = PupDecoCatalog.spotsFor(st, "GRAD_FRAME", "stand")
                val spot = spots.firstOrNull { l.roomSlots[it] == null } ?: spots.firstOrNull()
                if (spot != null) scope.launch { repo().placeFrame(spot, season) }
            }
        }
        PupFriendHooks.layer = { f, shift ->
            val l = friendLook(f)
            PupDecoBackdrop(l, f.stage, StepUpColors.dark, f.pupName, shift)
            PupDecoFront(l, f.stage, shift, onProp = null)
        }
    }

    fun friendLook(f: PupFriend): PupLook = PupLook(
        color = f.color ?: "BLUE", wear = emptyMap(), roomColor = f.roomColor ?: "TH_BASE",
        roomSlots = f.slots.mapValues { (_, code) -> PupPlaced(code, 1) }, roomTheme = f.roomTheme ?: "RT_BASE",
        persona = f.persona, lastPersona = null, favProp = f.favProp, themePickReady = false,
        calDays = 0, calFed = emptyList(), mem = emptyMap(), photoSeason = null, photoStages = emptyList(),
    )
}
