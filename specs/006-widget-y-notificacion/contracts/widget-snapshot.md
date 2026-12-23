# Contrato Dart ↔ Kotlin · instantánea, acciones y canales

Es el contrato entre las dos mitades de la app en Android. Dart escribe, Kotlin lee. Si cambia el
formato, sube `v` y se cambian las dos mitades en la misma tarea.

## 1. Instantánea `today_snapshot`

Guardada con `HomeWidget.saveWidgetData<String>('today_snapshot', json)` y seguida de
`HomeWidget.updateWidget(qualifiedAndroidName: 'dev.devkomp.taskillo.today.TodayWidgetProvider')`.

```json
{
  "v": 1,
  "state": "signedIn",
  "generation": "8b6c1f0e-…",
  "timezone": "Europe/Madrid",
  "generatedAt": 1765708800000,
  "days": {
    "2026-12-14": [
      { "taskId": "0193…", "occurrenceDate": "2026-12-14", "title": "Gimnasio", "startTime": "07:30", "colorHex": "#22C55E" },
      { "taskId": "0193…", "occurrenceDate": "2026-12-12", "title": "Llamar a Rafa", "startTime": "18:00", "colorHex": null },
      { "taskId": "0193…", "occurrenceDate": "2026-12-14", "title": "Comprar pan", "startTime": null, "colorHex": "#3B82F6" }
    ],
    "2026-12-15": []
  }
}
```

| Campo | Regla |
| :--- | :--- |
| `v` | `1`. Kotlin ignora (y pinta "Abre Taskillo para actualizar") una versión que no conoce |
| `state` | `signedIn` o `signedOut`. Con `signedOut`: `days` es `{}`, sin `generation` ni `timezone` |
| `generation` | `sync_state.generation`; viaja en cada acción y Dart descarta la que no coincida |
| `timezone` | IANA; Kotlin calcula hoy con ella (research R2) |
| `generatedAt` | ms; solo informativo y para depurar |
| `days` | 7 claves `YYYY-MM-DD` (hoy + 6 en `timezone`), **todas presentes** aunque estén vacías |
| `taskId` | id de la tarea |
| `occurrenceDate` | fecha **original** de la ocurrencia (clave del completado); puede no ser la del día si se movió |
| `title` | título tal cual (Kotlin lo recorta con elipsis al pintar) |
| `startTime` | `HH:MM` efectiva (tras `MOVE`) o `null` |
| `colorHex` | `#RRGGBB` del grupo, `null` sin grupo (Kotlin usa el neutro) |

Orden y filtro de cada día: research R3. Los grupos con `isVisibleInWidget = false` no aparecen
(sus tareas no entran: FR-007 y US5-1).

## 2. Ajuste `notification_enabled`

`HomeWidget.saveWidgetData<bool>('notification_enabled', bool)` y `updateWidget`. Ausente = `false`.

## 3. Acciones (Kotlin → Dart, por `workmanager`)

| Tarea | Datos de entrada (`inputData`) | Qué hace Dart |
| :--- | :--- | :--- |
| `taskillo.widget_action.task` | `action: "complete"`, `taskId`, `occurrenceDate`, `generation` | research R6, punto 3 |
| `taskillo.sync.task` | ninguno | un ciclo de sincronización, reconciliar alarmas y publicar |
| `taskillo.push_token.task` | `token` | `PUT /me/push-token` si hay sesión |

Kotlin construye los datos con `dev.fluttercommunity.workmanager.buildTaskInputData(...)` y la clase
`dev.fluttercommunity.workmanager.BackgroundWorker`. Nombres únicos y políticas: research R8.

## 4. Enlaces (Kotlin → Dart, al abrir la app)

| URI | Abre |
| :--- | :--- |
| `taskillo://today` | `/` (Calendario, hoy) |
| `taskillo://occurrence?task=<taskId>&date=<occurrenceDate>` | `/` con ese día elegido y el detalle de esa ocurrencia |
| `taskillo://new-task?date=<YYYY-MM-DD>` | `/asistente` con esa fecha por defecto (spec 010, R7); el formulario `/tareas/nueva` queda en «Más opciones» |

Llegan por `HomeWidget.initiallyLaunchedFromHomeWidget()` (arranque) y `HomeWidget.widgetClicked`
(app viva). Cualquier otra URI, o sin sesión, se ignora.

## 5. Canal `taskillo/push` (solo `MainActivity`, aislado principal)

| Método | Sentido | Resultado |
| :--- | :--- | :--- |
| `getToken` | Dart → Kotlin | `String?` (`null` si Firebase no está configurado o no hay servicios de Google) |
| `syncRequested` | Kotlin → Dart | sin argumentos; la app llama a `requestSync()` |

## 6. Puerto `taskillo.db_changed` (`IsolateNameServer`)

Lo registra el aislado principal. Un aislado de fondo que escribió en la base le envía `null` al
terminar; el principal llama a `db.markTablesUpdated(db.allTables)` (research R5).
