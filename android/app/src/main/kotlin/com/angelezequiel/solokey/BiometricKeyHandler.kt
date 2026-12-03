package com.angelezequiel.solokey

import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import java.util.Arrays
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * SEC-010: la llave del sistema que exige la biometría.
 *
 * Una llave AES-256 del Android Keystore (`solokey_bio`) que solo cifra o descifra dentro de un
 * BiometricPrompt con CryptoObject: sin la huella (o el PIN del equipo en Android 11+) el Keystore no
 * la deja usar, aunque alguien tenga los datos de la app. Se invalida si se registra una huella nueva.
 * El núcleo (carril A) envuelve la clave de la bóveda con 32 bytes al azar; esos 32 bytes son lo que se
 * sella aquí. Sin estado: el sobre (`iv ‖ cifrado ‖ tag`) lo guarda Dart (`BiometricKeyStore`).
 *
 * Canal "com.solokey/biometric_key":
 *   seal({data, title, subtitle})  crea la llave (reemplaza la anterior), pide la biometría y devuelve el sobre.
 *   open({blob, title, subtitle})  pide la biometría y devuelve los datos; null si la persona cancela.
 *   delete()                       borra la llave (apagar la biometría o borrar la bóveda).
 * Errores: INVALIDATED (huella nueva o bloqueo quitado: volver a activar con la maestra), UNAVAILABLE
 * (sin biometría registrada), AUTH_ERROR y BAD_BLOB.
 */
object BiometricKeyHandler {
    const val CHANNEL = "com.solokey/biometric_key"
    private const val ALIAS = "solokey_bio"
    private const val KEYSTORE = "AndroidKeyStore"
    private const val TRANSFORMATION = "AES/GCM/NoPadding"
    private const val IV_LEN = 12

    // En Android 11+ el PIN o patrón del equipo también abre la llave (como el resto de la app);
    // antes, CryptoObject solo admite biometría fuerte.
    private val authenticators: Int
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            BiometricManager.Authenticators.BIOMETRIC_STRONG or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
        } else {
            BiometricManager.Authenticators.BIOMETRIC_STRONG
        }

    fun register(messenger: BinaryMessenger, activity: FragmentActivity) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            val title = call.argument<String>("title") ?: "SoloKey"
            val subtitle = call.argument<String>("subtitle") ?: ""
            when (call.method) {
                "seal" -> {
                    val data = call.argument<ByteArray>("data")
                    if (data == null) result.error("BAD_ARGS", "falta data", null)
                    else seal(activity, data, title, subtitle, result)
                }
                "open" -> {
                    val blob = call.argument<ByteArray>("blob")
                    if (blob == null) result.error("BAD_ARGS", "falta blob", null)
                    else open(activity, blob, title, subtitle, result)
                }
                "delete" -> {
                    deleteKey()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun seal(
        activity: FragmentActivity, data: ByteArray, title: String, subtitle: String,
        result: MethodChannel.Result,
    ) {
        if (!canAuthenticate(activity)) {
            result.error("UNAVAILABLE", "sin biometria registrada", null)
            return
        }
        val cipher = try {
            deleteKey()
            Cipher.getInstance(TRANSFORMATION).apply { init(Cipher.ENCRYPT_MODE, createKey()) }
        } catch (e: Exception) {
            result.error("KEYSTORE_ERROR", e.javaClass.simpleName, null)
            return
        }
        authenticate(activity, cipher, title, subtitle, result) { c ->
            val ct = c.doFinal(data)
            val blob = c.iv + ct
            Arrays.fill(ct, 0)
            blob
        }
    }

    private fun open(
        activity: FragmentActivity, blob: ByteArray, title: String, subtitle: String,
        result: MethodChannel.Result,
    ) {
        if (blob.size <= IV_LEN) {
            result.error("BAD_BLOB", "sobre corto", null)
            return
        }
        val key = loadKey()
        if (key == null) {
            result.error("INVALIDATED", "no hay llave", null)
            return
        }
        val cipher = try {
            Cipher.getInstance(TRANSFORMATION).apply {
                init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, blob, 0, IV_LEN))
            }
        } catch (e: KeyPermanentlyInvalidatedException) {
            deleteKey()
            result.error("INVALIDATED", "huella nueva o bloqueo quitado", null)
            return
        } catch (e: Exception) {
            result.error("KEYSTORE_ERROR", e.javaClass.simpleName, null)
            return
        }
        authenticate(activity, cipher, title, subtitle, result) { c ->
            c.doFinal(blob, IV_LEN, blob.size - IV_LEN)
        }
    }

    private fun authenticate(
        activity: FragmentActivity, cipher: Cipher, title: String, subtitle: String,
        result: MethodChannel.Result, finish: (Cipher) -> ByteArray,
    ) {
        var answered = false
        fun reply(block: () -> Unit) {
            if (answered) return
            answered = true
            block()
        }
        val prompt = BiometricPrompt(
            activity,
            ContextCompat.getMainExecutor(activity),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(auth: BiometricPrompt.AuthenticationResult) {
                    val c = auth.cryptoObject?.cipher
                    if (c == null) {
                        reply { result.error("AUTH_ERROR", "sin cipher", null) }
                        return
                    }
                    try {
                        val out = finish(c)
                        reply { result.success(out) }
                    } catch (e: Exception) {
                        // Un sobre alterado o de otra llave no pasa el tag de GCM.
                        reply { result.error("BAD_BLOB", e.javaClass.simpleName, null) }
                    }
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    when (errorCode) {
                        BiometricPrompt.ERROR_USER_CANCELED,
                        BiometricPrompt.ERROR_NEGATIVE_BUTTON,
                        BiometricPrompt.ERROR_CANCELED -> reply { result.success(null) }
                        else -> reply { result.error("AUTH_ERROR", errorCode.toString(), null) }
                    }
                }

                override fun onAuthenticationFailed() {
                    // Huella no reconocida: el aviso sigue abierto y el sistema lleva los intentos.
                }
            },
        )
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setSubtitle(subtitle)
            .setAllowedAuthenticators(authenticators)
            .apply {
                // Sin el PIN del equipo, el aviso necesita un botón para cancelar.
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
                    setNegativeButtonText(activity.getString(android.R.string.cancel))
                }
            }
            .build()
        prompt.authenticate(info, BiometricPrompt.CryptoObject(cipher))
    }

    private fun canAuthenticate(activity: FragmentActivity): Boolean =
        BiometricManager.from(activity).canAuthenticate(authenticators) == BiometricManager.BIOMETRIC_SUCCESS

    private fun createKey(): SecretKey {
        val spec = KeyGenParameterSpec.Builder(
            ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)
            .apply {
                // Una autenticación por cada uso de la llave.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    setUserAuthenticationParameters(
                        0,
                        KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL,
                    )
                } else {
                    @Suppress("DEPRECATION")
                    setUserAuthenticationValidityDurationSeconds(-1)
                }
            }
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE).run {
            init(spec)
            generateKey()
        }
    }

    private fun loadKey(): SecretKey? {
        val ks = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        return ks.getKey(ALIAS, null) as? SecretKey
    }

    private fun deleteKey() {
        try {
            val ks = KeyStore.getInstance(KEYSTORE).apply { load(null) }
            if (ks.containsAlias(ALIAS)) ks.deleteEntry(ALIAS)
        } catch (_: Exception) {
            // Sin llave que borrar.
        }
    }
}
