package com.stepup.android.ui.lite

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.lite.Edition
import com.stepup.android.domain.lite.LiteFormat
import com.stepup.android.domain.lite.LiteMe
import com.stepup.android.ui.components.CircleIconButton
import com.stepup.android.ui.components.Wordmark
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.pup.PupSoonDialog
import com.stepup.android.ui.theme.BrandLogoRole

/**
 * 라이트 내 정보(시안 13) — 로고 · 설정 톱니, 스댕이 사진 · 이름 · LITE 딱지, 파란 거리 카드(지금까지 달린 거리 · 포인트),
 * 내 기록 · 포인트 쓰기 · 내 신발 · 스댕이 키우기, 남은 자리를 채우는 광고, 맨 아래 PRO 계정으로 바꾸기(→ 21 확인 창).
 * 스댕이 키우기는 닫혀 있는 동안(PupFeature.OPEN = false) PRO 와 같은 "준비 중" 팝업.
 */
@Composable
fun LiteMeScreen(
    onSettings: () -> Unit,
    onRecords: () -> Unit,
    onPoints: () -> Unit,
    onShoe: () -> Unit,
    onSwitchPro: () -> Unit,
) {
    val me by rememberLiteMe()
    val name by remember { ServiceLocator.userPrefs.nickname }.collectAsStateWithLifecycle(initialValue = "")
    var pupOpen by rememberSaveable { mutableStateOf(false) }
    LiteMeContent(
        name = name, me = me, onSettings = onSettings, onRecords = onRecords, onPoints = onPoints, onShoe = onShoe,
        onPup = { pupOpen = true }, onSwitchPro = onSwitchPro,
    )
    if (pupOpen) PupSoonDialog(onDismiss = { pupOpen = false })
}

/** 내 정보 — 상태 없는 그림. [me] 를 모르면 숫자 자리는 "—" */
@Composable
fun LiteMeContent(
    name: String,
    me: LiteMe?,
    onSettings: () -> Unit = {},
    onRecords: () -> Unit = {},
    onPoints: () -> Unit = {},
    onShoe: () -> Unit = {},
    onPup: () -> Unit = {},
    onSwitchPro: () -> Unit = {},
    ads: Boolean = LiteAds.PLACEHOLDER,
) {
    val c = Lite.colors
    LiteFillColumn(Modifier.windowInsetsPadding(WindowInsets.statusBars).testTag("lite-me")) {
        Row(Modifier.fillMaxWidth().heightIn(min = 58.dp).padding(start = 4.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Wordmark(BrandLogoRole.Header, Modifier.weight(1f))
            CircleIconButton(
                Icons.Outlined.Settings, stringResource(R.string.profile_tab_settings), onSettings,
                size = 40.dp, modifier = Modifier.testTag("lite-me-settings"),
            )
        }
        Row(Modifier.fillMaxWidth().padding(start = 4.dp, top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            LitePupBadge(60.dp, ring = 3.dp)
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    name.ifBlank { stringResource(R.string.me_default_name) },
                    style = liteText(20.sp, c.text, FontWeight.Bold, 1.25f), maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.semantics { heading() }.testTag("lite-me-name"),
                )
                Spacer(Modifier.height(6.dp))
                EditionBadge(Edition.LITE, large = false)
            }
        }
        Spacer(Modifier.height(16.dp))
        DistanceCard(me)
        Spacer(Modifier.height(10.dp))
        LiteCard(Modifier.fillMaxWidth()) {
            LiteLinkRow(stringResource(R.string.lsh_row_records), onRecords, "lite-me-records")
            LiteRowDivider()
            LiteLinkRow(stringResource(R.string.lsh_row_points), onPoints, "lite-me-points")
            LiteRowDivider()
            LiteLinkRow(stringResource(R.string.lsh_row_shoe), onShoe, "lite-me-shoe")
            LiteRowDivider()
            LiteLinkRow(stringResource(R.string.pup_title), onPup, "lite-me-pup")
        }
        if (ads) {
            Spacer(Modifier.height(10.dp))
            LiteAdSlot(Modifier.weight(1f), minHeight = 80.dp)
        } else {
            Spacer(Modifier.weight(1f))
        }
        Spacer(Modifier.height(12.dp))
        SwitchProCard(onSwitchPro)
        Spacer(Modifier.height(12.dp))
    }
}

/** 파란 거리 카드(시안 .qdraw.b) — 지금까지 달린 거리(큰 숫자 km) · 포인트, 오른쪽 스댕이 */
@Composable
private fun DistanceCard(me: LiteMe?) {
    val shape = RoundedCornerShape(26.dp)
    Box(
        Modifier.fillMaxWidth().heightIn(min = 132.dp).clip(shape).liteStripes(Lite.colors.blue)
            .semantics(mergeDescendants = true) {}.testTag("lite-me-distance"),
    ) {
        Column(Modifier.padding(start = 20.dp, top = 18.dp, bottom = 18.dp, end = 128.dp)) {
            Text(stringResource(R.string.lsh_me_distance), style = liteText(13.sp, Color.White.copy(alpha = .85f), FontWeight.SemiBold))
            Spacer(Modifier.height(6.dp))
            Row(verticalAlignment = Alignment.Bottom) {
                Text(me?.let { LiteFormat.km1(it.totalKm) } ?: "—", style = liteNum(46.sp, Color.White), modifier = Modifier.alignByBaseline())
                if (me != null) {
                    Text(stringResource(R.string.lsh_km), style = liteText(16.sp, Color.White, FontWeight.SemiBold), modifier = Modifier.padding(start = 4.dp).alignByBaseline())
                }
            }
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.lsh_me_points), style = liteText(13.sp, Color.White.copy(alpha = .9f), FontWeight.SemiBold))
                Spacer(Modifier.width(6.dp))
                Text(me?.let { LiteFormat.count(it.points) } ?: "—", style = liteNum(17.sp, Color.White), modifier = Modifier.testTag("lite-me-point-value"))
            }
        }
        LitePupBadge(96.dp, Modifier.align(Alignment.CenterEnd).padding(end = 18.dp))
    }
}

/** 맨 아래 어두운 카드 — PRO 딱지 · PRO 계정으로 바꾸기 › */
@Composable
private fun SwitchProCard(onClick: () -> Unit) {
    val c = Lite.colors
    val shape = RoundedCornerShape(22.dp)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(shape)
            .background(Brush.linearGradient(listOf(c.navyTop, c.navyBottom)), shape)
            .feedbackClickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 12.dp).testTag("lite-me-to-pro"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        EditionBadge(Edition.PRO, large = false)
        Text(stringResource(R.string.lsh_to_pro), style = liteText(15.sp, Color.White, FontWeight.Bold), modifier = Modifier.weight(1f))
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = Color.White.copy(alpha = .7f))
    }
}

/** 카드 안 이동 줄(시안 .qlinks) — 이름 · › */
@Composable
internal fun LiteLinkRow(title: String, onClick: () -> Unit, tag: String, value: String? = null, locked: Boolean = false) {
    val c = Lite.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 54.dp).feedbackClickable(onClick = onClick)
            .padding(start = 16.dp, end = 12.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = liteText(15.sp, if (locked) c.muted else c.text, FontWeight.SemiBold), modifier = Modifier.weight(1f))
        if (value != null) {
            Text(value, style = liteText(14.sp, c.label, FontWeight.SemiBold))
            Spacer(Modifier.width(6.dp))
        }
        if (locked) LiteSoonChip() else Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = c.muted)
    }
}

@Composable
internal fun LiteRowDivider() {
    Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp).height(1.dp).background(Lite.colors.divider))
}
