// Lo que el widget y la notificación saben de la instantánea que publica Dart
// (contracts/widget-snapshot.md §1, research R6, R10 y R15 de la spec 006).
// Sin Android: se prueba con JUnit.
package dev.devkomp.taskillo.today

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.abs

/** Una ocurrencia pendiente. */
data class TodayItem(
    val taskId: String,
    /** Fecha **original** (la clave del completado); puede no ser la del día. */
    val occurrenceDate: String,
    val title: String,
    /** `HH:MM`, o `null` sin hora. */
    val startTime: String?,
    /** `#RRGGBB` del grupo, o `null` sin grupo. */
    val colorHex: String?,
)

/** Lo que hay que pintar. */
sealed class TodayView {
    object SignedOut : TodayView()

    /** La instantánea no se entiende o ya no llega hasta hoy. */
    object Outdated : TodayView()

    data class Day(
        val date: LocalDate,
        val items: List<TodayItem>,
        val generation: String,
        val zone: ZoneId,
    ) : TodayView()
}

object TodayModel {
    private const val VERSION = 1

    /** Si el completado falla, la tarea reaparece pasado este tiempo. */
    private const val HIDDEN_MILLIS = 60 * 60 * 1000L

    private const val TAP_GUARD_MILLIS = 500L

    /**
     * Si un toque en la casilla vale: al completar, la fila de abajo sube bajo
     * el dedo y un doble toque la completaría también. [lastAccepted] y [now]
     * son milisegundos del mismo reloj; una marca posterior a [now] (móvil
     * reiniciado, reloj atrasado) no bloquea.
     */
    fun acceptsTap(lastAccepted: Long?, now: Long): Boolean =
        lastAccepted == null || abs(now - lastAccepted) >= TAP_GUARD_MILLIS

    fun key(taskId: String, occurrenceDate: String) = "$taskId|$occurrenceDate"

    /** Los enlaces que abren la app (contracts/widget-snapshot.md §4). */
    const val TODAY_URI = "taskillo://today"

    fun occurrenceUri(taskId: String, occurrenceDate: String) =
        "taskillo://occurrence?task=$taskId&date=$occurrenceDate"

    fun newTaskUri(date: LocalDate) = "taskillo://new-task?date=$date"

    /**
     * Identidad del intent de `Completar siguiente`: `PendingIntent` no compara
     * los extras, así que sin ella el botón de una notificación ya pintada
     * pasaría a completar la tarea siguiente.
     */
    fun completeNextUri(taskId: String, occurrenceDate: String, generation: String) =
        "taskillo://complete?task=$taskId&date=$occurrenceDate&generation=$generation"

    /** Un trabajo por ocurrencia: repetir el toque no encola otro. */
    fun completeWorkName(taskId: String, occurrenceDate: String) =
        "widget-complete:$taskId:$occurrenceDate"

    /** Datos de `taskillo.widget_action.task` (contracts/widget-snapshot.md §3). */
    fun completeInput(taskId: String, occurrenceDate: String, generation: String) = mapOf(
        "action" to "complete",
        "taskId" to taskId,
        "occurrenceDate" to occurrenceDate,
        "generation" to generation,
    )

    /**
     * El día de hoy en la zona de la instantánea, sin las ocurrencias [hidden].
     * Sin instantánea (nunca se publicó) es como no tener sesión.
     */
    fun view(json: String?, hidden: Map<String, Long>, now: Instant): TodayView {
        if (json == null) return TodayView.SignedOut
        return try {
            val root = JSONObject(json)
            if (root.getInt("v") != VERSION) return TodayView.Outdated
            if (root.getString("state") != "signedIn") return TodayView.SignedOut
            val zone = ZoneId.of(root.getString("timezone"))
            val today = now.atZone(zone).toLocalDate()
            val items = root.getJSONObject("days").optJSONArray(today.toString())
                ?: return TodayView.Outdated
            TodayView.Day(
                date = today,
                items = items(items).filterNot { key(it.taskId, it.occurrenceDate) in hidden },
                generation = root.getString("generation"),
                zone = zone,
            )
        } catch (e: JSONException) {
            TodayView.Outdated
        } catch (e: DateTimeException) {
            TodayView.Outdated
        }
    }

    /** La que completa `Completar siguiente`: la primera que se ve. */
    fun next(view: TodayView): TodayItem? = (view as? TodayView.Day)?.items?.firstOrNull()

    /**
     * Las ocultas que lo siguen estando tras llegar [json]: se olvidan las que
     * la instantánea ya no trae, las de hace una hora o más y, sin sesión,
     * todas. Si no se entiende la instantánea, no dice nada de ellas.
     */
    fun pruneHidden(hidden: Map<String, Long>, json: String?, now: Instant): Map<String, Long> {
        if (hidden.isEmpty()) return hidden
        val recent = hidden.filterValues { abs(now.toEpochMilli() - it) < HIDDEN_MILLIS }
        if (json == null) return emptyMap()
        return try {
            val root = JSONObject(json)
            if (root.getInt("v") != VERSION) return recent
            if (root.getString("state") != "signedIn") return emptyMap()
            val days = root.getJSONObject("days")
            val present = mutableSetOf<String>()
            for (day in days.keys()) {
                items(days.getJSONArray(day)).mapTo(present) { key(it.taskId, it.occurrenceDate) }
            }
            recent.filterKeys { it in present }
        } catch (e: JSONException) {
            recent
        }
    }

    /** Las 00:01 del día siguiente en [zone], en milisegundos. */
    fun nextMidnight(now: Instant, zone: ZoneId): Long =
        now.atZone(zone).toLocalDate().plusDays(1).atTime(0, 1)
            .atZone(zone).toInstant().toEpochMilli()

    private fun items(array: JSONArray): List<TodayItem> =
        List(array.length()) { i ->
            val o = array.getJSONObject(i)
            TodayItem(
                taskId = o.getString("taskId"),
                occurrenceDate = o.getString("occurrenceDate"),
                title = o.getString("title"),
                startTime = o.stringOrNull("startTime"),
                colorHex = o.stringOrNull("colorHex"),
            )
        }

    private fun JSONObject.stringOrNull(name: String): String? =
        if (isNull(name)) null else getString(name)
}
