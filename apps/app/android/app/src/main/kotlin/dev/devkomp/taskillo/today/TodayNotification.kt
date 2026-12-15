// La notificación fija "Tareas de hoy" (research R9 de la spec 006). Se pinta en
// cada repintado si el usuario la activó en Perfil y hay sesión.
package dev.devkomp.taskillo.today

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import dev.devkomp.taskillo.MainActivity
import dev.devkomp.taskillo.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import java.time.LocalDate

object TodayNotification {
    /** La clave de `kNotificationEnabledKey` (`today_surface.dart`). */
    private const val ENABLED = "notification_enabled"

    private const val CHANNEL = "today"

    /** Con etiqueta no choca con los ids de las alarmas, que no llevan. */
    private const val TAG = "taskillo_today"
    private const val ID = 1

    fun update(context: Context, view: TodayView) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val content = TodayTexts.notification(view)
        val enabled = HomeWidgetPlugin.getData(context).getBoolean(ENABLED, false)
        if (!enabled || content == null) {
            manager.cancel(TAG, ID)
            return
        }
        // Sin el permiso de notificaciones el sistema la descarta sin más.
        manager.notify(TAG, ID, build(context, manager, view, content))
    }

    private fun build(
        context: Context,
        manager: NotificationManager,
        view: TodayView,
        content: TodayNotificationContent,
    ): Notification {
        val title = context.getString(R.string.today_widget_name)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // La importancia baja la deja sin sonido ni vibración.
            val channel = NotificationChannel(CHANNEL, title, NotificationManager.IMPORTANCE_LOW)
                .apply { lockscreenVisibility = Notification.VISIBILITY_SECRET }
            manager.createNotificationChannel(channel)
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION") // Sin canales antes de Android 8.
            Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
        }
        builder
            .setSmallIcon(R.drawable.ic_stat_notificacion)
            .setContentTitle(title)
            .setContentText(content.text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            // Ni los títulos ni el número en la pantalla de bloqueo (FR-006).
            .setVisibility(Notification.VISIBILITY_SECRET)
        if (content.lines.isNotEmpty()) {
            val style = Notification.InboxStyle()
            content.lines.forEach { style.addLine(it) }
            content.summary?.let { style.setSummaryText(it) }
            builder.setStyle(style)
        }
        addActions(context, builder, view)
        return builder.build()
    }

    private fun addActions(context: Context, builder: Notification.Builder, view: TodayView) {
        builder.setContentIntent(open(context, TodayModel.TODAY_URI))
        // La que es la primera ahora, al pintar, y no la que lo sea al tocar.
        val next = TodayModel.next(view)
        if (next != null && view is TodayView.Day) {
            builder.addAction(
                action(TodayTexts.COMPLETE_NEXT, completeNext(context, next, view.generation)),
            )
        }
        val date = (view as? TodayView.Day)?.date ?: LocalDate.now()
        builder.addAction(action(TodayTexts.ADD, open(context, TodayModel.newTaskUri(date))))
    }

    private fun action(title: String, intent: PendingIntent): Notification.Action =
        Notification.Action.Builder(null as Icon?, title, intent).build()

    private fun open(context: Context, uri: String): PendingIntent =
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(uri))

    /** Al mismo receptor que la casilla del widget: mismo margen de doble toque. */
    private fun completeNext(context: Context, item: TodayItem, generation: String): PendingIntent {
        val intent = Intent(context, TodayActionReceiver::class.java).setData(
            Uri.parse(TodayModel.completeNextUri(item.taskId, item.occurrenceDate, generation)),
        )
        return PendingIntent.getBroadcast(
            context,
            0,
            TodayActionReceiver.completeExtras(intent, item, generation),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
