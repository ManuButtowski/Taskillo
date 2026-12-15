package dev.devkomp.taskillo.today

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TodayLayoutRulesTest {
    @Test
    fun theDefaultSizeIsNotNarrow() {
        // 4x3 (`targetCellWidth` 4, `minWidth` 250 dp): la fila no cambia.
        assertFalse(TodayLayoutRules.isNarrow(250))
        assertFalse(TodayLayoutRules.isNarrow(TodayLayoutRules.NARROW_BELOW_DP))
    }

    @Test
    fun aTwoCellWideWidgetIsNarrow() {
        // 2x2 mide unos 172 dp en el emulador de referencia; los lanzadores dan 110-180.
        assertTrue(TodayLayoutRules.isNarrow(172))
        assertTrue(TodayLayoutRules.isNarrow(110))
        assertTrue(TodayLayoutRules.isNarrow(TodayLayoutRules.NARROW_BELOW_DP - 1))
    }

    @Test
    fun anUnknownWidthKeepsTheNormalRow() {
        // El sistema devuelve 0 cuando aún no ha medido el widget.
        assertFalse(TodayLayoutRules.isNarrow(0))
    }

    @Test
    fun theNarrowRowXmlMatchesTheRules() {
        // El directorio de trabajo de los tests unitarios es el módulo `app`.
        val xml = java.io.File("src/main/res/layout/today_row_narrow.xml").readText()
        assertTrue(xml.contains("android:maxLines=\"${TodayLayoutRules.NARROW_TITLE_LINES}\""))
        // Las mismas vistas que la fila normal: el código las rellena por id.
        val normal = java.io.File("src/main/res/layout/today_row.xml").readText()
        val id = Regex("@\\+id/(\\w+)")
        assertEquals(id.findAll(normal).map { it.groupValues[1] }.toSet(),
            id.findAll(xml).map { it.groupValues[1] }.toSet())
    }
}
