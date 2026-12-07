package com.stepup.android.ui.screens.pup.anim

import kotlinx.coroutines.IO
import android.content.Context
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.longOrNull
import java.io.File
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.TimeUnit
import java.util.zip.ZipInputStream

/**
 * 스댕이 내려받기 묶음 하나를 받아 푼다(기획서 25.10).
 * manifest.json 의 bytes · sha256 이 맞아야 풀고, 푼 파일이 files[] 와 같아야 .ok 를 둔다.
 * 실패하면 30초 · 2분 · 10분 뒤 다시, 그 뒤는 다음 방 진입 때(화면에 오류를 띄우지 않는다).
 */
class PupAssetWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {

    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val bundle = inputData.getString(KEY_BUNDLE) ?: return@withContext Result.failure()
        val version = inputData.getInt(KEY_VERSION, PupAssetStore.DEFAULT_VERSION)
        val attempt = inputData.getInt(KEY_ATTEMPT, 0)
        val unmetered = inputData.getBoolean(KEY_UNMETERED, true)
        val ctx = applicationContext
        if (version != PupAssetStore.assetsVersion(ctx)) return@withContext Result.success()   // 판이 바뀜 — 다음 진입이 새 판으로
        val dest = File(PupAssetStore.versionDir(ctx, version), bundle)
        if (File(dest, PupAssetStore.OK).isFile) return@withContext Result.success()
        val outcome = runCatching { fetch(ctx, bundle, version, dest) }.getOrElse { Outcome.RETRY }
        when (outcome) {
            Outcome.DONE -> { PupAssetStore.markInstalled(); Result.success() }
            Outcome.MISSING -> Result.failure()
            Outcome.RETRY -> {
                val delay = retryDelaySec(attempt)
                if (delay != null) scheduleRetry(ctx, bundle, version, unmetered, attempt + 1, delay)
                Result.failure()
            }
        }
    }

    private enum class Outcome { DONE, MISSING, RETRY }

    private fun fetch(ctx: Context, bundle: String, version: Int, dest: File): Outcome {
        val base = PupAssetStore.baseUrl(version)
        val manifest = get("$base/manifest.json")?.use { it.readBytes().decodeToString() } ?: return Outcome.RETRY
        val entry = parseManifest(manifest)[bundle] ?: return Outcome.MISSING
        val tmpZip = File(ctx.cacheDir, "pup_${bundle}_v$version.zip")
        try {
            val digest = MessageDigest.getInstance("SHA-256")
            var total = 0L
            val stream = get("$base/$bundle.zip") ?: return Outcome.RETRY
            stream.use { input ->
                tmpZip.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > entry.bytes) return Outcome.RETRY
                        digest.update(buf, 0, n)
                        out.write(buf, 0, n)
                    }
                }
            }
            if (total != entry.bytes || hex(digest.digest()) != entry.sha256) return Outcome.RETRY
            val tmpDir = File(dest.parentFile, TMP_PREFIX + bundle)
            tmpDir.deleteRecursively()
            tmpDir.mkdirs()
            val written = tmpZip.inputStream().use { unzip(it, tmpDir) }
            if (written == null || !filesMatch(written, entry.files)) { tmpDir.deleteRecursively(); return Outcome.RETRY }
            dest.deleteRecursively()
            if (!tmpDir.renameTo(dest)) { tmpDir.deleteRecursively(); return Outcome.RETRY }
            File(dest, PupAssetStore.OK).writeText(entry.sha256)
            return Outcome.DONE
        } finally {
            tmpZip.delete()
        }
    }

    private fun get(url: String): InputStream? {
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.connectTimeout = 15_000
        conn.readTimeout = 30_000
        conn.instanceFollowRedirects = true
        val code = conn.responseCode
        if (code !in 200..299) { conn.disconnect(); return null }
        return conn.inputStream
    }

    companion object {
        const val TAG = "pup_assets"
        const val KEY_BUNDLE = "bundle"
        const val KEY_VERSION = "version"
        const val KEY_ATTEMPT = "attempt"
        const val KEY_UNMETERED = "unmetered"
        const val TMP_PREFIX = ".tmp_"
        /** 다시 시도 간격(초) — 30초 · 2분 · 10분 */
        val RETRY_DELAYS_SEC = longArrayOf(30, 120, 600)

        fun uniqueName(bundle: String) = "pup_asset_$bundle"

        fun retryDelaySec(attempt: Int): Long? = RETRY_DELAYS_SEC.getOrNull(attempt)

        private fun scheduleRetry(ctx: Context, bundle: String, version: Int, unmetered: Boolean, attempt: Int, delaySec: Long) {
            val req = OneTimeWorkRequestBuilder<PupAssetWorker>()
                .setInitialDelay(delaySec, TimeUnit.SECONDS)
                .setConstraints(Constraints.Builder()
                    .setRequiredNetworkType(if (unmetered) NetworkType.UNMETERED else NetworkType.CONNECTED)
                    .setRequiresStorageNotLow(true)
                    .build())
                .setInputData(workDataOf(KEY_BUNDLE to bundle, KEY_VERSION to version, KEY_UNMETERED to unmetered, KEY_ATTEMPT to attempt))
                .addTag(TAG)
                .build()
            // 같은 이름의 작업(지금 끝나는 이것)을 다음 시도로 바꿔 둔다 — 그 사이 방에 들어와도 KEEP 이라 앞당기지 않는다
            WorkManager.getInstance(ctx).enqueueUniqueWork(uniqueName(bundle), ExistingWorkPolicy.REPLACE, req)
        }

        class Entry(val name: String, val bytes: Long, val sha256: String, val files: List<String>)

        fun parseManifest(text: String): Map<String, Entry> {
            val root = Json.parseToJsonElement(text).jsonObject
            return root["bundles"]?.jsonArray.orEmpty().mapNotNull { el ->
                val o = el.jsonObject
                val name = (o["name"] as? JsonPrimitive)?.contentOrNull ?: return@mapNotNull null
                val bytes = (o["bytes"] as? JsonPrimitive)?.longOrNull ?: return@mapNotNull null
                val sha = (o["sha256"] as? JsonPrimitive)?.contentOrNull?.lowercase() ?: return@mapNotNull null
                val files = o["files"]?.jsonArray.orEmpty().mapNotNull { (it as? JsonPrimitive)?.contentOrNull }
                name to Entry(name, bytes, sha, files)
            }.toMap()
        }

        /** 풀기 — 폴더 밖으로 나가는 이름(zip slip)이 있으면 null. 돌려주는 것은 푼 파일 이름들 */
        fun unzip(input: InputStream, into: File): List<String>? {
            val root = into.canonicalFile
            val names = ArrayList<String>()
            ZipInputStream(input.buffered()).use { zip ->
                while (true) {
                    val e = zip.nextEntry ?: break
                    if (e.isDirectory) continue
                    val out = File(root, e.name).canonicalFile
                    if (!out.path.startsWith(root.path + File.separator)) return null
                    out.parentFile?.mkdirs()
                    out.outputStream().use { zip.copyTo(it) }
                    names += e.name
                }
            }
            return names
        }

        fun filesMatch(written: List<String>, expected: List<String>): Boolean =
            written.size == expected.size && written.toSet() == expected.toSet()

        fun hex(b: ByteArray): String = b.joinToString("") { "%02x".format(it) }
    }
}
