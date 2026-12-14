// Textos y plurales del widget y la notificación (research R9 y R16 de la spec
// 006). Sin Android: se prueba con JUnit. La app solo está en español.
package dev.devkomp.taskillo.today

import java.time.LocalDate

object TodayTexts {
    private val weekdays = listOf("lun", "mar", "mié", "jue", "vie", "sáb", "dom")
    private val months =
        listOf("ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sept", "oct", "nov", "dic")

    /** `lun 14 dic`, para la cabecera. */
    fun shortDate(date: LocalDate): String =
        "${weekdays[date.dayOfWeek.value - 1]} ${date.dayOfMonth} ${months[date.monthValue - 1]}"

    fun pending(count: Int): String = when (count) {
        0 -> "Nada pendiente hoy"
        1 -> "1 pendiente"
        else -> "$count pendientes"
    }

    /** Línea de la notificación desplegada. */
    fun line(startTime: String?, title: String): String =
        if (startTime == null) title else "$startTime  $title"

    /** `y N más` si no caben [count] en [shown] líneas. */
    fun more(count: Int, shown: Int): String? =
        if (count > shown) "y ${count - shown} más" else null

    /** El texto del widget cuando no hay lista que enseñar. */
    fun message(view: TodayView): String = when (view) {
        TodayView.SignedOut -> "Inicia sesión en Taskillo"
        TodayView.Outdated -> "Abre Taskillo para actualizar"
        is TodayView.Day -> pending(view.items.size)
    }

    fun complete(title: String) = "Completar $title"
}
