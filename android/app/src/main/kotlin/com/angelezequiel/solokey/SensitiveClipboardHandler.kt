package com.angelezequiel.solokey

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.PersistableBundle
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * SEC-011: lo que SoloKey copia va marcado como sensible. En Android 13+ el sistema no muestra la
 * vista previa del texto al copiar ni lo ofrece en las sugerencias del teclado.
 *
 * Canal "com.solokey/clipboard":
 *   copySensitive(text)  copia el texto con EXTRA_IS_SENSITIVE.
 *   isSensitive()        true si lo que hay en el portapapeles lleva la marca (para la E2E; no lee el texto).
 */
object SensitiveClipboardHandler {
    private const val CHANNEL = "com.solokey/clipboard"

    // La constante existe desde la API 33; antes la cadena es la misma y el sistema la ignora.
    private val sensitiveKey: String
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ClipDescription.EXTRA_IS_SENSITIVE
        } else {
            "android.content.extra.IS_SENSITIVE"
        }

    fun register(engine: FlutterEngine, context: Context) {
        val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "copySensitive" -> {
                    val text = call.argument<String>("text")
                    if (text == null) {
                        result.error("NO_TEXT", "falta text", null)
                    } else {
                        try {
                            val clip = ClipData.newPlainText("", text)
                            clip.description.extras = PersistableBundle().apply {
                                putBoolean(sensitiveKey, true)
                            }
                            clipboard.setPrimaryClip(clip)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("CLIPBOARD_ERROR", e.javaClass.simpleName, null)
                        }
                    }
                }
                "isSensitive" -> {
                    val extras = clipboard.primaryClipDescription?.extras
                    result.success(extras?.getBoolean(sensitiveKey, false) == true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
