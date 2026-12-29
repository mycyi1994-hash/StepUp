package com.stepup.android

import com.stepup.android.data.remote.AuthSession
import com.stepup.android.data.remote.AuthUser
import com.stepup.android.data.repo.PrefsAuthSessionStore
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Exercise the production envelope and migration with a JVM key, never a real session. */
class PrefsAuthSessionStoreTest {
    private val session = AuthSession("sample-access", "sample-refresh", user = AuthUser("test-person"))
    private class Device {
        var file = ""
        var writes = 0
        var key: SecretKey? = null
        fun storage() = PrefsAuthSessionStore(
            read = { file },
            write = { file = it; writes++ },
            erase = { file = "" },
            key = { create ->
                if (create && key == null) key = KeyGenerator.getInstance("AES").run { init(256); generateKey() }
                key
            },
        )
    }

    @Test fun migrationIsAtomicAndOnlyRunsOnce() = runBlocking {
        val device = Device()
        device.file = Json.encodeToString(AuthSession.serializer(), session)
        val store = device.storage()
        val one = async { store.load() }
        val two = async { store.load() }
        assertEquals(session, one.await())
        assertEquals(session, two.await())
        assertEquals(1, device.writes)
        assertFalse(device.file.contains(session.accessToken))
        assertFalse(device.file.contains(session.refreshToken))
        assertEquals(session, device.storage().load())
    }

    @Test fun newWriteUsesFreshIvAndClearSurvivesRestart() = runBlocking {
        val device = Device()
        val store = device.storage()
        store.save(session)
        val first = device.file
        store.save(session)
        assertNotEquals(first, device.file)
        assertEquals(session, device.storage().load())
        store.clear()
        assertNull(device.storage().load())
    }

    @Test fun unreadableOrCorruptSessionsRequireLogin() = runBlocking {
        val device = Device()
        device.storage().save(session)
        val restored = Device().apply { file = device.file }
        assertNull(restored.storage().load())
        assertTrue(restored.file.isEmpty())
        assertNull(restored.key)

        val i = device.file.length / 2
        device.file = device.file.replaceRange(i, i + 1, if (device.file[i] == 'A') "B" else "A")
        assertNull(device.storage().load())
        assertTrue(device.file.isEmpty())
        device.storage().save(session)
        assertEquals(session, device.storage().load())
    }

    @Test fun lostKeyDuringLegacyMigrationDoesNotFallBackToPlaintext() = runBlocking {
        var stored = Json.encodeToString(AuthSession.serializer(), session)
        val store = PrefsAuthSessionStore(
            read = { stored }, write = { stored = it }, erase = { stored = "" }, key = { null },
        )
        assertNull(store.load())
        assertTrue(stored.isEmpty())
        assertTrue(runCatching { store.save(session) }.isFailure)
        assertTrue(stored.isEmpty())
    }
}
