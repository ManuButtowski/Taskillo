package dev.devkomp.taskillo

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import dev.devkomp.taskillo.push.PushModel
import dev.devkomp.taskillo.today.BackgroundWork
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PushModel.CHANNEL)
            .also {
                it.setMethodCallHandler { call, result ->
                    if (call.method == PushModel.GET_TOKEN) token(result) else result.notImplemented()
                }
                current = it
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        if (current === channel) current = null
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        isInForeground = true
    }

    override fun onPause() {
        isInForeground = false
        super.onPause()
    }

    /** `null` sin Firebase configurado o sin servicios de Google (FR-011). */
    private fun token(result: MethodChannel.Result) {
        if (FirebaseApp.getApps(this).isEmpty()) return result.success(null)
        FirebaseMessaging.getInstance().token.addOnCompleteListener {
            result.success(if (it.isSuccessful) it.result else null)
        }
    }

    companion object {
        /** La lee el servicio de mensajería desde su hilo. */
        @Volatile
        var isInForeground = false
            private set

        private var current: MethodChannel? = null

        /**
         * Pide a la app abierta que sincronice (hilo principal). Si Dart aún no
         * escucha o la app ya no está, lo hace el segundo plano.
         */
        fun requestSync(context: Context) {
            val app = current
            if (app == null || !isInForeground) {
                BackgroundWork.sync(context)
                return
            }
            app.invokeMethod(
                PushModel.SYNC_REQUESTED,
                null,
                object : MethodChannel.Result {
                    override fun success(result: Any?) = Unit

                    override fun error(code: String, message: String?, details: Any?) {
                        BackgroundWork.sync(context)
                    }

                    override fun notImplemented() {
                        BackgroundWork.sync(context)
                    }
                },
            )
        }
    }
}
