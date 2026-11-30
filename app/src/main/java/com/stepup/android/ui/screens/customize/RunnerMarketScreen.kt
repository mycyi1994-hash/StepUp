package com.stepup.android.ui.screens.customize

import androidx.compose.runtime.Composable
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.android.ui.screens.market.MarketViewModel

/**
 * 러너 마켓 — 신발 탭에서 여는 거래소 입구.
 *
 * 화면은 보관함의 거래소 칸 그대로다([com.stepup.android.ui.screens.items.ItemsScreen] 의 `marketOnly`).
 * 신발 카드를 누르면 그 모델의 상세로 간다.
 */
@Composable
fun RunnerMarketScreen(
    onBack: () -> Unit = {},
    onOpenWallet: () -> Unit = {},
    onOpenModel: (com.stepup.android.data.remote.ModelKey) -> Unit = {},
    onOpenVault: () -> Unit = {},
    marketViewModel: MarketViewModel = viewModel(factory = MarketViewModel.Factory),
) {
    com.stepup.android.ui.screens.items.ItemsScreen(
        onBack = onBack, onOpenMarketModel = onOpenModel, initialTab = 1, marketOnly = true,
        marketViewModel = marketViewModel,
    )
}
