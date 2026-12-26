package com.fastapps.nudge

import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

/**
 * Android's own fingerprint box. The phone's key store only lets the key work
 * after a real match, and throws it away when a new finger is added.
 */
object Fingerprint {
    private const val KEY = "nudge.fingerprint"

    /** `none` when the phone has no reader, `empty` when no finger was added. */
    @Suppress("DEPRECATION")
    fun state(app: Context): String {
        if (Build.VERSION.SDK_INT < 28 ||
            !app.packageManager.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT)
        ) return "none"
        // Android 9 cannot tell. Without a finger, making the key fails below.
        if (Build.VERSION.SDK_INT < 29) return "ok"
        val manager = app.getSystemService(BiometricManager::class.java)
        val can = if (Build.VERSION.SDK_INT >= 30) {
            manager.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG)
        } else manager.canAuthenticate()
        return when (can) {
            BiometricManager.BIOMETRIC_SUCCESS -> "ok"
            BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED -> "empty"
            else -> "none"
        }
    }

    /**
     * Answers `ok`, `cancel`, `locked` after too many tries, or `changed` when
     * the fingers on this phone are not the ones it was switched on with.
     */
    fun ask(screen: Activity?, switchOn: Boolean, result: MethodChannel.Result) {
        if (screen == null || Build.VERSION.SDK_INT < 28 || state(screen) != "ok") {
            return result.success("cancel")
        }
        val cipher = try {
            Cipher.getInstance("AES/GCM/NoPadding").apply {
                init(Cipher.ENCRYPT_MODE, if (switchOn) newKey() else oldKey())
            }
        } catch (e: KeyPermanentlyInvalidatedException) {
            return result.success("changed")
        } catch (e: Exception) {
            return result.success("changed")
        }
        var answered = false
        fun answer(what: String) {
            if (!answered) result.success(what)
            answered = true
        }
        BiometricPrompt.Builder(screen)
            .setTitle("Use your fingerprint")
            .setNegativeButton("Use pattern", screen.mainExecutor) { _, _ -> answer("cancel") }
            .build()
            .authenticate(
                BiometricPrompt.CryptoObject(cipher), CancellationSignal(), screen.mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(got: BiometricPrompt.AuthenticationResult) {
                        // Only works after a real match.
                        val real = try {
                            got.cryptoObject.cipher!!.doFinal(byteArrayOf(1)).isNotEmpty()
                        } catch (e: Exception) {
                            false
                        }
                        answer(if (real) "ok" else "cancel")
                    }

                    override fun onAuthenticationError(code: Int, message: CharSequence) = answer(
                        if (code == BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT ||
                            code == BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT_PERMANENT
                        ) "locked" else "cancel"
                    )
                },
            )
    }

    @RequiresApi(28)
    private fun newKey(): SecretKey =
        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder(KEY, KeyProperties.PURPOSE_ENCRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setUserAuthenticationRequired(true)
                    .setInvalidatedByBiometricEnrollment(true)
                    .build()
            )
            generateKey()
        }

    private fun oldKey(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        return store.getKey(KEY, null) as SecretKey
    }
}
