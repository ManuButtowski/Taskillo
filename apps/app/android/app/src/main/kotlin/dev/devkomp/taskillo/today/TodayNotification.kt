// La notificación fija "Tareas de hoy" (research R9 de la spec 006). Se pinta en
// cada repintado si el usuario la activó en Perfil y hay sesión.
package dev.devkomp.taskillo.today

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import dev.devkomp.taskillo.R
import es.antonborri.home_widget.HomeWidgetPlugin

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
        manager.notify(TAG, ID, build(context, manager, content))
    }

    private fun build(
        context: Context,
        manager: NotificationManager,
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
        return builder.build()
    }
}
