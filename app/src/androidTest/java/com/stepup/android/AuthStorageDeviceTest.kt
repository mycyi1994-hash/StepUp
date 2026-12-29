package com.stepup.android

import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.test.platform.app.InstrumentationRegistry
import com.stepup.android.data.prefs.UserPrefs
import com.stepup.android.data.remote.AuthSession
import com.stepup.android.data.remote.AuthUser
import com.stepup.android.data.repo.PrefsAuthSessionStore
import java.io.File
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.job
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Exercises AndroidKeyStore with synthetic credentials in isolated temporary DataStores. */
class AuthStorageDeviceTest {
    @Test fun migratesInPlaceButDoesNotAdoptARestoredLogin() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val dir = File(context.cacheDir, "session-test-${UUID.randomUUID()}").apply { mkdirs() }
        val key = stringPreferencesKey("auth_session")
        val synthetic = AuthSession("sample-access", "sample-refresh", user = AuthUser("example"))
        val legacy = Json.encodeToString(AuthSession.serializer(), synthetic)
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        try {
            val old = PreferenceDataStoreFactory.create(scope = scope, produceFile = { File(dir, "old.preferences_pb") })
            val auth = PreferenceDataStoreFactory.create(scope = scope, produceFile = { File(dir, "auth.preferences_pb") })
            fun open(updated: Boolean) = PrefsAuthSessionStore(UserPrefs(context, old, auth, legacySessionAdoptable = { updated }))
            old.edit { it[key] = legacy }
            assertNull(open(false).load())
            assertNull(old.data.first()[key])

            old.edit { it[key] = legacy }
            assertEquals(synthetic, open(true).load())
            assertNull(old.data.first()[key])
            val stored = auth.data.first()[key].orEmpty()
            assertTrue(stored.isNotEmpty())
            assertFalse(stored.contains(synthetic.refreshToken))
            assertFalse(stored.contains(synthetic.accessToken))
            assertEquals(synthetic, open(true).load())
            open(true).clear()
            // Simulate an interrupted two-file cleanup that left the old value behind.
            old.edit { it[key] = legacy }
            assertNull(open(true).load())
            assertNull(old.data.first()[key])
        } finally {
            scope.coroutineContext.job.cancelAndJoin()
            dir.deleteRecursively()
        }
    }
}
