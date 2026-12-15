// Los toques en las filas del widget (research R6 y R7 de la spec 006). Una
// lista de widget solo admite una plantilla de `PendingIntent`, así que las dos
// acciones llegan aquí: completar no abre la app; el título sí.
package dev.devkomp.taskillo.today

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import dev.devkomp.taskillo.MainActivity
import es.antonborri.home_widget.HomeWidgetLaunchIntent

class TodayActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val taskId = intent.getStringExtra(EXTRA_TASK) ?: return
        val date = intent.getStringExtra(EXTRA_DATE) ?: return
        when (intent.getStringExtra(EXTRA_VERB)) {
            VERB_OPEN -> open(context, taskId, date)
            VERB_COMPLETE -> {
                val generation = intent.getStringExtra(EXTRA_GENERATION) ?: return
                complete(context, taskId, date, generation)
            }
        }
    }

    /** Desaparece al momento; Dart lo escribe después (SC-001). */
    private fun complete(context: Context, taskId: String, date: String, generation: String) {
        if (!TodayStore.acceptsTap(context)) return
        TodayStore.hide(context, taskId, date)
        TodayRefresh.all(context)
        // El margen cuenta desde que la lista se mueve.
        TodayStore.markTap(context)
        // El proceso no se suelta hasta que WorkManager ha guardado el trabajo.
        val pending = goAsync()
        BackgroundWork.completeFromWidget(context, taskId, date, generation)
            .result
            .addListener(
                {
                    // Un segundo toque en cola llega justo ahora, por lento que
                    // haya sido arrancar el proceso.
                    TodayStore.markTap(context)
                    pending.finish()
                },
                { it.run() },
            )
    }

    private fun open(context: Context, taskId: String, date: String) {
        context.startActivity(
            Intent(context, MainActivity::class.java)
                .setAction(HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION)
                .setData(Uri.parse(TodayModel.occurrenceUri(taskId, date)))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        )
    }

    companion object {
        private const val EXTRA_VERB = "verb"
        private const val EXTRA_TASK = "taskId"
        private const val EXTRA_DATE = "occurrenceDate"
        private const val EXTRA_GENERATION = "generation"
        private const val VERB_COMPLETE = "complete"
        private const val VERB_OPEN = "open"

        fun completeExtras(intent: Intent, item: TodayItem, generation: String): Intent =
            intent
                .putExtra(EXTRA_VERB, VERB_COMPLETE)
                .putExtra(EXTRA_TASK, item.taskId)
                .putExtra(EXTRA_DATE, item.occurrenceDate)
                .putExtra(EXTRA_GENERATION, generation)

        fun openExtras(intent: Intent, item: TodayItem): Intent =
            intent
                .putExtra(EXTRA_VERB, VERB_OPEN)
                .putExtra(EXTRA_TASK, item.taskId)
                .putExtra(EXTRA_DATE, item.occurrenceDate)

        /** Mutable para que cada fila ponga sus datos; el destino es explícito. */
        fun listTemplate(context: Context): PendingIntent {
            val mutable =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            return PendingIntent.getBroadcast(
                context,
                0,
                Intent(context, TodayActionReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or mutable,
            )
        }
    }
}
