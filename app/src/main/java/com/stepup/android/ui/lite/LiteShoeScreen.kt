package com.stepup.android.ui.lite

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.domain.lite.LiteFormat
import com.stepup.android.domain.lite.LiteMe
import com.stepup.android.domain.lite.LiteMoneyFormat
import com.stepup.android.domain.lite.LiteShoe

/**
 * 내 신발(시안 17) — 라이트 신발 하나(가입 때 받은 기본 신발): 무대 위 이름 · 레벨, 다음 레벨까지 남은 걸음 막대,
 * 하루 최대 · 오늘 받은 포인트 · 달린 거리, 남은 자리를 채우는 스댕이 그림, 아래 "다른 신발 보기"(신발 사기 — 잠금).
 * 라이트 신발은 능력치가 없다(약속) — 시안의 "포인트 더 +4%" 자리는 서버 값인 하루 최대 · 오늘 받은 포인트로 바꿨다.
 * 경제 2판(서버 0144)이면 하루 최대 · 거리 대신 신발 레벨이 정하는 값(1,000보마다 · 10분에)을 보인다.
 */
@Composable
fun LiteShoeScreen(onBack: () -> Unit, onShop: () -> Unit) {
    val me by rememberLiteMe()
    LiteShoeContent(me, onBack = onBack, onShop = onShop)
}

@Composable
fun LiteShoeContent(me: LiteMe?, onBack: () -> Unit = {}, onShop: () -> Unit = {}) {
    val c = Lite.colors
    val shoe = me?.shoe
    Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.navigationBars).testTag("lite-shoe")) {
        LiteHeader(stringResource(R.string.lsh_shoe_title), onBack)
        LiteFillColumn(Modifier.weight(1f)) {
            ShoeStage(
                LiteShoeLook.art(shoe?.model), Modifier.fillMaxWidth().height(250.dp),
                top = {
                    Column(Modifier.semantics(mergeDescendants = true) {}) {
                        Text(stringResource(LiteShoeLook.name(shoe?.model)), style = liteText(22.sp, Color.White, FontWeight.Bold))
                        Text(
                            shoe?.let { stringResource(R.string.lsh_level, it.level) } ?: "—",
                            style = liteText(14.sp, Color.White.copy(alpha = .9f), FontWeight.SemiBold),
                            modifier = Modifier.padding(top = 4.dp).testTag("lite-shoe-level"),
                        )
                    }
                },
            )
            Spacer(Modifier.height(10.dp))
            NextLevelCard(shoe)
            Spacer(Modifier.height(10.dp))
            LiteCard(Modifier.fillMaxWidth()) {
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
                    val economy = me?.economy
                    if (economy != null) {
                        // 경제 2판 — 신발 레벨이 정하는 값: 1,000보마다 · 10분에(서버 값 그대로)
                        Fact(stringResource(R.string.lmo_shoe_per_1000), LiteMoneyFormat.rate(economy.rate.per1000), stringResource(R.string.lsh_point_unit), "rate")
                        FactDivider()
                        Fact(stringResource(R.string.lmo_shoe_per_slot), LiteMoneyFormat.slot(economy.rate.slotPoints), stringResource(R.string.lsh_point_unit), "slot")
                    } else {
                        Fact(stringResource(R.string.lsh_fact_cap), shoe?.let { LiteFormat.count(it.cap.toLong()) }, stringResource(R.string.lsh_point_unit), "cap")
                    }
                    FactDivider()
                    Fact(stringResource(R.string.lsh_fact_today), me?.let { LiteFormat.count(it.todayPoints.toLong()) }, stringResource(R.string.lsh_point_unit), "today")
                    if (economy == null) {
                        FactDivider()
                        Fact(stringResource(R.string.lsh_fact_distance), me?.let { LiteFormat.km1(it.totalKm) }, stringResource(R.string.lsh_km), "distance")
                    }
                }
            }
            Spacer(Modifier.height(10.dp))
            LitePupScene(Modifier.fillMaxWidth().weight(1f).heightIn(min = 80.dp), focus = .5f)
            Spacer(Modifier.height(12.dp))
            // 다른 신발(인앱결제) — 지금은 잠금. 눌러 들어가면 신발 사기 모양만(잠금) 보인다
            LitePrimaryButton(stringResource(R.string.lsh_more_shoes), onShop, Modifier.testTag("lite-shoe-more"), locked = true)
            Spacer(Modifier.height(12.dp))
        }
    }
}

/** 다음 레벨까지 — 남은 걸음 · 초록 막대(끝 레벨이면 가득 · 한 줄) */
@Composable
private fun NextLevelCard(shoe: LiteShoe?) {
    val c = Lite.colors
    LiteCard(Modifier.fillMaxWidth().testTag("lite-shoe-next")) {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    stringResource(if (shoe?.maxed == true) R.string.lsh_max_level else R.string.lsh_next_level),
                    style = liteText(14.sp, c.label, FontWeight.SemiBold), modifier = Modifier.weight(1f),
                )
                if (shoe != null && !shoe.maxed) {
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text(LiteFormat.count(shoe.toNext), style = liteNum(17.sp, c.text), modifier = Modifier.alignByBaseline())
                        Text(stringResource(R.string.lsh_steps_unit), style = liteText(12.sp, c.label, FontWeight.SemiBold), modifier = Modifier.padding(start = 2.dp).alignByBaseline())
                    }
                } else if (shoe == null) {
                    Text("—", style = liteNum(17.sp, c.text))
                }
            }
            Box(Modifier.padding(top = 10.dp).fillMaxWidth().height(10.dp).clip(CircleShape).background(c.adFill)) {
                val p = shoe?.progress ?: 0f
                if (p > 0f) Box(Modifier.fillMaxHeight().fillMaxWidth(p).clip(CircleShape).background(c.point))
            }
        }
    }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.Fact(label: String, value: String?, unit: String, tag: String) {
    val c = Lite.colors
    Column(
        Modifier.weight(1f).padding(vertical = 13.dp).semantics(mergeDescendants = true) {}.testTag("lite-shoe-$tag"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(label, style = liteText(12.sp, c.label, FontWeight.SemiBold), textAlign = TextAlign.Center)
        Row(Modifier.padding(top = 2.dp), verticalAlignment = Alignment.Bottom) {
            Text(value ?: "—", style = liteNum(24.sp, c.text), modifier = Modifier.alignByBaseline())
            if (value != null) {
                Text(unit, style = liteText(13.sp, c.text, FontWeight.SemiBold), modifier = Modifier.padding(start = 2.dp).alignByBaseline())
            }
        }
    }
}

@Composable
private fun FactDivider() {
    Box(Modifier.width(1.dp).fillMaxHeight().padding(vertical = 12.dp).background(Lite.colors.divider))
}

/** 라이트 신발 모델 → 그림 · 이름. 지금은 기본 신발 하나 — 모르는 모델도 기본 모습으로 */
object LiteShoeLook {
    fun art(model: String?): Int = R.drawable.sneaker_wind_10

    fun name(model: String?): Int = R.string.lsh_shoe_basic
}
