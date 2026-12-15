package com.stepup.android.ui.screens.pup.anim

import android.content.Context
import android.content.SharedPreferences
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.workDataOf
import com.stepup.android.BuildConfig
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.File
import java.io.FileInputStream
import java.io.FileNotFoundException
import java.io.InputStream
import java.util.concurrent.TimeUnit

/**
 * 스댕이 그림 · 로티 파일 찾기(기획서 25.10). [rel] 은 납품 05_개발전달 기준 상대 경로
 * (예: "assets/pup/p14/live/placed/lv1/bowl_3.png", "out/pupF_room/rooms/room3.jpg").
 * APK 에 든 것이면 앱 assets 에서, 내려받는 묶음이면 filesDir/pup/v<버전>/ 에서 연다. 없으면 null
 * (부르는 쪽이 대체 그림을 쓴다 — 오류를 띄우지 않는다).
 *
 * 이 파일은 공용 계약이다 — 구현은 애니메이션 갈래가 채운다. 서명은 바꾸지 않는다.
 *
 * 구현 메모(서명 밖의 것):
 * - 그림은 webp 로 다시 눌러 넣었다(tools/pup_assets.py). 납품 이름이 .png · .jpg 여도 같은 자리의 .webp 를 연다.
 *   로티는 "anim/..." 경로(anim/index.json 의 파일 이름) — 화면 코드는 [PupLottie] 를 쓴다.
 * - 판(assets_version)은 pup_me 응답 client.assets_version 을 [setAssetsVersion] 으로 넣는다. 묶음 주소는
 *   <앱의 Supabase 주소>/storage/v1/object/public/pup-assets/v<판>/<묶음>.zip, 목록은 같은 자리의 manifest.json.
 * - 받은 묶음은 filesDir/pup/v<판>/<묶음>/ 에 풀고 다 맞으면 .ok 를 둔다(.ok 없는 폴더는 쓰지 않는다).
 * - 테마 방처럼 단계와 상관없는 묶음은 [ensureBundle] 로 부른다(theme_RT_BEACH …). 방 색(보충 납품 roomcolor/)은 1 · 2단계가 APK, 3 ~ 7단계는 그 단계 묶음이다.
 * - 로그아웃(forgetAccount) 때 지우지 않는다(사람 정보가 없다).
 */
object PupAssetStore {
    /** APK assets 안의 뿌리 */
    const val APK_ROOT = "pup14"
    const val DEFAULT_VERSION = 1
    /** 다음 단계 묶음을 미리 받는 게이지(25.10 — 70% 이상) */
    const val PREFETCH_GAUGE = 70
    /** 성격을 바꾼 뒤 옛 성격 묶음을 지우는 때 */
    val OLD_PERSONA_KEEP_MS = TimeUnit.DAYS.toMillis(7)

    private const val PREFS = "pup_assets"
    private const val K_VERSION = "assets_version"
    private const val K_APP = "app_version_code"
    private const val K_PERSONA = "persona"
    private const val K_PERSONA_SINCE = "persona_since"
    internal const val OK = ".ok"

    private val _installs = MutableStateFlow(0)
    /** 묶음이 새로 깔릴 때마다 오른다 — [PupLottie] 가 이것을 보고 받은 판으로 다시 고른다 */
    val installs: StateFlow<Int> = _installs.asStateFlow()

    fun open(context: Context, rel: String): InputStream? {
        val clean = normalize(rel) ?: return null
        val ctx = context.applicationContext
        for (cand in candidates(clean)) {
            try {
                return ctx.assets.open("$APK_ROOT/$cand")
            } catch (_: FileNotFoundException) {
            } catch (_: java.io.IOException) {
            }
            installedDirs(ctx).forEach { dir ->
                val f = File(dir, cand)
                if (f.isFile) return runCatching { FileInputStream(f) }.getOrNull()
            }
        }
        return null
    }

