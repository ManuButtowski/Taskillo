package dev.devkomp.taskillo.today

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.Instant
import java.time.LocalDate

/**
 * Los nombres que Dart y Kotlin escriben por su lado, leídos de
 * `packages/contrato/widget/widget.json` (T009 de la pasada de pulido tras la 006).
 * El directorio de trabajo de los tests unitarios es el módulo `app`.
 */
class TodayContractTest {
    private val contract = JSONObject(File("../../../../packages/contrato/widget/widget.json").readText())
    private val snapshot = contract.getJSONObject("snapshot")
    private val action = contract.getJSONObject("accionCompletar")
    private val links = contract.getJSONObject("enlaces")

    private fun strings(array: JSONArray) = List(array.length()) { array.getString(it) }

    @Test
    fun theSnapshotOfTheContractIsReadEndToEnd() {
        // Una instantánea con TODOS los campos del contrato; cada uno con un valor reconocible.
        val item = JSONObject()
        for (key in strings(snapshot.getJSONArray("ocurrencia"))) {
            item.put(key, if (key == "startTime" || key == "colorHex") JSONObject.NULL else "valor-$key")
        }
        val root = JSONObject()
        for (key in strings(snapshot.getJSONArray("raiz"))) {
            root.put(
                key,
                when (key) {
                    "v" -> snapshot.getInt("version")
                    "state" -> snapshot.getJSONObject("estados").getString("conSesion")
                    "timezone" -> "Europe/Madrid"
                    "generatedAt" -> 1
                    "days" -> JSONObject().put("2026-12-14", JSONArray().put(item))
                    else -> "valor-$key"
                },
            )
        }
        val view = TodayModel.view(root.toString(), emptyMap(), Instant.parse("2026-12-14T09:00:00Z"))
        val day = view as TodayView.Day
        assertEquals("valor-generation", day.generation)
        val read = day.items.single()
        assertEquals("valor-taskId", read.taskId)
        assertEquals("valor-occurrenceDate", read.occurrenceDate)
        assertEquals("valor-title", read.title)
    }

    @Test
    fun theSignedOutStateOfTheContractIsRecognised() {
        val root = JSONObject()
        for (key in strings(snapshot.getJSONArray("raizSinSesion"))) {
            root.put(
                key,
                when (key) {
                    "v" -> snapshot.getInt("version")
                    "state" -> snapshot.getJSONObject("estados").getString("sinSesion")
                    "generatedAt" -> 1
                    else -> JSONObject()
                },
            )
        }
        assertEquals(TodayView.SignedOut, TodayModel.view(root.toString(), emptyMap(), Instant.now()))
    }

    @Test
    fun theCompleteActionDataUseTheContractKeys() {
        val data = TodayModel.completeInput("T", "2026-12-12", "g1")
        assertEquals(strings(action.getJSONArray("claves")).toSet(), data.keys)
        assertEquals(action.getString("accion"), data[action.getString("claveAccion")])
    }

    private fun fill(template: String) = template
        .replace("{taskId}", "T")
        .replace("{occurrenceDate}", "2026-12-12")
        .replace("{date}", "2026-12-14")
        .replace("{generation}", "g1")

    @Test
    fun theLinksAreTheOnesOfTheContract() {
        assertEquals(links.getString("hoy"), TodayModel.TODAY_URI)
        assertEquals(fill(links.getString("ocurrencia")), TodayModel.occurrenceUri("T", "2026-12-12"))
        assertEquals(fill(links.getString("tareaNueva")), TodayModel.newTaskUri(LocalDate.parse("2026-12-14")))
        assertEquals(
            fill(links.getString("completarSiguiente")),
            TodayModel.completeNextUri("T", "2026-12-12", "g1"),
        )
    }

    @Test
    fun theContractVersionIsTheOneKotlinReads() {
        val stale = JSONObject().put("v", snapshot.getInt("version") + 1).put("state", "signedIn")
        assertTrue(TodayModel.view(stale.toString(), emptyMap(), Instant.now()) is TodayView.Outdated)
    }
}
