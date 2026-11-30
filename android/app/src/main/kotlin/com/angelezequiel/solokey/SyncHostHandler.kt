package com.angelezequiel.solokey

import android.app.Activity
import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * PLA-13: el celular como anfitrion de la sync. Mientras el servidor corre:
 * - bloqueo de multicast: el Wi-Fi no descarta las preguntas mDNS que llegan al celular;
 * - bloqueo de Wi-Fi: la radio no entra en ahorro de energia y no se cortan las conexiones;
 * - pantalla encendida: si se apaga, Android pausa la app y el servidor deja de contestar.
 * Lo pide `SyncService.startServer` y lo suelta `stopServer` (canal `com.solokey/sync_host`).
 */
class SyncHostHandler private constructor(private val activity: Activity) {

    private val wifi =
        activity.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager

    private val multicastLock = wifi.createMulticastLock("SoloKey:syncHost").apply {
        setReferenceCounted(false)
    }

    // LOW_LATENCY (Android 10+) solo actua con la app al frente y la pantalla encendida, justo el caso.
    @Suppress("DEPRECATION")
    private val wifiLock = wifi.createWifiLock(
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) WifiManager.WIFI_MODE_FULL_LOW_LATENCY
        else WifiManager.WIFI_MODE_FULL_HIGH_PERF,
        "SoloKey:syncHost",
    ).apply { setReferenceCounted(false) }

    private var held = false

    fun hold() {
        if (held) return
        multicastLock.acquire()
        wifiLock.acquire()
        activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        held = true
    }

    fun release() {
        if (multicastLock.isHeld) multicastLock.release()
        if (wifiLock.isHeld) wifiLock.release()
        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        held = false
    }

    // Para la E2E: los dos bloqueos y la pantalla, tal como los ve el sistema.
    private fun state(): Map<String, Boolean> = mapOf(
        "multicast" to multicastLock.isHeld,
        "wifi" to wifiLock.isHeld,
        "screen" to ((activity.window.attributes.flags and
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) != 0),
    )

    companion object {
        private const val CHANNEL = "com.solokey/sync_host"

        fun register(engine: FlutterEngine, activity: Activity): SyncHostHandler {
            val handler = SyncHostHandler(activity)
            MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
                .setMethodCallHandler { call, result ->
                    try {
                        when (call.method) {
                            "hold" -> { handler.hold(); result.success(null) }
                            "release" -> { handler.release(); result.success(null) }
                            "state" -> result.success(handler.state())
                            else -> result.notImplemented()
                        }
                    } catch (e: Exception) {
                        result.error("SYNC_HOST_ERROR", e.message, null)
                    }
                }
            return handler
        }
    }
}
