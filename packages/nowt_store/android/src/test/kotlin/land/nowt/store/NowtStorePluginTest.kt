package land.nowt.store

import androidx.biometric.BiometricPrompt
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.mockito.Mockito
import kotlin.test.Test
import kotlin.test.assertEquals

internal class NowtStorePluginTest {
    private val plugin = NowtStorePlugin()
    private val methodResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)

    @Test
    fun readSeedRejectsMissingPromptReason() {
        plugin.onMethodCall(MethodCall("readSeed", emptyMap<String, Any>()), methodResult)

        Mockito.verify(methodResult).error("invalidArgument", "missing promptReason", null)
    }

    @Test
    fun storeSeedRejectsMissingSeed() {
        plugin.onMethodCall(MethodCall("storeSeed", mapOf("promptReason" to "Protect")), methodResult)

        Mockito.verify(methodResult).error("invalidArgument", "missing seed", null)
    }

    @Test
    fun storeSeedRejectsMissingPromptReason() {
        plugin.onMethodCall(MethodCall("storeSeed", mapOf("seed" to ByteArray(32))), methodResult)

        Mockito.verify(methodResult).error("invalidArgument", "missing promptReason", null)
    }

    @Test
    fun unknownMethodIsNotImplemented() {
        plugin.onMethodCall(MethodCall("getPlatformVersion", null), methodResult)

        Mockito.verify(methodResult).notImplemented()
    }

    @Test
    fun dismissedPromptMapsToBiometricCancelled() {
        listOf(
            BiometricPrompt.ERROR_USER_CANCELED,
            BiometricPrompt.ERROR_NEGATIVE_BUTTON,
            BiometricPrompt.ERROR_LOCKOUT,
            BiometricPrompt.ERROR_TIMEOUT,
        ).forEach { biometricErrorCode ->
            assertEquals(SeedStoreError.BIOMETRIC_CANCELLED, seedStoreErrorForBiometricError(biometricErrorCode))
        }
    }

    @Test
    fun missingBiometricsMapToBiometricUnavailable() {
        listOf(
            BiometricPrompt.ERROR_NO_BIOMETRICS,
            BiometricPrompt.ERROR_HW_NOT_PRESENT,
            BiometricPrompt.ERROR_HW_UNAVAILABLE,
        ).forEach { biometricErrorCode ->
            assertEquals(SeedStoreError.BIOMETRIC_UNAVAILABLE, seedStoreErrorForBiometricError(biometricErrorCode))
        }
    }

    @Test
    fun seedStoreExceptionKeepsItsError() {
        assertEquals(
            SeedStoreError.SEED_NOT_FOUND,
            seedStoreErrorFor(SeedStoreException(SeedStoreError.SEED_NOT_FOUND)),
        )
    }

    @Test
    fun unexpectedExceptionMapsToKeystoreFailure() {
        assertEquals(SeedStoreError.KEYSTORE_FAILURE, seedStoreErrorFor(IllegalStateException()))
    }
}
