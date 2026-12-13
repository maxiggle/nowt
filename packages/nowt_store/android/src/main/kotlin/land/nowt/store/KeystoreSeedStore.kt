package land.nowt.store

import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.security.keystore.StrongBoxUnavailableException
import android.util.Base64
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Failures reported to Dart; each code is the `PlatformException` code that
 * `MethodChannelNowtStore` turns into a typed exception.
 */
enum class SeedStoreError(
    val code: String,
) {
    BIOMETRIC_CANCELLED("biometricCancelled"),
    BIOMETRIC_UNAVAILABLE("biometricUnavailable"),
    SEED_INVALIDATED("seedInvalidated"),
    SEED_NOT_FOUND("seedNotFound"),
    SEED_ALREADY_STORED("seedAlreadyStored"),
    KEYSTORE_FAILURE("keystoreFailure"),
}

class SeedStoreException(
    val error: SeedStoreError,
    cause: Throwable? = null,
) : Exception(error.code, cause)

/**
 * Keeps one seed encrypted with an AndroidKeyStore AES-GCM key that needs a
 * strong biometric for every use, in StrongBox when the device has one.
 *
 * The ciphertext lives in app-private shared preferences: it is useless
 * without the key, which never leaves the secure hardware and is destroyed
 * when the enrolled biometrics change.
 */
