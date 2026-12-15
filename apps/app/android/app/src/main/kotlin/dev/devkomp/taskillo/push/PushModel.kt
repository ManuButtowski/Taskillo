// Qué hacer con un aviso de FCM (research R13 de la spec 006). Puro, con JUnit.
package dev.devkomp.taskillo.push

object PushModel {
    /** Canal propio entre `MainActivity` y el aislado principal. */
    const val CHANNEL = "taskillo/push"
    const val GET_TOKEN = "getToken"
    const val SYNC_REQUESTED = "syncRequested"

    /** El aviso solo dice "hay cambios": no lleva datos de la cuenta (FR-009). */
    private const val SYNC_TYPE = "sync"

    enum class Route { IGNORE, APP, BACKGROUND }

    fun route(data: Map<String, String>, inForeground: Boolean): Route = when {
        data["type"] != SYNC_TYPE -> Route.IGNORE
        inForeground -> Route.APP
        else -> Route.BACKGROUND
    }
}
