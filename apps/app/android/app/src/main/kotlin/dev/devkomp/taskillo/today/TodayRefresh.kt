// Repinta todo lo que enseña las tareas de hoy y programa el cambio de día
// (research R10 de la spec 006). Se llama aunque no haya ningún widget.
package dev.devkomp.taskillo.today

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import dev.devkomp.taskillo.MainActivity
import dev.devkomp.taskillo.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import java.time.Instant
import java.time.LocalDate

object TodayRefresh {
    fun all(context: Context) {
        val now = Instant.now()
        val view = TodayStore.view(context, now)
        paintWidgets(context, view)
        TodayNotification.update(context, view)
        scheduleMidnight(context, view, now)
    }

    private fun paintWidgets(context: Context, view: TodayView) {
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, TodayWidgetProvider::class.java))
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.today_widget)
            val date = when (view) {
                is TodayView.Day -> view.date
                TodayView.Outdated -> LocalDate.now()
                TodayView.SignedOut -> null
            }
            views.setTextViewText(R.id.today_date, date?.let(TodayTexts::shortDate).orEmpty())
            val width = manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
            val narrow = TodayLayoutRules.isNarrow(width)
            views.setTextViewTextSize(
                R.id.today_date,
                TypedValue.COMPLEX_UNIT_SP,
                if (narrow) TodayLayoutRules.NARROW_DATE_SP else 14f,
            )

            val list = view is TodayView.Day && view.items.isNotEmpty()
            views.setViewVisibility(R.id.today_list, if (list) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.today_message, if (list) View.GONE else View.VISIBLE)
            views.setTextViewText(R.id.today_message, TodayTexts.message(view))
            views.setOnClickPendingIntent(
                R.id.today_message,
                HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse(TodayModel.TODAY_URI),
                ),
            )
            views.setViewVisibility(
                R.id.today_add,
                if (view is TodayView.Day) View.VISIBLE else View.INVISIBLE,
            )
            if (view is TodayView.Day) {
                views.setOnClickPendingIntent(
                    R.id.today_add,
                    HomeWidgetLaunchIntent.getActivity(
                        context,
                        MainActivity::class.java,
                        Uri.parse(TodayModel.newTaskUri(view.date)),
                    ),
                )
            }
            views.setPendingIntentTemplate(
                R.id.today_list,
                TodayActionReceiver.listTemplate(context),
            )

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // Con las filas dentro, `updateAppWidget` termina antes de volver.
                // Con `RemoteViewsService`, desde Android 15 el sistema lo aplaza a
                // otro hilo hasta que el servicio conteste (20 s como mucho): si el
                // móvil congela la app antes, el widget se queda con lo de antes
                // aunque la notificación ya esté al día.
                val day = view as? TodayView.Day
                views.setRemoteAdapter(
                    R.id.today_list,
                    TodayRows.collection(
                        context,
                        day?.items.orEmpty(),
                        day?.generation.orEmpty(),
                        narrow,
                    ),
                )
                manager.updateAppWidget(id, views)
            } else {
                paintWithService(context, manager, id, views)
            }
        }
    }

    @Suppress("DEPRECATION") // Es lo que hay hasta Android 11.
    private fun paintWithService(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        views: RemoteViews,
    ) {
        val adapter = Intent(context, TodayListService::class.java)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        adapter.data = Uri.parse(adapter.toUri(Intent.URI_INTENT_SCHEME))
        views.setRemoteAdapter(R.id.today_list, adapter)
        manager.updateAppWidget(id, views)
        manager.notifyAppWidgetViewDataChanged(id, R.id.today_list)
    }

    /** Sin sesión o sin un día que enseñar no hay nada que cambiar de día. */
    private fun scheduleMidnight(context: Context, view: TodayView, now: Instant) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, TodayRefreshReceiver::class.java)
                .setAction(TodayRefreshReceiver.ACTION_NEW_DAY),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (view !is TodayView.Day) {
            alarms.cancel(intent)
            return
        }
        // Inexacta: no necesita el permiso de alarmas exactas. Con ventana, porque
        // sin ella puede llegar una hora tarde; 10 min es lo mínimo que respeta
        // Android 12.
        alarms.setWindow(
            AlarmManager.RTC,
            TodayModel.nextMidnight(now, view.zone),
            10 * 60 * 1000L,
            intent,
        )
    }
}
