// Lo que leen el widget y la notificación: la instantánea que publica Dart y las
// ocultas que apunta Kotlin (research R6 de la spec 006).
package dev.devkomp.taskillo.today

import android.content.Context
import android.os.SystemClock
import es.antonborri.home_widget.HomeWidgetPlugin
import java.time.Instant

object TodayStore {
    /** La clave de `kTodaySnapshotKey` (`today_surface.dart`). */
    private const val SNAPSHOT = "today_snapshot"

    /** Preferencias propias: `taskId|fecha` → momento en que se ocultó. */
    private const val STATE = "taskillo_today_state"

    /**
     * Momento del último completado aceptado. Fichero aparte: las ocultas se
     * podan en cuanto llega la instantánea, a veces antes de medio segundo.
     */
    private const val TAPS = "taskillo_today_taps"
    private const val LAST_TAP = "last_complete"

    fun acceptsTap(context: Context): Boolean {
        val taps = context.getSharedPreferences(TAPS, Context.MODE_PRIVATE)
        val last = if (taps.contains(LAST_TAP)) taps.getLong(LAST_TAP, 0) else null
        return TodayModel.acceptsTap(last, SystemClock.elapsedRealtime())
    }

    fun markTap(context: Context) {
        context.getSharedPreferences(TAPS, Context.MODE_PRIVATE).edit()
            .putLong(LAST_TAP, SystemClock.elapsedRealtime())
            .apply()
    }

    fun snapshot(context: Context): String? =
        HomeWidgetPlugin.getData(context).getString(SNAPSHOT, null)

    fun hidden(context: Context): Map<String, Long> =
        context.getSharedPreferences(STATE, Context.MODE_PRIVATE).all
            .mapNotNull { (key, value) -> (value as? Long)?.let { key to it } }
            .toMap()

    /** Oculta ya una ocurrencia que se está completando. */
    fun hide(context: Context, taskId: String, occurrenceDate: String) {
        context.getSharedPreferences(STATE, Context.MODE_PRIVATE).edit()
            .putLong(TodayModel.key(taskId, occurrenceDate), System.currentTimeMillis())
            .apply()
    }

    /** Olvida las ocultas que ya no lo están y devuelve lo que hay que pintar. */
    fun view(context: Context, now: Instant = Instant.now()): TodayView {
        val json = snapshot(context)
        val before = hidden(context)
        val after = TodayModel.pruneHidden(before, json, now)
        if (after.size != before.size) {
            val editor = context.getSharedPreferences(STATE, Context.MODE_PRIVATE).edit()
            (before.keys - after.keys).forEach { editor.remove(it) }
            editor.apply()
        }
        return TodayModel.view(json, after, now)
    }
}
