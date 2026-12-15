// Encola desde Kotlin las tareas Dart de `workmanager` (research R8 de la spec
// 006). La entrada la construye el propio plugin: si cambia su formato, esto no
// compila.
package dev.devkomp.taskillo.today

import android.content.Context
import android.os.Build
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.Operation
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager
import dev.fluttercommunity.workmanager.BackgroundWorker
import dev.fluttercommunity.workmanager.buildTaskInputData

object BackgroundWork {
    /** `kWidgetActionTask` (`background_tasks.dart`). */
    private const val WIDGET_ACTION_TASK = "taskillo.widget_action.task"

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
