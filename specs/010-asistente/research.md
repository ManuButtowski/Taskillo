# Research: Asistente

## R0. Punto de partida

- `assistant_llm_opt_in` no existe en `apps/api/src` ni en la app: no se crea. No hacen falta cambios de API,
  contrato ni esquema: una tarea del asistente es un `TaskValues` normal.
- El motor solo tiene repetición diaria, semanal por días y mensual por día. «Cada 2 semanas» **no se puede
  representar**; admitirla sería cambiar esquema, contrato y los dos motores (fuera de alcance).
- El aviso de solape vive dentro de `_TaskFormScreenState._solapadas` y solo mira tareas sin repetición.

## R1. Parser

- **Decisión**: paquete Dart puro propio, `packages/task_parser`, dependencia por ruta de la app. Tokens con
  su posición en el texto original y reglas ordenadas que consumen tramos.
- **Por qué**: M09 pide paquete propio; sin Flutter los tests son rápidos y nada puede leer el reloj a
  escondidas. Los tramos permiten construir el título sin perder texto.
- **Descartado**: librerías tipo `chrono` (habría que ampliarlas para repetición, grupo y título); una gran
  expresión regular (frágil y con riesgo de coste exponencial); mover `LocalDate` al paquete (toca toda la
  app sin necesidad: las fechas cruzan como texto).
- `pnpm-workspace.yaml` incluye `packages/*`, pero ignora carpetas sin `package.json`.

## R2. Reloj y zona

El paquete recibe `today` y `nowMinutes`. La app los calcula con `todayProvider`, `clockProvider`,
`userTimeZoneProvider` y `localMinuteIn`. La zona se prueba en el cableado de la app.

## R3. Voz en Android

- **Decisión**: `speech_to_text` 7.5.0 (BSD-3, gratis; Flutter ≥ 3.44) tras una interfaz propia
  `SpeechInput`, usada solo en Android.
- Leído en su código:
  - Con `onDevice: true` usa el reconocedor del dispositivo en Android 12 o posterior si existe; si no, cae
    **sin avisar** en el del sistema. Por eso el aviso cubre siempre la posibilidad de que salga el audio.
  - Si falta el idioma, da `error_language_not_supported` o `error_language_unavailable`: se reintenta una
    vez con `onDevice: false`.
  - `locales()` puede no responder nunca si `checkRecognitionSupport` falla (Android 13 o posterior): **no
    se llama**. Se pasa el idioma: el del dispositivo si es español; si no, `es-ES`.
  - Pide Bluetooth salvo con `SpeechToText.androidNoBluetooth`: se usa esa opción.
  - El manifiesto necesita `RECORD_AUDIO` y `<queries>` con `android.speech.RecognitionService`.
- La documentación de Android dice que `SpeechRecognizer` probablemente envía el audio a servidores remotos.
- **Descartado**: canal propio en Kotlin. Daría más control, pero es más código que mantener. Es el plan B si
  el plugin no compila con el Gradle del proyecto (sin comprobar todavía; primera parte de T012).

## R4. Voz en Windows

Prueba en un proyecto aparte, fuera del repositorio (Flutter 3.50.1, este PC, 2026-12-22):

- `speech_to_text_windows` 1.0.1 **compila** y `initialize()` devuelve `true`.
- **No sirve para español**: ofrece solo `en-GB` y `en-US` (fijos en el código) e ignora el idioma pedido,
  aunque el PC tiene motor en español. Usa el motor antiguo de Windows (SAPI).
- Leído en su código: imprime en la salida estándar **el texto reconocido**, no escapa comillas en el JSON que
  envía y no activa los resultados parciales. Su README lo llama beta, no apto para producción.
- No se ha probado a dictar: `initialize()` y `locales()` ya lo descartan.
- **Decisión**: no llamarlo nunca. El micrófono enfoca el campo y enseña «Pulsa Windows + H para dictar».
  Microsoft indica que ese dictado usa Azure, necesita Internet y admite español de España.
- El plugin de Windows queda enlazado en la app como código sin usar; un test exige que `SpeechInput` no lo
  use en Windows.
- **Descartado**: simular Windows + H desde código nativo (se puede añadir si el atajo resulta incómodo).
- **Por comprobar** (T014, T018): que el dictado de Windows escriba en un campo de Flutter. Si no lo hace, el
  micrófono se oculta en Windows y se informa a Manuel.

## R5. Pantalla

- **Decisión**: ruta `/asistente` en el navegador raíz, con campo, avisos y tarjeta; ancho máximo de 560 dp.
  La tarjeta se actualiza al escribir, sin botón «Interpretar».
- **Por qué**: una ruta sirve igual para botón, widget y teclado, y conserva lo que hay debajo.
- «Más opciones» hace `push` de `/tareas/nueva` con los valores; el formulario devuelve `true` al crear, para
  que el asistente se cierre, y al cancelar se vuelve con el texto intacto.
- Botón: `FloatingActionButton.small` encima del `+`, con `heroTag: null`, en Calendario y Cuadrante.

## R6. Solape y pasado

`_solapadas` y su texto pasan a `apps/app/lib/features/tasks/task_overlap.dart`, y los usan el formulario
(sin cambios de comportamiento) y la tarjeta. En una repetición, la tarjeta mira la primera fecha.

## R7. Widget

**Entra.** `NewTaskTarget` abre `/asistente` en vez de `/tareas/nueva`. No cambian la URI ni el Kotlin. La
fecha del enlace pasa como `defaultDate`: así lo creado desde «Tareas de hoy» sigue saliendo ahí.

## R8. Rendimiento

Interpretar es síncrono y lineal. En el paquete, un test con margen amplio y otro que compara 250 y 500
caracteres con entradas adversas; los milisegundos reales, en el banco de la app en modo perfil.

## R9. Guardias (principio IX)

- El paquete no usa `DateTime.now`, `dart:io` ni `package:flutter` en `lib/`.
- La carpeta del asistente no usa `print` ni `debugPrint`, y no importa `dio` ni el cliente de la API.
- Propiedad: cada palabra de la frase está en el título o en un tramo usado.
- Propiedad: todo resultado con título pasa la validación del repositorio.
- Test `cableado:` de zona, reloj y sesión con los providers reales.
- `package:speech_to_text` se importa en un solo fichero.
