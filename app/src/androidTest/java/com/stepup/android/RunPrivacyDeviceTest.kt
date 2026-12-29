package com.stepup.android

import android.app.Notification
import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import com.stepup.android.data.prefs.UserPrefs
import java.io.File
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.job
import kotlinx.coroutines.runBlocking
import androidx.test.platform.app.InstrumentationRegistry
import com.stepup.android.service.RunNotification
import com.stepup.android.service.WalkSessionState
import org.junit.Assert.*
import org.junit.Test

class RunPrivacyDeviceTest {
    @Test fun locationConsentNeverMovesToAnotherAccountOrGuest() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val dir = File(context.cacheDir, "location-test-${UUID.randomUUID()}").apply { mkdirs() }
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        try {
            val prefs = PreferenceDataStoreFactory.create(scope = scope, produceFile = { File(dir, "test.preferences_pb") })
            val auth = PreferenceDataStoreFactory.create(scope = scope, produceFile = { File(dir, "auth.preferences_pb") })
            val previousFlag = booleanPreferencesKey("party_share_location")
            prefs.edit { it[previousFlag] = true }
            val settings = UserPrefs(context, prefs, auth)
            assertFalse(settings.partyShareLocation("account:a"))
            settings.setPartyShareLocation("account:a", true)
            assertTrue(settings.partyShareLocation("account:a"))
            assertNull(prefs.data.first()[previousFlag])
            assertFalse(settings.partyShareLocation("account:b"))
            assertFalse(settings.partyShareLocation("guest"))
            settings.clearPartyShareConsent()
            assertFalse(settings.partyShareLocation("account:a"))
            settings.setPartyShareLocation("guest", true)
            assertFalse(settings.partyShareLocation("guest"))
            settings.setPartyShareLocation("account:b", true)
            settings.setPartyShareLocation("account:b", false)
            assertFalse(settings.partyShareLocation("account:b"))
            settings.setMinimalRunNotification(true)
            assertTrue(UserPrefs(context, prefs, auth).minimalRunNotification.first())
        } finally {
            scope.coroutineContext.job.cancelAndJoin()
            dir.deleteRecursively()
        }
    }

    @Test fun compactModeHasNoMetricsOrActions() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val state = WalkSessionState(isActive = true, steps = 3456, elapsedSec = 1800, gpsKm = 2.75)
        val compact = RunNotification.build(context, state, minimal = true)
        assertEquals(Notification.VISIBILITY_PRIVATE, compact.visibility)
        assertTrue(compact.actions.isNullOrEmpty())
        assertNotNull(compact.contentIntent)
        assertNull(compact.extras.getCharSequence(Notification.EXTRA_TEXT))
        assertNull(compact.extras.getCharSequence("android.shortCriticalText"))
        assertNull(compact.contentView)
        assertNull(compact.bigContentView)
        val detailed = RunNotification.build(context, state, minimal = false)
        assertFalse(detailed.actions.isNullOrEmpty())
    }
}
