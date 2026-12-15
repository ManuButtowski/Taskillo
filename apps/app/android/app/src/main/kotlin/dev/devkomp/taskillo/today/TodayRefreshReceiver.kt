// Repinta sin Dart al cambiar de día, de hora o de zona, al arrancar el móvil y
// al actualizar la app (research R10 de la spec 006).
package dev.devkomp.taskillo.today

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class TodayRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_NEW_DAY,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            -> TodayRefresh.all(context)
        }
    }

    companion object {
        const val ACTION_NEW_DAY = "dev.devkomp.taskillo.today.NEW_DAY"
    }
}