    /** 내려받기를 깨운다(방 진입 뒤). [stage] 지금 단계, [gaugePercent] 다음 단계 미리 받기 판단. */
    fun ensure(context: Context, stage: Int, gaugePercent: Int, persona: String?) {
        val ctx = context.applicationContext
        runCatching {
            val index = PupLottieLoader.index(ctx) ?: return
            cleanup(ctx, index, persona)
            val plan = downloadPlan(index, stage, gaugePercent, persona) { isInstalled(ctx, it) }
            plan.forEach { (bundle, unmetered) -> enqueue(ctx, bundle, unmetered) }
        }
    }

    /** 단계와 상관없는 묶음(테마 방)을 받는다 — 셀룰러에서는 받지 않는다(25.10) */
    fun ensureBundle(context: Context, bundle: String) {
        val ctx = context.applicationContext
        if (!isInstalled(ctx, bundle)) enqueue(ctx, bundle, unmetered = true)
    }

    /** pup_me 응답 client.assets_version. 바뀌면 옛 판 폴더를 다음 [ensure] 때 지운다 */
    fun setAssetsVersion(context: Context, version: Int) {
        if (version <= 0) return
        prefs(context).edit().putInt(K_VERSION, version).apply()
    }

    fun assetsVersion(context: Context): Int = prefs(context).getInt(K_VERSION, DEFAULT_VERSION)

    fun isInstalled(context: Context, bundle: String): Boolean =
        File(versionDir(context.applicationContext), "$bundle/$OK").isFile

    /** anim/ 기준 로티 파일을 지금 열 수 있는지(APK 에 있거나 그 묶음을 받았거나) */
    fun animAvailable(context: Context, index: PupAnimIndex, file: String): Boolean =
        index.bundleOf(file)?.let { isInstalled(context, it) } ?: true

    fun baseUrl(version: Int): String =
        BuildConfig.SUPABASE_URL.trimEnd('/') + "/storage/v1/object/public/pup-assets/v$version"

    // ── 안쪽 ──────────────────────────────────────────────

    internal fun versionDir(ctx: Context, version: Int = assetsVersion(ctx)): File = File(File(ctx.filesDir, "pup"), "v$version")

    internal fun markInstalled() { _installs.value += 1 }

    private fun prefs(ctx: Context): SharedPreferences = ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun installedDirs(ctx: Context): List<File> =
        versionDir(ctx).listFiles()?.filter { it.isDirectory && File(it, OK).isFile }.orEmpty()

    private fun enqueue(ctx: Context, bundle: String, unmetered: Boolean) {
        val req = OneTimeWorkRequestBuilder<PupAssetWorker>()
            .setConstraints(Constraints.Builder()
                .setRequiredNetworkType(if (unmetered) NetworkType.UNMETERED else NetworkType.CONNECTED)
                .setRequiresStorageNotLow(true)
                .build())
            .setInputData(workDataOf(
                PupAssetWorker.KEY_BUNDLE to bundle,
                PupAssetWorker.KEY_VERSION to assetsVersion(ctx),
                PupAssetWorker.KEY_UNMETERED to unmetered,
                PupAssetWorker.KEY_ATTEMPT to 0,
            ))
            .addTag(PupAssetWorker.TAG)
            .build()
        // 다시 시도를 기다리는 중이면 그대로 둔다(30초 · 2분 · 10분 차례를 지킨다)
        // 단, 지금 단계 묶음(아무 망)이 와이파이만 기다리는 미리 받기를 대신해야 하면 바꾼다(25.10 셀룰러에서도 지금 단계)
        val policy = if (!unmetered && waitingWifiOnly(ctx, bundle)) ExistingWorkPolicy.REPLACE else ExistingWorkPolicy.KEEP
        WorkManager.getInstance(ctx).enqueueUniqueWork(PupAssetWorker.uniqueName(bundle), policy, req)
    }

