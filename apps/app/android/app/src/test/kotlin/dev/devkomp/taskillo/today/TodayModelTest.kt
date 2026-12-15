package dev.devkomp.taskillo.today

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

class TodayModelTest {
    private val madrid = ZoneId.of("Europe/Madrid")

    // 2026-12-14 10:00 en Madrid.
    private val now = Instant.parse("2026-12-14T09:00:00Z")

    private fun item(task: String, date: String, title: String, time: String? = null, color: String? = null) =
        """{"taskId":"$task","occurrenceDate":"$date","title":"$title",""" +
            """"startTime":${time?.let { "\"$it\"" } ?: "null"},""" +
            """"colorHex":${color?.let { "\"$it\"" } ?: "null"}}"""

    private fun snapshot(
        days: String,
        version: Int = 1,
        zone: String = "Europe/Madrid",
    ) = """{"v":$version,"state":"signedIn","generation":"g1","timezone":"$zone","generatedAt":1,"days":{$days}}"""

    private val twoDays = snapshot(
        """"2026-12-14":[${item("a", "2026-12-14", "Gimnasio", "07:30", "#22C55E")},""" +
            """${item("b", "2026-12-12", "Llamar a Rafa", "18:00")},${item("c", "2026-12-14", "Comprar pan")}],""" +
            """"2026-12-15":[]""",
    )

    private fun day(view: TodayView) = view as TodayView.Day

    @Test
    fun readsTheItemsOfTodayInOrder() {
        val view = day(TodayModel.view(twoDays, emptyMap(), now))
        assertEquals("2026-12-14", view.date.toString())
        assertEquals("g1", view.generation)
        assertEquals(madrid, view.zone)
        assertEquals(listOf("Gimnasio", "Llamar a Rafa", "Comprar pan"), view.items.map { it.title })
        assertEquals("07:30", view.items[0].startTime)
        assertEquals("#22C55E", view.items[0].colorHex)
        assertEquals("2026-12-12", view.items[1].occurrenceDate)
        assertNull(view.items[2].startTime)
        assertNull(view.items[2].colorHex)
    }

    @Test
    fun todayIsComputedInTheSnapshotZone() {
        // 23:30 UTC del 14 ya es el 15 en Madrid.
        val view = day(TodayModel.view(twoDays, emptyMap(), Instant.parse("2026-12-14T23:30:00Z")))
        assertEquals("2026-12-15", view.date.toString())
        assertTrue(view.items.isEmpty())
    }

    @Test
    fun noSnapshotAndSignedOutAskToSignIn() {
        assertEquals(TodayView.SignedOut, TodayModel.view(null, emptyMap(), now))
        assertEquals(
            TodayView.SignedOut,
            TodayModel.view("""{"v":1,"state":"signedOut","generatedAt":1,"days":{}}""", emptyMap(), now),
        )
    }

    @Test
    fun unknownVersionBadJsonBadZoneAndMissingDayAreOutdated() {
        assertEquals(TodayView.Outdated, TodayModel.view(snapshot("", version = 2), emptyMap(), now))
        assertEquals(TodayView.Outdated, TodayModel.view("{nada", emptyMap(), now))
        assertEquals(TodayView.Outdated, TodayModel.view(snapshot("", zone = "Marte/Base"), emptyMap(), now))
        // Ocho días sin renovar: hoy no está.
        assertEquals(TodayView.Outdated, TodayModel.view(twoDays, emptyMap(), Instant.parse("2026-12-22T09:00:00Z")))
    }

    @Test
    fun hiddenOccurrencesAreNotShownAndNextIsTheFirstVisible() {
        val hidden = mapOf(TodayModel.key("a", "2026-12-14") to now.toEpochMilli())
        val view = day(TodayModel.view(twoDays, hidden, now))
        assertEquals(listOf("b", "c"), view.items.map { it.taskId })
        assertEquals("b", TodayModel.next(view)?.taskId)
        assertEquals("2026-12-12", TodayModel.next(view)?.occurrenceDate)
    }

    @Test
    fun thereIsNoNextWithoutPendingItems() {
        val empty = day(TodayModel.view(snapshot(""""2026-12-14":[]"""), emptyMap(), now))
        assertNull(TodayModel.next(empty))
        assertNull(TodayModel.next(TodayView.SignedOut))
        assertNull(TodayModel.next(TodayView.Outdated))
    }

    @Test
    fun aHiddenOccurrenceIsForgottenWhenASnapshotNoLongerContainsIt() {
        val gone = TodayModel.key("z", "2026-12-14")
        val still = TodayModel.key("a", "2026-12-14")
        val hidden = mapOf(gone to now.toEpochMilli(), still to now.toEpochMilli())
        assertEquals(setOf(still), TodayModel.pruneHidden(hidden, twoDays, now).keys)
    }

