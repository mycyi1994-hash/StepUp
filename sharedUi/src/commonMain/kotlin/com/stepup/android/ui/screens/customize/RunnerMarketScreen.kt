package com.stepup.android.ui.screens.customize

import androidx.compose.material3.MaterialTheme
import com.stepup.android.ui.components.AdaptiveNumber
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.ui.res.*
import com.stepup.android.domain.Faction
import com.stepup.android.domain.Outfit
import com.stepup.android.domain.Rarity
import com.stepup.android.ui.components.BadgeTone
import com.stepup.android.ui.components.OutfitArt
import com.stepup.android.ui.components.outfitNameRes
import com.stepup.android.ui.components.GlowCard
import com.stepup.android.ui.components.RenewalCardPadding
import com.stepup.android.ui.components.SmallBadge
import com.stepup.android.ui.components.SneakerFrame
import com.stepup.android.ui.experience.feedbackClickable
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