    /** 옛 판 폴더 · 고친 지 7일 지난 옛 성격 묶음을 지운다 */
    private fun cleanup(ctx: Context, index: PupAnimIndex, persona: String?) {
        val p = prefs(ctx)
        val version = assetsVersion(ctx)
        val app = BuildConfig.VERSION_CODE
        val root = File(ctx.filesDir, "pup")
        if (p.getInt(K_APP, -1) != app) {
            root.listFiles()?.filter { it.name != "v$version" }?.forEach { it.deleteRecursively() }
            p.edit().putInt(K_APP, app).apply()
        } else {
            root.listFiles()?.filter { it.isDirectory && it.name.startsWith("v") && it.name != "v$version" }?.forEach { it.deleteRecursively() }
        }
        // 다 받지 못한 임시 폴더
        // (받는 중일 수 있으니 한 시간 넘게 멈춘 것만)
        val stale = System.currentTimeMillis() - 60 * 60 * 1000L
        versionDir(ctx).listFiles()?.filter { it.name.startsWith(PupAssetWorker.TMP_PREFIX) && it.lastModified() < stale }?.forEach { it.deleteRecursively() }
        if (persona != null) {
            val was = p.getString(K_PERSONA, null)
            val now = System.currentTimeMillis()
            if (was != persona) p.edit().putString(K_PERSONA, persona).putLong(K_PERSONA_SINCE, now).apply()
            val since = if (was != persona) now else p.getLong(K_PERSONA_SINCE, now)
            if (now - since >= OLD_PERSONA_KEEP_MS) {
                val keep = (PupAnimIndex.MIN_STAGE..PupAnimIndex.MAX_STAGE).flatMap { index.personaBundles(it, persona) }.toSet()
                versionDir(ctx).listFiles()?.filter { stalePersonaBundle(it.name, keep) }?.forEach { it.deleteRecursively() }
            }
        }
    }

    /**
     * 받을 묶음과 Wi-Fi 만인지(25.10): 지금 단계 묶음이 없으면 바로(셀룰러도), 다음 단계는 게이지 70% 이상이면 미리,
     * 고른 성격 묶음 — 나머지는 Wi-Fi 만. 이미 받은 묶음은 빼고, 단계 차례대로.
     */
    internal fun downloadPlan(
        index: PupAnimIndex, stage: Int, gaugePercent: Int, persona: String?, installed: (String) -> Boolean,
    ): List<Pair<String, Boolean>> {
        val bundles = index.bundles.values.toSet()
        val out = LinkedHashMap<String, Boolean>()
        val st = stage.coerceIn(PupAnimIndex.MIN_STAGE, PupAnimIndex.MAX_STAGE)
        "lv$st".takeIf { it in bundles }?.let { out[it] = false }
        if (gaugePercent >= PREFETCH_GAUGE && st < PupAnimIndex.MAX_STAGE) {
            "lv${st + 1}".takeIf { it in bundles }?.let { out.putIfAbsent(it, true) }
        }
        if (persona != null) index.personaBundles(st, persona).sorted().forEach { out.putIfAbsent(it, true) }
        return out.filterKeys { !installed(it) }.toList()
    }

    /** 성격 묶음 가운데 지금 성격이 쓰지 않는 것(두 성격이 한 파일을 나눠 쓰면 묶음 이름이 다른 성격일 수 있다) */
    internal fun stalePersonaBundle(name: String, keep: Set<String>): Boolean =
        name.startsWith("persona_lv") && name !in keep

    /** 경로 정리 — 앞의 / 를 떼고 .. 는 거절 */
    internal fun normalize(rel: String): String? {
        val r = rel.trim().replace('\\', '/').trimStart('/')
        if (r.isEmpty() || r.split('/').any { it == ".." }) return null
        return r
    }

    /** 납품 이름(.png · .jpg)이면 다시 눌러 넣은 .webp 도 */
    internal fun candidates(rel: String): List<String> {
        val dot = rel.lastIndexOf('.')
        val ext = if (dot > rel.lastIndexOf('/')) rel.substring(dot + 1).lowercase() else ""
        return if (ext == "png" || ext == "jpg" || ext == "jpeg") listOf(rel.substring(0, dot) + ".webp", rel) else listOf(rel)
    }

    /** 이 묶음의 일이 와이파이만 기다리며 아직 돌지 않았는가 */
    private fun waitingWifiOnly(ctx: Context, bundle: String): Boolean = runCatching {
        WorkManager.getInstance(ctx).getWorkInfosForUniqueWork(PupAssetWorker.uniqueName(bundle)).get().any {
            it.state == androidx.work.WorkInfo.State.ENQUEUED &&
                it.constraints.requiredNetworkType == androidx.work.NetworkType.UNMETERED
        }
    }.getOrDefault(false)
}
