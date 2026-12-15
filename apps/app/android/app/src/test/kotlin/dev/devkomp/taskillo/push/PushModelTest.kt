package dev.devkomp.taskillo.push

import dev.devkomp.taskillo.push.PushModel.Route
import org.junit.Assert.assertEquals
import org.junit.Test

class PushModelTest {
    @Test
    fun `un aviso de cambios con la app delante lo atiende la app`() {
        assertEquals(Route.APP, PushModel.route(mapOf("type" to "sync"), inForeground = true))
    }

    @Test
    fun `un aviso de cambios sin la app delante va a segundo plano`() {
        assertEquals(Route.BACKGROUND, PushModel.route(mapOf("type" to "sync"), inForeground = false))
    }

    @Test
    fun `cualquier otro mensaje se ignora`() {
        for (data in listOf(emptyMap(), mapOf("type" to "otro"), mapOf("sync" to "type"))) {
            for (delante in listOf(true, false)) {
                assertEquals(Route.IGNORE, PushModel.route(data, delante))
            }
        }
    }
}