    @Test
    fun aHiddenOccurrenceOfAnotherDayOfTheSnapshotIsKept() {
        val json = snapshot(""""2026-12-14":[],"2026-12-15":[${item("a", "2026-12-15", "Gimnasio")}]""")
        val hidden = mapOf(TodayModel.key("a", "2026-12-15") to now.toEpochMilli())
        assertEquals(hidden, TodayModel.pruneHidden(hidden, json, now))
    }

    @Test
    fun aHiddenOccurrenceIsForgottenAfterOneHour() {
        val key = TodayModel.key("a", "2026-12-14")
        val hour = 60 * 60 * 1000L
        val recent = mapOf(key to now.toEpochMilli() - hour + 1)
        val old = mapOf(key to now.toEpochMilli() - hour)
        assertEquals(recent, TodayModel.pruneHidden(recent, twoDays, now))
        assertTrue(TodayModel.pruneHidden(old, twoDays, now).isEmpty())
        // Con el reloj atrasado una hora o más tampoco se queda oculta para siempre.
        val future = mapOf(key to now.toEpochMilli() + hour)
        assertTrue(TodayModel.pruneHidden(future, twoDays, now).isEmpty())
    }

    @Test
    fun signedOutForgetsEveryHiddenOccurrenceAndAnUnreadableSnapshotKeepsThem() {
        val hidden = mapOf(TodayModel.key("a", "2026-12-14") to now.toEpochMilli())
        val signedOut = """{"v":1,"state":"signedOut","generatedAt":1,"days":{}}"""
        assertTrue(TodayModel.pruneHidden(hidden, signedOut, now).isEmpty())
        assertEquals(hidden, TodayModel.pruneHidden(hidden, "{nada", now))
    }

    @Test
    fun nextRefreshIsOneMinutePastTheNextMidnightOfTheZone() {
        assertEquals(
            Instant.parse("2026-12-14T23:01:00Z").toEpochMilli(),
            TodayModel.nextMidnight(now, madrid),
        )
        // Cambio de hora de primavera: la medianoche del 29 de marzo aún es UTC+1
        // y la del 30 ya es UTC+2.
        assertEquals(
            Instant.parse("2026-03-28T23:01:00Z").toEpochMilli(),
            TodayModel.nextMidnight(Instant.parse("2026-03-28T12:00:00Z"), madrid),
        )
        assertEquals(
            Instant.parse("2026-03-29T22:01:00Z").toEpochMilli(),
            TodayModel.nextMidnight(Instant.parse("2026-03-29T12:00:00Z"), madrid),
        )
    }

    // QA del bloque 6, hallazgo 1: la fila de abajo sube bajo el dedo.
    @Test
    fun aSecondTapOnACheckboxWithinHalfASecondIsRejected() {
        val last = 1_000_000L
        assertTrue(TodayModel.acceptsTap(null, last))
        assertFalse(TodayModel.acceptsTap(last, last))
        assertFalse(TodayModel.acceptsTap(last, last + 150))
        assertFalse(TodayModel.acceptsTap(last, last + 499))
        assertTrue(TodayModel.acceptsTap(last, last + 500))
        assertTrue(TodayModel.acceptsTap(last, last + 600))
    }

    @Test
    fun aClockThatWentBackDoesNotBlockTheCheckboxForever() {
        // El contador vuelve a cero al reiniciar el móvil.
        assertTrue(TodayModel.acceptsTap(1_000_000L, 5_000L))
    }

    // Contrato Dart ↔ Kotlin (contracts/widget-snapshot.md §3-4, research R6).
    @Test
    fun linksOfTheContract() {
        assertEquals(
            "taskillo://occurrence?task=a&date=2026-12-12",
            TodayModel.occurrenceUri("a", "2026-12-12"),
        )
        assertEquals("taskillo://new-task?date=2026-12-14", TodayModel.newTaskUri(LocalDate.parse("2026-12-14")))
        assertEquals("taskillo://today", TodayModel.TODAY_URI)
    }

    @Test
    fun completingEnqueuesOneWorkPerOccurrence() {
        assertEquals("widget-complete:a:2026-12-12", TodayModel.completeWorkName("a", "2026-12-12"))
        assertEquals(
            mapOf(
                "action" to "complete",
                "taskId" to "a",
                "occurrenceDate" to "2026-12-12",
                "generation" to "g1",
            ),
            TodayModel.completeInput("a", "2026-12-12", "g1"),
        )
    }

    // `PendingIntent` no compara los extras: con la misma identidad, el botón
    // de una notificación ya pintada pasaría a completar la tarea siguiente.
    @Test
    fun eachOccurrenceAndSessionHasItsOwnCompleteNextIdentity() {
        val uri = TodayModel.completeNextUri("a", "2026-12-12", "g1")
        assertEquals("taskillo://complete?task=a&date=2026-12-12&generation=g1", uri)
        assertTrue(uri != TodayModel.completeNextUri("b", "2026-12-12", "g1"))
        assertTrue(uri != TodayModel.completeNextUri("a", "2026-12-13", "g1"))
        assertTrue(uri != TodayModel.completeNextUri("a", "2026-12-12", "g2"))
    }
}
