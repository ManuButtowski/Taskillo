// Recibe los avisos de FCM (spec 006, research R13). Solo está habilitado si hay
// `google-services.json` (`fcmEnabled` en el manifiesto). No lee ni muestra
// datos: pide a Dart que sincronice con la sesión que haya en ese momento.
package dev.devkomp.taskillo.push

import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.work.Operation
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import dev.devkomp.taskillo.MainActivity
import dev.devkomp.taskillo.today.BackgroundWork

class TaskilloMessagingService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        val context = applicationContext
        when (PushModel.route(message.data, MainActivity.isInForeground)) {
            PushModel.Route.IGNORE -> Unit
            // El canal solo se usa desde el hilo principal.
            PushModel.Route.APP ->
                Handler(Looper.getMainLooper()).post { MainActivity.requestSync(context) }
            PushModel.Route.BACKGROUND -> await(BackgroundWork.sync(context))
        }
    }

    override fun onNewToken(token: String) {
        await(BackgroundWork.pushToken(applicationContext, token))
    }

    /** El servicio no acaba hasta que WorkManager ha guardado el trabajo. */
    private fun await(operation: Operation) {
        try {
            operation.result.get()
        } catch (e: Exception) {
            Log.w("taskillo", "aviso sin encolar (${e.javaClass.simpleName})")
        }
    }
}
