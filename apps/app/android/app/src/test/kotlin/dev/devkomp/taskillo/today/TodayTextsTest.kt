package dev.devkomp.taskillo.today

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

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

    private fun dayWith(vararg items: Pair<String?, String>) = TodayView.Day(
        date = LocalDate.parse("2026-12-14"),
        items = items.mapIndexed { i, (time, title) ->
            TodayItem("t$i", "2026-12-14", title, time, null)
        },
        generation = "g1",
        zone = ZoneId.of("Europe/Madrid"),
    )

    @Test
    fun notificationListsTheDayInOrder() {
        val content =
            TodayTexts.notification(dayWith("09:30" to "Gimnasio", null to "Comprar pan"))!!
        assertEquals("2 pendientes", content.text)
        assertEquals(listOf("09:30  Gimnasio", "Comprar pan"), content.lines)
        assertNull(content.summary)
    }

    @Test
    fun notificationHasSixLinesAndSummarisesTheRest() {
        val items = Array<Pair<String?, String>>(9) { null to "Tarea ${it + 1}" }
        val content = TodayTexts.notification(dayWith(*items))!!
        assertEquals("9 pendientes", content.text)
        assertEquals((1..6).map { "Tarea $it" }, content.lines)
        assertEquals("y 3 más", content.summary)
    }

    @Test
    fun notificationWithNothingPending() {
        val content = TodayTexts.notification(dayWith())!!
        assertEquals("Nada pendiente hoy", content.text)
        assertEquals(emptyList<String>(), content.lines)
        assertNull(content.summary)
    }

    @Test
    fun outdatedNotificationShowsNoTasksAndSignedOutHasNone() {
        val content = TodayTexts.notification(TodayView.Outdated)!!
        assertEquals("Abre Taskillo para actualizar", content.text)
        assertEquals(emptyList<String>(), content.lines)
        assertNull(TodayTexts.notification(TodayView.SignedOut))
    }
}
