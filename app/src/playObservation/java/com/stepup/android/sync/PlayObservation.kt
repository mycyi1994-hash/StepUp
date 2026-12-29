package com.stepup.android.sync

import android.content.Context
import com.google.android.gms.tasks.Tasks
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.StandardIntegrityManager.PrepareIntegrityTokenRequest
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenRequest
import com.stepup.android.BuildConfig
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.UrlConnectionPoster
import java.security.MessageDigest
import java.util.Base64
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.json.JSONObject

/** Play release only. At most one independent observation per process, with no retries or local persistence. */
internal object PlayObservation {
    private val started = AtomicBoolean()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    fun record(context: Context) {
        if (BuildConfig.PLAY_CLOUD_PROJECT_NUMBER <= 0L || !started.compareAndSet(false, true)) return
        scope.launch {
            // Device availability, cancellation and network errors have no effect on recorded runs.
            runCatching { observe(context.applicationContext) }
        }
    }

    private suspend fun observe(app: Context) {
        @Suppress("DEPRECATION")
        if (app.packageManager.getInstallerPackageName(app.packageName) != "com.android.vending") return
        val base = BuildConfig.SUPABASE_URL.trimEnd('/')
        if (!base.startsWith("https://")) return
        val auth = ServiceLocator.sessionHolder.observationToken() ?: return
        val endpoint = "$base/functions/v1/play-attest"
        val headers = mapOf(
            "apikey" to BuildConfig.SUPABASE_KEY,
            "Authorization" to "Bearer $auth",
            "Content-Type" to "application/json",
        )
        val client = UrlConnectionPoster(timeoutMillis = 4_000)
        val version = BuildConfig.VERSION_CODE
        val request = JSONObject().put("action", "challenge").put("version", version)
        val response = client.post(endpoint, request.toString(), headers)
        if (response.status != 200) return
        val challenge = JSONObject(response.body).getString("challenge")
        if (challenge.length !in 64..200) return
        val binding = "stepup-play-v1|${app.packageName}|run-upload|$version|$challenge"
        val hash = Base64.getUrlEncoder().withoutPadding().encodeToString(
            MessageDigest.getInstance("SHA-256").digest(binding.toByteArray(Charsets.UTF_8)),
        )
        val manager = IntegrityManagerFactory.createStandard(app)
        val prepare = PrepareIntegrityTokenRequest.builder()
            .setCloudProjectNumber(BuildConfig.PLAY_CLOUD_PROJECT_NUMBER).build()
        val provider = Tasks.await(manager.prepareIntegrityToken(prepare), 12, TimeUnit.SECONDS)
        val proof = StandardIntegrityTokenRequest.builder().setRequestHash(hash).build()
        val token = Tasks.await(provider.request(proof), 10, TimeUnit.SECONDS).token()
        if (ServiceLocator.sessionHolder.observationToken() != auth) return
        request.put("action", "observe").put("challenge", challenge).put("token", token)
        client.post(endpoint, request.toString(), headers)
    }
}
