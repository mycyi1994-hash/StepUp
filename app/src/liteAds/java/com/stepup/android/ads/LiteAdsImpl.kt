package com.stepup.android.ads

import android.app.Activity
import android.content.Context
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.SystemClock
import android.text.TextUtils
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import com.google.android.gms.ads.AdError
import com.google.android.gms.ads.AdListener
import com.google.android.gms.ads.AdLoader
import com.google.android.gms.ads.AdRequest
import com.google.android.gms.ads.FullScreenContentCallback
import com.google.android.gms.ads.LoadAdError
import com.google.android.gms.ads.MobileAds
import com.google.android.gms.ads.nativead.MediaView
import com.google.android.gms.ads.nativead.NativeAd
import com.google.android.gms.ads.nativead.NativeAdOptions
import com.google.android.gms.ads.nativead.NativeAdView
import com.google.android.gms.ads.rewarded.RewardedAd
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback
import com.google.android.gms.ads.rewarded.ServerSideVerificationOptions
import com.stepup.android.BuildConfig
import com.stepup.android.R
import com.stepup.android.ui.lite.Lite
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume

/**
 * 라이트 광고 — Google Mobile Ads(테스트 판 debug · qa 에만). 스토어 판의 같은 이름은 `src/noLiteAds/`.
 *
 * - 네이티브: 라이트 화면의 광고 칸([NativeAdBox]). 받기 전 · 못 받으면 부르는 쪽의 자리표시를 그린다.
 * - 보상형: "광고 보고 체력 10분" · "광고 보고 2배 받기"([showRewarded]). 서버가 준 표(ticket)를 AdMob 서버 확인(SSV)의
 *   custom_data 로 실어 보낸다 — 서버 설정이 "SSV" 면 AdMob 이 엣지 함수 admob-ssv 로 알려 준 뒤에만 보상이 들어간다.
 * 광고 단위 id 는 빌드가 넣는다(BuildConfig.ADMOB_* — 없으면 구글 시험 id).
 */
object LiteAdsImpl {
    private const val TAG = "LiteAds"

    /** Robolectric(단위 검사 · 화면 캡처)에서는 광고를 받지 않는다 — 자리표시만 */
    private val robolectric: Boolean = "robolectric" == Build.FINGERPRINT

    val available: Boolean get() = !robolectric

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val ready = MutableStateFlow(false)

    @Volatile
    private var started = false

    /** 미리 받아 둔 보상형 한 편(받은 지 [REWARDED_TTL_MS] 안) */
    @Volatile
    private var preloaded: Pair<RewardedAd, Long>? = null

    @Volatile
    private var preloading = false

    fun init(context: Context) {
        if (!available || started) return
        started = true
        val app = context.applicationContext
        // 구글 안내대로 첫 초기화는 메인 스레드 밖에서
        scope.launch(Dispatchers.IO) {
            runCatching { MobileAds.initialize(app) { ready.value = true } }
                .onFailure {
                    started = false
                    Log.w(TAG, "광고 SDK 를 깨우지 못했어요", it)
                }
        }
        scope.launch { preloadRewarded(app) }
    }

    @Composable
    fun NativeAdBox(modifier: Modifier, tall: Boolean, fallback: @Composable () -> Unit) {
        if (!available) {
            fallback()
            return
        }
        val context = LocalContext.current
        val isReady by ready.collectAsState()
        var ad by remember { mutableStateOf<NativeAd?>(null) }
        val holder = remember { arrayOfNulls<NativeAd>(1) }
        DisposableEffect(Unit) {
            onDispose {
                holder[0]?.destroy()
                holder[0] = null
            }
        }
        LaunchedEffect(isReady) {
            if (!isReady || ad != null) return@LaunchedEffect
            val got = loadNative(context)
            holder[0] = got
            ad = got
        }
        val loaded = ad
        if (loaded == null) {
            fallback()
            return
        }
        val c = Lite.colors
        val style = NativeStyle(
            panel = c.panel.toArgb(), line = c.line.toArgb(), text = c.text.toArgb(), label = c.label.toArgb(),
            badgeFill = c.adFill.toArgb(), button = c.blue.toArgb(), buttonText = Color.White.toArgb(),
        )
        val badge = context.getString(R.string.lsh_ad)
        AndroidView(
            modifier = modifier,
            factory = { ctx -> buildNativeView(ctx, tall, style, badge) },
            update = { view -> bindNative(view, loaded) },
        )
    }

