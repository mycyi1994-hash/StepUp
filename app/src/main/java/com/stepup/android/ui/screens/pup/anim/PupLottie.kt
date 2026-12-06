package com.stepup.android.ui.screens.pup.anim

import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/**
 * 스댕이 로티 한 동작(기획서 25.1 · 23장). [stage] 1 ~ 7, [action] 은 03_애니메이션 manifest 의 id
 * (idle_loop · eat · play · touch · levelup …). 그 단계 파일이 아직 없으면 가장 가까운 아래 단계 판,
 * 그것도 없으면 그 단계 idle_loop(25.10). [persona] 는 고른 성격(없으면 기본 파일).
 * [onMarker] 는 파일 marker(소리 · 진동 큐) 이름, [onEnd] 는 loop=false 일 때 한 번 끝났을 때.
 *
 * 이 파일은 공용 계약이다 — 구현은 애니메이션 갈래가 채운다. 서명은 바꾸지 않는다.
 */
@Composable
fun PupLottie(
    stage: Int,
    action: String,
    modifier: Modifier = Modifier,
    persona: String? = null,
    loop: Boolean = false,
    reducedMotion: Boolean = false,
    onMarker: (String) -> Unit = {},
    onEnd: () -> Unit = {},
) {
    Box(modifier)
}
