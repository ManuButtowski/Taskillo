// Cuándo el widget usa la fila estrecha (hora encima del título, título en dos
// líneas) y la fecha pequeña. Sin Android: se prueba con JUnit.
package dev.devkomp.taskillo.today

object TodayLayoutRules {
    /** Por debajo de este ancho (dp) el título de una fila no cabe en una línea con la hora al lado. */
    const val NARROW_BELOW_DP = 200

    /** Líneas del título en la fila estrecha (`today_row_narrow.xml`). */
    const val NARROW_TITLE_LINES = 2

    /** Tamaño (sp) de la fecha de la cabecera en un widget estrecho. */
    const val NARROW_DATE_SP = 12f

    /** [widthDp] 0 es "todavía sin medir": se usa la fila normal. */
    fun isNarrow(widthDp: Int): Boolean = widthDp in 1 until NARROW_BELOW_DP
}