    suspend fun showRewarded(activity: Activity, userId: String, ticket: String): RewardedOutcome {
        if (!available) return RewardedOutcome.Unavailable
        init(activity)
        val ad = takePreloaded() ?: when (val r = loadRewarded(activity)) {
            is Loaded -> r.ad
            is NotLoaded -> return RewardedOutcome.Failed(r.code)
        }
        ad.setServerSideVerificationOptions(
            ServerSideVerificationOptions.Builder().setUserId(userId).setCustomData(ticket).build(),
        )
        val outcome = withContext(Dispatchers.Main) {
            suspendCancellableCoroutine { cont ->
                var earned = false
                ad.fullScreenContentCallback = object : FullScreenContentCallback() {
                    override fun onAdDismissedFullScreenContent() {
                        if (cont.isActive) cont.resume(if (earned) RewardedOutcome.Earned else RewardedOutcome.Dismissed)
                    }

                    override fun onAdFailedToShowFullScreenContent(error: AdError) {
                        if (cont.isActive) cont.resume(RewardedOutcome.Failed(error.code))
                    }
                }
                ad.show(activity) { earned = true }
            }
        }
        // 다음 편을 미리 — 기다리는 시간을 줄인다
        scope.launch { preloadRewarded(activity.applicationContext) }
        return outcome
    }

    // ── 보상형 받기 ───────────────────────────────────────────────────

    private sealed interface RewardedLoad
    private class Loaded(val ad: RewardedAd) : RewardedLoad
    private class NotLoaded(val code: Int) : RewardedLoad

    private fun takePreloaded(): RewardedAd? {
        val p = preloaded ?: return null
        preloaded = null
        return p.first.takeIf { SystemClock.elapsedRealtime() - p.second < REWARDED_TTL_MS }
    }

    private suspend fun preloadRewarded(context: Context) {
        if (preloading || preloaded != null) return
        preloading = true
        try {
            (loadRewarded(context) as? Loaded)?.let { preloaded = it.ad to SystemClock.elapsedRealtime() }
        } finally {
            preloading = false
        }
    }

    private suspend fun loadRewarded(context: Context): RewardedLoad = withContext(Dispatchers.Main) {
        withTimeoutOrNull(LOAD_MS) {
            suspendCancellableCoroutine<RewardedLoad> { cont ->
                RewardedAd.load(
                    context,
                    BuildConfig.ADMOB_REWARDED_UNIT,
                    AdRequest.Builder().build(),
                    object : RewardedAdLoadCallback() {
                        override fun onAdLoaded(ad: RewardedAd) {
                            if (cont.isActive) cont.resume(Loaded(ad))
                        }

                        override fun onAdFailedToLoad(error: LoadAdError) {
                            Log.i(TAG, "보상형 광고를 받지 못했어요 ${error.code}")
                            if (cont.isActive) cont.resume(NotLoaded(error.code))
                        }
                    },
                )
            }
        } ?: NotLoaded(TIMEOUT_CODE)
    }

    // ── 네이티브 ─────────────────────────────────────────────────────

    private suspend fun loadNative(context: Context): NativeAd? = withContext(Dispatchers.Main) {
        withTimeoutOrNull(LOAD_MS) {
            suspendCancellableCoroutine<NativeAd?> { cont ->
                val loader = AdLoader.Builder(context, BuildConfig.ADMOB_NATIVE_UNIT)
                    .forNativeAd { native ->
                        if (cont.isActive) cont.resume(native) else native.destroy()
                    }
                    .withAdListener(object : AdListener() {
                        override fun onAdFailedToLoad(error: LoadAdError) {
                            Log.i(TAG, "네이티브 광고를 받지 못했어요 ${error.code}")
                            if (cont.isActive) cont.resume(null)
                        }
                    })
                    .withNativeAdOptions(
                        NativeAdOptions.Builder()
                            .setAdChoicesPlacement(NativeAdOptions.ADCHOICES_TOP_RIGHT)
                            .setMediaAspectRatio(NativeAdOptions.NATIVE_MEDIA_ASPECT_RATIO_LANDSCAPE)
                            .build(),
                    )
                    .build()
                loader.loadAd(AdRequest.Builder().build())
            }
        }
    }