class KeystoreSeedStore(
    private val context: Context,
) {
    private val preferences = context.getSharedPreferences(PREFERENCES_NAME, Context.MODE_PRIVATE)

    fun hasStoredSeed(): Boolean = preferences.contains(WRAPPED_SEED_PREFERENCE)

    /** Encrypts [seed] after a biometric prompt and zeroes it either way. */
    fun storeSeed(
        seed: ByteArray,
        promptReason: String,
        activity: FragmentActivity,
        onComplete: (SeedStoreError?) -> Unit,
    ) {
        try {
            if (hasStoredSeed()) throw SeedStoreException(SeedStoreError.SEED_ALREADY_STORED)
            if (!isStrongBiometricAvailable()) {
                throw SeedStoreException(SeedStoreError.BIOMETRIC_UNAVAILABLE)
            }
            // A key without ciphertext is left over from an interrupted store.
            deleteWrappingKey()
            val cipher = Cipher.getInstance(CIPHER_TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, createWrappingKey())
            authenticate(cipher, promptReason, activity) { authenticatedCipher, promptError ->
                try {
                    if (promptError != null) throw SeedStoreException(promptError)
                    val ciphertext = authenticatedCipher!!.doFinal(seed)
                    saveWrappedSeed(authenticatedCipher.iv + ciphertext)
                    onComplete(null)
                } catch (exception: Exception) {
                    onComplete(seedStoreErrorFor(exception))
                } finally {
                    seed.fill(0)
                }
            }
        } catch (exception: Exception) {
            seed.fill(0)
            onComplete(seedStoreErrorFor(exception))
        }
    }

    /**
     * Decrypts the seed after a biometric prompt. The seed passed to
     * [onSeedUnlocked] is zeroed as soon as it returns.
     */
    fun readSeed(
        promptReason: String,
        activity: FragmentActivity,
        onSeedUnlocked: (ByteArray) -> Unit,
        onError: (SeedStoreError) -> Unit,
    ) {
        try {
            val wrappedSeed =
                readWrappedSeed() ?: throw SeedStoreException(SeedStoreError.SEED_NOT_FOUND)
            // Changing the enrolled biometrics deletes the key but leaves the
            // ciphertext behind.
            val wrappingKey =
                findWrappingKey() ?: throw SeedStoreException(SeedStoreError.SEED_INVALIDATED)
            val cipher = Cipher.getInstance(CIPHER_TRANSFORMATION)
            cipher.init(
                Cipher.DECRYPT_MODE,
                wrappingKey,
                GCMParameterSpec(GCM_TAG_LENGTH_IN_BITS, wrappedSeed, 0, GCM_IV_LENGTH_IN_BYTES),
            )
            authenticate(cipher, promptReason, activity) { authenticatedCipher, promptError ->
                try {
                    if (promptError != null) throw SeedStoreException(promptError)
                    val seed =
                        authenticatedCipher!!.doFinal(
                            wrappedSeed,
                            GCM_IV_LENGTH_IN_BYTES,
                            wrappedSeed.size - GCM_IV_LENGTH_IN_BYTES,
                        )
                    try {
                        onSeedUnlocked(seed)
                    } finally {
                        seed.fill(0)
                    }
                } catch (exception: Exception) {
                    onError(seedStoreErrorFor(exception))
                }
            }
        } catch (exception: Exception) {
            onError(seedStoreErrorFor(exception))
        }
    }

    fun wipeSeed() {
        preferences.edit().remove(WRAPPED_SEED_PREFERENCE).commit()
        deleteWrappingKey()
    }

    private fun isStrongBiometricAvailable(): Boolean =
        BiometricManager.from(context).canAuthenticate(BIOMETRIC_STRONG) ==
            BiometricManager.BIOMETRIC_SUCCESS

    private fun authenticate(
        cipher: Cipher,
        promptReason: String,
        activity: FragmentActivity,
        onFinish: (Cipher?, SeedStoreError?) -> Unit,
    ) {
        val callback =
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(authentication: BiometricPrompt.AuthenticationResult) {
                    onFinish(authentication.cryptoObject?.cipher, null)
                }

                override fun onAuthenticationError(
                    errorCode: Int,
                    errorMessage: CharSequence,
                ) {
                    onFinish(null, seedStoreErrorForBiometricError(errorCode))
                }
            }
        val promptDescription =
            BiometricPrompt.PromptInfo
                .Builder()
                .setTitle(promptReason)
                .setNegativeButtonText(context.getString(android.R.string.cancel))
                .setAllowedAuthenticators(BIOMETRIC_STRONG)
                .build()
        BiometricPrompt(activity, ContextCompat.getMainExecutor(context), callback)
            .authenticate(promptDescription, BiometricPrompt.CryptoObject(cipher))
    }

    private fun createWrappingKey(): SecretKey {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                return generateWrappingKey(isStrongBoxBacked = true)
            } catch (_: StrongBoxUnavailableException) {
                // Fall through to the TEE.
            }
        }
        return generateWrappingKey(isStrongBoxBacked = false)
    }

    private fun generateWrappingKey(isStrongBoxBacked: Boolean): SecretKey {
        val keySpecification =
            KeyGenParameterSpec
                .Builder(
                    WRAPPING_KEY_ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                ).setKeySize(256)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setUserAuthenticationRequired(true)
                .setInvalidatedByBiometricEnrollment(true)
                .apply {
                    // Zero validity means every single use needs its own prompt.
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                    } else {
                        @Suppress("DEPRECATION")
                        setUserAuthenticationValidityDurationSeconds(-1)
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        setIsStrongBoxBacked(isStrongBoxBacked)
                    }
                }.build()
        return KeyGenerator
            .getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
            .apply { init(keySpecification) }
            .generateKey()
    }

    private fun findWrappingKey(): SecretKey? = loadKeystore().getKey(WRAPPING_KEY_ALIAS, null) as SecretKey?

    private fun deleteWrappingKey() {
        loadKeystore().deleteEntry(WRAPPING_KEY_ALIAS)
    }

    private fun loadKeystore(): KeyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }

    private fun readWrappedSeed(): ByteArray? =
        preferences.getString(WRAPPED_SEED_PREFERENCE, null)?.let { Base64.decode(it, Base64.NO_WRAP) }

    private fun saveWrappedSeed(wrappedSeed: ByteArray) {
        val isSaved =
            preferences
                .edit()
                .putString(WRAPPED_SEED_PREFERENCE, Base64.encodeToString(wrappedSeed, Base64.NO_WRAP))
                .commit()
        if (!isSaved) throw SeedStoreException(SeedStoreError.KEYSTORE_FAILURE)
    }

    private companion object {
        const val ANDROID_KEYSTORE = "AndroidKeyStore"
        const val WRAPPING_KEY_ALIAS = "land.nowt.store.seed-wrapping-key"
        const val PREFERENCES_NAME = "land.nowt.store"
        const val WRAPPED_SEED_PREFERENCE = "wrapped-seed"
        const val CIPHER_TRANSFORMATION = "AES/GCM/NoPadding"
        const val GCM_IV_LENGTH_IN_BYTES = 12
        const val GCM_TAG_LENGTH_IN_BITS = 128
    }
}

internal fun seedStoreErrorFor(exception: Exception): SeedStoreError =
    when (exception) {
        is SeedStoreException -> exception.error
        is KeyPermanentlyInvalidatedException -> SeedStoreError.SEED_INVALIDATED
        else -> SeedStoreError.KEYSTORE_FAILURE
    }

internal fun seedStoreErrorForBiometricError(biometricErrorCode: Int): SeedStoreError =
    when (biometricErrorCode) {
        BiometricPrompt.ERROR_HW_NOT_PRESENT,
        BiometricPrompt.ERROR_HW_UNAVAILABLE,
        BiometricPrompt.ERROR_NO_BIOMETRICS,
        BiometricPrompt.ERROR_NO_DEVICE_CREDENTIAL,
        BiometricPrompt.ERROR_SECURITY_UPDATE_REQUIRED,
        -> SeedStoreError.BIOMETRIC_UNAVAILABLE

        else -> SeedStoreError.BIOMETRIC_CANCELLED
    }
