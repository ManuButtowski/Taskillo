package dev.devkomp.taskillo.today

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.LocalDate

class TodayTextsTest {
    @Test
    fun shortDateInSpanish() {
        assertEquals("lun 14 dic", TodayTexts.shortDate(LocalDate.parse("2026-12-14")))
        assertEquals("dom 1 mar", TodayTexts.shortDate(LocalDate.parse("2026-03-01")))
        assertEquals("mié 30 sept", TodayTexts.shortDate(LocalDate.parse("2026-09-30")))
    }

    @Test
    fun pendingCountWithPlurals() {
        assertEquals("Nada pendiente hoy", TodayTexts.pending(0))
        assertEquals("1 pendiente", TodayTexts.pending(1))
        assertEquals("3 pendientes", TodayTexts.pending(3))
    }

    @Test
    fun notificationLineHasTheTimeOnlyWhenThereIsOne() {
        assertEquals("09:30  Gimnasio", TodayTexts.line("09:30", "Gimnasio"))
        assertEquals("Comprar pan", TodayTexts.line(null, "Comprar pan"))
    }

    @Test
    fun summaryOfTheLinesThatDoNotFit() {
        assertNull(TodayTexts.more(6, shown = 6))
        assertNull(TodayTexts.more(2, shown = 6))
        assertEquals("y 1 más", TodayTexts.more(7, shown = 6))
        assertEquals("y 4 más", TodayTexts.more(10, shown = 6))
    }

    @Test
    fun messageOfEachStateWithoutList() {
        assertEquals("Inicia sesión en Taskillo", TodayTexts.message(TodayView.SignedOut))
        assertEquals("Abre Taskillo para actualizar", TodayTexts.message(TodayView.Outdated))
    }

    @Test
    fun completeDescriptionNamesTheTask() {
        assertEquals("Completar Gimnasio", TodayTexts.complete("Gimnasio"))
    }
}