    private class NativeStyle(
        val panel: Int, val line: Int, val text: Int, val label: Int,
        val badgeFill: Int, val button: Int, val buttonText: Int,
    )

    /**
     * 광고 칸 — 라이트 카드 모양(둥근 20 · 선 1). 정책상 그림(미디어)은 늘 보이게 둔다(가장 작아도 120dp — 동영상 광고의 하한):
     * 큰 칸은 위에 넓은 그림 + 아래 한 줄, 작은 칸은 왼쪽 그림 + 오른쪽 글. "광고" 딱지와 AdChoices 는 늘 보인다.
     */
    private fun buildNativeView(ctx: Context, tall: Boolean, s: NativeStyle, badgeText: String): NativeAdView {
        fun dp(v: Int) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), ctx.resources.displayMetrics).toInt()
        val root = NativeAdView(ctx)
        root.background = GradientDrawable().apply {
            cornerRadius = dp(20).toFloat()
            setColor(s.panel)
            setStroke(dp(1), s.line)
        }
        root.clipToOutline = true
        val media = MediaView(ctx).apply { setImageScaleType(ImageView.ScaleType.CENTER_CROP) }
        val icon = ImageView(ctx).apply { scaleType = ImageView.ScaleType.CENTER_CROP }
        val headline = TextView(ctx).apply {
            setTextColor(s.text)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            setTypeface(typeface, Typeface.BOLD)
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
        }
        val body = TextView(ctx).apply {
            setTextColor(s.label)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
        }
        val badge = TextView(ctx).apply {
            text = badgeText
            setTextColor(s.label)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            setTypeface(typeface, Typeface.BOLD)
            setPadding(dp(6), dp(2), dp(6), dp(2))
            background = GradientDrawable().apply {
                cornerRadius = dp(6).toFloat()
                setColor(s.badgeFill)
            }
        }
        val action = TextView(ctx).apply {
            setTextColor(s.buttonText)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            setTypeface(typeface, Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(dp(12), dp(8), dp(12), dp(8))
            background = GradientDrawable().apply {
                cornerRadius = dp(12).toFloat()
                setColor(s.button)
            }
        }
        val texts = LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            addView(LinearLayout(ctx).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                addView(badge)
                addView(View(ctx), LinearLayout.LayoutParams(dp(6), 1))
                addView(headline, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            })
            addView(body, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(4) })
        }
        val line = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(14), dp(12), dp(14), dp(12))
            addView(icon, LinearLayout.LayoutParams(dp(36), dp(36)).apply { marginEnd = dp(10) })
            addView(texts, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            addView(action, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { marginStart = dp(10) })
        }
        val content = if (tall) {
            LinearLayout(ctx).apply {
                orientation = LinearLayout.VERTICAL
                addView(media, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f).apply { height = 0 })
                addView(line, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
            }.also { media.minimumHeight = dp(120) }
        } else {
            icon.visibility = View.GONE
            LinearLayout(ctx).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(8), dp(8), 0, dp(8))
                addView(media, LinearLayout.LayoutParams(dp(120), dp(120)))
                addView(line, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            }
        }
        root.addView(content, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        root.mediaView = media
        root.headlineView = headline
        root.bodyView = body
        root.iconView = icon
        root.callToActionView = action
        root.tag = "lite-native-ad"
        return root
    }

    private fun bindNative(root: NativeAdView, ad: NativeAd) {
        (root.headlineView as? TextView)?.text = ad.headline
        (root.bodyView as? TextView)?.apply {
            text = ad.body
            visibility = if (ad.body.isNullOrBlank()) View.GONE else View.VISIBLE
        }
        (root.callToActionView as? TextView)?.apply {
            text = ad.callToAction
            visibility = if (ad.callToAction.isNullOrBlank()) View.GONE else View.VISIBLE
        }
        (root.iconView as? ImageView)?.apply {
            val d = ad.icon?.drawable
            if (d != null && visibility != View.GONE) setImageDrawable(d) else if (d == null) visibility = View.GONE
        }
        ad.mediaContent?.let { root.mediaView?.mediaContent = it }
        root.setNativeAd(ad)
    }

    private const val LOAD_MS = 15_000L
    private const val REWARDED_TTL_MS = 50 * 60 * 1000L
    private const val TIMEOUT_CODE = -1
}
