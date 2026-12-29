package com.stepup.android.data.repo

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import com.stepup.android.data.prefs.UserPrefs
import com.stepup.android.data.remote.AuthSession
import com.stepup.android.data.remote.AuthSessionStore
import java.security.KeyStore
import java.security.UnrecoverableKeyException
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.Json

/**
 * The session stays in the backup-excluded DataStore. Store one authenticated
 * envelope so that the tokens and their expiry always change together.
 * Also serialize the offline recordingOwner() read with the initial migration.
 */
class PrefsAuthSessionStore internal constructor(
    private val read: suspend () -> String,
    private val write: suspend (String) -> Unit,
    private val erase: suspend () -> Unit,
    private val key: (create: Boolean) -> SecretKey?,
) : AuthSessionStore {
    constructor(prefs: UserPrefs) : this(
        prefs::storedAuthSession, prefs::setEncryptedAuthSession, prefs::clearAuthSession, SessionKey::get,
    )

    private val lock = Mutex()

    override suspend fun load(): AuthSession? = withContext(Dispatchers.IO) {
        lock.withLock {
            val raw = read()
            if (raw.isBlank()) return@withLock null
            val legacy = raw.trimStart().startsWith("{")
            val session = try {
                val cleartext = if (legacy) raw else decrypt(raw)
                json.decodeFromString<AuthSession>(cleartext).also {
                    require(it.accessToken.isNotBlank() && it.refreshToken.isNotBlank())
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                // Never hand an unverified or unreadable session to a caller.
                // Leave the running database and all unrelated preferences alone.
                erase()
                return@withLock null
            }
            if (legacy) {
                val encrypted = try {
                    encrypt(session)
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    erase()
                    return@withLock null
                }
                // DataStore commits atomically. A failed disk write is retried on next load.
                write(encrypted)
            }
            session
        }
    }

    override suspend fun save(session: AuthSession) = withContext(Dispatchers.IO) {
        lock.withLock { write(encrypt(session)) }
    }

    override suspend fun clear() = lock.withLock { erase() }

    private fun encrypt(session: AuthSession): String {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        try {
            cipher.init(Cipher.ENCRYPT_MODE, checkNotNull(key(true)))
        } catch (invalid: KeyPermanentlyInvalidatedException) {
            SessionKey.discard()
            throw invalid
        }
        val iv = cipher.iv
        check(iv.size == IV_BYTES)
        cipher.updateAAD(PREFIX.toByteArray())
        val payload = json.encodeToString(AuthSession.serializer(), session).toByteArray()
        val ciphertext = cipher.doFinal(payload)
        return PREFIX + Base64.getEncoder().encodeToString(iv + ciphertext)
    }

    private fun decrypt(envelope: String): String {
        require(envelope.startsWith(PREFIX))
        val payload = Base64.getDecoder().decode(envelope.substring(PREFIX.length))
        require(payload.size > IV_BYTES + TAG_BITS / 8)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        try {
            cipher.init(Cipher.DECRYPT_MODE, checkNotNull(key(false)), GCMParameterSpec(TAG_BITS, payload, 0, IV_BYTES))
        } catch (invalid: KeyPermanentlyInvalidatedException) {
            SessionKey.discard()
            throw invalid
        }
        cipher.updateAAD(PREFIX.toByteArray())
        return String(cipher.doFinal(payload, IV_BYTES, payload.size - IV_BYTES), Charsets.UTF_8)
    }

    private companion object {
        const val PREFIX = "stepup-auth-v1:"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val IV_BYTES = 12
        const val TAG_BITS = 128
        val json = Json { ignoreUnknownKeys = true }
    }
}

/** No biometric requirement here: the app uploads completed runs in the background. */
private object SessionKey {
    private const val PROVIDER = "AndroidKeyStore"
    private const val ALIAS = "stepup-auth-v1"

    @Synchronized
    fun discard() {
        KeyStore.getInstance(PROVIDER).apply { load(null) }.deleteEntry(ALIAS)
    }

    @Synchronized
    fun get(create: Boolean): SecretKey? {
        val keys = KeyStore.getInstance(PROVIDER).apply { load(null) }
        val existing = try {
            keys.getKey(ALIAS, null) as? SecretKey
        } catch (_: UnrecoverableKeyException) {
            keys.deleteEntry(ALIAS)
            null
        }
        if (existing != null || !create) return existing
        val spec = KeyGenParameterSpec.Builder(
            ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        ).setKeySize(256)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setRandomizedEncryptionRequired(true)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER).run {
            init(spec)
            generateKey()
        }
    }
}
