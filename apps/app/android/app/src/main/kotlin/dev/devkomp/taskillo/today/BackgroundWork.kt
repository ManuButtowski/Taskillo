// Encola desde Kotlin las tareas Dart de `workmanager` (research R8 de la spec
// 006). La entrada la construye el propio plugin: si cambia su formato, esto no
// compila.
package dev.devkomp.taskillo.today

import android.content.Context
import android.os.Build
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.Operation
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager
import dev.fluttercommunity.workmanager.BackgroundWorker
import dev.fluttercommunity.workmanager.buildTaskInputData

object BackgroundWork {
    /** `kWidgetActionTask` (`background_tasks.dart`). */
    private const val WIDGET_ACTION_TASK = "taskillo.widget_action.task"

    /** `kSyncTask` y `kSyncUniqueName` (`sync_queue.dart`). */
    private const val SYNC_TASK = "taskillo.sync.task"
    private const val SYNC_NAME = "taskillo.sync"

    /** `kPushTokenTask` y `kPushTokenUniqueName` (`background_tasks.dart`). */
    private const val PUSH_TOKEN_TASK = "taskillo.push_token.task"
    private const val PUSH_TOKEN_NAME = "taskillo.push_token"

    private val connected
        get() = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()

    /**
     * Un aviso de cambios. Se encola detrás del ciclo en marcha: lo que llega
     * mientras corre no se pierde.
     */
    fun sync(context: Context): Operation {
        val request = OneTimeWorkRequestBuilder<BackgroundWorker>()
            .setConstraints(connected)
            .setInputData(
                buildTaskInputData(dartTask = SYNC_TASK, payload = null, uniqueName = SYNC_NAME),
            )
        // Igual que al completar: urgente solo desde Android 12.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            request.setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
        }
        return WorkManager.getInstance(context)
            .enqueueUniqueWork(SYNC_NAME, ExistingWorkPolicy.APPEND_OR_REPLACE, request.build())
    }

    /** Registrar el token nuevo de FCM; el último sustituye al anterior. */
    fun pushToken(context: Context, token: String): Operation {
        val request = OneTimeWorkRequestBuilder<BackgroundWorker>()
            .setConstraints(connected)
            .setInputData(
                buildTaskInputData(
                    dartTask = PUSH_TOKEN_TASK,
                    payload = mapOf("token" to token),
                    uniqueName = PUSH_TOKEN_NAME,
                ),
            )
        return WorkManager.getInstance(context)
            .enqueueUniqueWork(PUSH_TOKEN_NAME, ExistingWorkPolicy.REPLACE, request.build())
    }

    /** Sin restricciones: completar se escribe en local, con o sin red. */
    fun completeFromWidget(
        context: Context,
        taskId: String,
        occurrenceDate: String,
        generation: String,
    ): Operation {
        val name = TodayModel.completeWorkName(taskId, occurrenceDate)
        val request = OneTimeWorkRequestBuilder<BackgroundWorker>()
            .setInputData(
                buildTaskInputData(
                    dartTask = WIDGET_ACTION_TASK,
                    payload = TodayModel.completeInput(taskId, occurrenceDate, generation),
                    uniqueName = name,
                ),
            )
        // El plugin no da la notificación que el trabajo urgente exige antes de
        // Android 12.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            request.setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
        }
        return WorkManager.getInstance(context)
            .enqueueUniqueWork(name, ExistingWorkPolicy.KEEP, request.build())
    }
}
