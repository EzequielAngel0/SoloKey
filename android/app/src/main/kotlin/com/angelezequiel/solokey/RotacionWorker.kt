package com.angelezequiel.solokey

import android.content.Context
import android.util.Log
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.TimeUnit

/**
 * PLA-21: el aviso de rotacion de Android, una vez al dia, con WorkManager propio (sin el plugin `workmanager`, que
 * aplicaba el plugin de Kotlin, PLA-18 y 22). Levanta un FlutterEngine sin pantalla en `rotationEntrypoint` (como
 * `AutofillAuthActivity` con `autofillEntrypoint`), que corre `runBackgroundRotationCheck()` y avisa por el canal
 * `com.solokey/rotacion` al terminar. Sin la clave maestra: solo lee el archivo de rotaciones.
 */
class RotacionWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {

    override suspend fun doWork(): Result {
        val listo = CompletableDeferred<Unit>()
        var engine: FlutterEngine? = null
        try {
            // El loader y el engine solo en el hilo principal.
            withContext(Dispatchers.Main) {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(applicationContext)
                loader.ensureInitializationComplete(applicationContext, emptyArray())
                val eng = FlutterEngine(applicationContext)
                engine = eng
                // El manejador antes del punto de entrada: sin carrera con el aviso de Dart.
                MethodChannel(eng.dartExecutor.binaryMessenger, CANAL).setMethodCallHandler { call, result ->
                    if (call.method == "listo") listo.complete(Unit)
                    result.success(null)
                }
                eng.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "rotationEntrypoint"),
                )
            }
            if (withTimeoutOrNull(TimeUnit.MINUTES.toMillis(3)) { listo.await() } == null) {
                Log.w(TAG, "rotacion: sin respuesta de Dart")
            } else {
                Log.i(TAG, "rotacion: hecha")
            }
        } catch (e: Exception) {
            Log.w(TAG, "rotacion: fallo ${e.javaClass.simpleName}")
        } finally {
            withContext(NonCancellable + Dispatchers.Main) { engine?.destroy() }
        }
        // Siempre bien: un reintento podria repetir el aviso.
        return Result.success()
    }

    companion object {
        private const val TAG = "SoloKey"
        private const val CANAL = "com.solokey/rotacion"
        private const val NOMBRE = "solokey-rotacion"

        /** El trabajo del plugin de la 1.x (su clase ya no existe al quitarlo). */
        private const val NOMBRE_PLUGIN = "solokey-rotation-check"

        /** Al arrancar la app: quita el trabajo viejo del plugin y deja el propio (KEEP: no reinicia el plazo). */
        fun programar(context: Context) {
            val wm = WorkManager.getInstance(context.applicationContext)
            wm.cancelUniqueWork(NOMBRE_PLUGIN)
            val pedido = PeriodicWorkRequestBuilder<RotacionWorker>(24, TimeUnit.HOURS)
                .setInitialDelay(1, TimeUnit.HOURS)
                .build()
            wm.enqueueUniquePeriodicWork(NOMBRE, ExistingPeriodicWorkPolicy.KEEP, pedido)
        }
    }
}
