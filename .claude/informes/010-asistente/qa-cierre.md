# QA 010-asistente · cierre de la spec · 2026-12-23

**Resultado:** PASS (sin hallazgos graves ni medios; cuatro leves y lo pendiente de T018 de Manuel)

Rama `010-asistente`, Sonnet, sin tocar código. Árbol final: solo `.claude/settings.json` modificado (no es mío).

## Tests ejecutados (en serie, nunca a la vez)

| Comando | Resultado |
| :--- | :--- |
| `packages/task_parser`: `dart analyze`, `dart test` | Sin avisos; 1027 aprobados |
| `apps/app`: `flutter analyze` | Sin avisos |
| `apps/app`: `flutter test --exclude-tags golden` | 2487 aprobados, 0 fallidos |
| `dart run swagger_parser`, `dart run build_runner build` | Sin diferencias en git |
| `scripts/goldens.sh --check` (Docker/Linux; goldens + `accesibilidad_test`) | 77 aprobados y 72 aprobados |
| Kotlin `./gradlew :app:testDebugUnitTest` | BUILD SUCCESSFUL |
| `flutter build apk --debug` | Generado |
| `flutter build windows --debug` | Generado (`taskillo.exe`; no estaba en la verificación de Desarrollo) |
| API: `pnpm typecheck`, `pnpm build`, `pnpm contrato`, `pnpm db:generate` | OK; sin diferencias; «No schema changes» |
| API: `pnpm test` (Docker, postgres y mailpit en marcha) | 94 ficheros, 2076 aprobados, 1 omitido |
| actionlint (`rhysd/actionlint:latest`) | Sin salida (correcto) |

## Tabla de criterios, FR y SC

Reproducir cualquier fila de test: `cd apps/app && flutter test <fichero> --plain-name "<texto>"` (Flutter en
`C:/Users/Manuel/dev/flutter/bin`) o `cd packages/task_parser && dart test <fichero>`.

| Criterio | Evidencia | Estado |
| :--- | :--- | :--- |
| US1-1 «mañana de 9 a 9:30 dentista» → tarjeta y crear | `assistant_screen_test` escenario 1 + caso en `asistente.json`; mi lote: «correr mañana a las 7 durante 45 minutos» y «mañana de 9 a 5 trabajo» correctos | OK |
| US1-2 «los lunes y jueves… en gimnasio» | `assistant_screen_test` escenario 2; lote: «yoga los martes y jueves de 7 a 8 de la mañana en gimnasio» = semanal [2,4], inicio jueves 24, grupo | OK |
| US1-3 frase sin nada reconocible | casos categoría `nada`; lote: «comprar 2 kilos de pan» queda entera | OK |
| US1-4 sin conexión, cola de sincronización | `assistant_screen_test` («red»: queda en la cola, sin peticiones) y `assistant_providers_test` | OK (test; no probado en modo avión real) |
| US1-5 confirmar salida con texto | `assistant_screen_test` (`ConfirmarSalida`) | OK |
| US2-1 «hoy a las 9 llamar» avisa pasada | `assistant_providers_test` / `assistant_card_test`; parser: 9:00 hoy | OK |
| US2-2 solape | `assistant_providers_test`, `task_overlap` tests (T007) | OK |
| US2-3 cambio a mano sobrevive | `assistant_draft_test`, `assistant_screen_test` (E) | OK |
| US2-4 «a las 5» → 17:00 y un toque a 05:00 | casos `hora`; lote: «llamar al banco a las 3» = 15:00 con alternativa 03:00 | OK |
| US2-5 «cada 2 semanas» | casos `no-admitida` (29); lote: «cada dos semanas los lunes», «tres veces por semana», «quincenal», «cada 8 horas», «una vez al año»: todos avisan y no se convierten en semanal | OK |
| US2-6 «Más opciones» ida y vuelta | `assistant_screen_test`, `router_rutas_test` | OK |
| US3-1…4 voz Android (aviso, texto, fallos, apagado) | QA bloque 3 + regresión: `assistant_voice_test`, `voice_controller_test`, `voice_notice_test`, `android_speech_input_test`, `voice_guard_test` en la batería (todos pasan) | OK con plugin simulado |
| US3-5 Windows: foco + «Windows + H» + aviso Microsoft | `assistant_windows_voice_test` (cero llamadas al plugin) | OK (dictar de verdad: T018) |
| US4-1/2/3 widget `+` / «Añadir» | `router_rutas_test` (app cerrada, formulario a medias, sin sesión) y `widget_launch_test` | OK (foco del teclado: ver hallazgo 3) |
| FR-001 botón en Calendario y Cuadrante, sin quitar el `+` | `hero_tags_test`, `accesibilidad_test`, goldens | OK |
| FR-002 500 caracteres, sin botón intermedio | `assistant_screen_test`; `maxLength: maxAssistantText` | OK |
| FR-003 / SC-005 sin conexión | test «red» (cero peticiones) + guardia sin `dio`/cliente API | OK por test |
| FR-004 gramática con/sin tildes y mayúsculas | 425 casos + mis 80 frases («MAÑANA A LAS 9 DENTISTA», «manana», «a las nueve y diez») | OK |
| FR-005 determinismo, hoy/ahora del perfil | propiedad «mismo resultado dos veces» (`robustez_test`) y `pureza_test` | OK |
| FR-006 nada se pierde | propiedad «nada se pierde» (`robustez_test`); lote de 80: ninguna palabra perdida | OK |
| FR-007 no se inventan datos | casos; lote: «cumple de Ana el 14 de febrero» sin hora, «cita 3/3/2020» sin hora | OK |
| FR-008 repetición no admitida | ver US2-5 | OK |
| FR-009/010 editar, quitar, mandar lo manual | `assistant_card_test`, `assistant_draft_test` | OK |
| FR-011 pasada y solape | `assistant_providers_test`, `task_overlap` | OK |
| FR-012 crear solo con acción expresa, mismo repositorio, doble toque | `assistant_screen_test`, `assistant_draft_test` (propiedad: casos con título pasan `_validate`) | OK |
| FR-013 micrófono solo tras pulsar y apagado al salir/segundo plano/60 s | `voice_controller_test`, `assistant_voice_test` | OK (simulado) |
| FR-014 aviso por usuario | `voice_notice_test`, `voice_controller_test` | OK |
| FR-015 dispositivo primero, un reintento | `android_speech_input_test` | OK (simulado) |
| FR-016 sin audio ni frase en disco, red o registros | ver Privacidad | OK |
| FR-017 widget y notificación | ver US4 | OK |
| FR-018 lector, teclado, 360 dp a 130 %, claro/oscuro | `accesibilidad_test` (72) y goldens del asistente (voz escuchando, fallo, Windows) | OK (TalkBack: T018) |
| SC-001 casos ≥150 al 100 % | 425 casos, 1027 tests del paquete verdes | OK |
| SC-002 cronómetro | no medible aquí | Pendiente T018 |
| SC-003 16 ms | 14,0 ms la primera llamada de 500 caracteres en este PC, mediana 1,1 ms (verificación de Desarrollo, modo perfil) | Pendiente móvil (T018), ver hallazgo 2 |
| SC-004 30 frases de Manuel | mis 80 frases propias: ninguna mal entendida sin aviso (detalle abajo) | Pendiente T018 |
| SC-006 ningún fallo de voz borra texto | `assistant_voice_test` («texto intacto tras cada error») | OK (simulado) |

## Parser en profundidad (80 frases nuevas, hoy = martes 2026-12-22, 10:00)

Ejecutadas con un script temporal fuera del repositorio. Cubren erratas y falta de tildes, números en letras, «y media /
y cuarto / menos cuarto / y diez», fechas con mes y año, «dentro de», «pasado mañana», «la semana que viene», listas de días,
`lunes a viernes`, fines de semana, mensual, «hasta», «desde», alarmas, grupos con espacios («clase de inglés», «la oficina»),
`#grupo`, fechas inexistentes (31 de abril, 0 de enero, 32 de enero, 9:70, hora 25), 29 de febrero, noche/medianoche, texto
en mayúsculas y espacios irregulares. Resultado: ninguna se entiende mal en silencio y ninguna pierde una palabra; las
no admitidas avisan (`unsupported_recurrence`) y las fechas imposibles quedan en el título con `nonexistent_date`.
Solo dos cosas cosméticas (hallazgo 4). Ejemplos relevantes: «tomar pastilla a diario a las ocho de la mañana avisame 5
minutos antes» = diaria 08:00 desde mañana, alarma 5; «mañana a las 12 de la noche pelicula» = 24/12 00:00; «ejercicio
martes de 6:30 a 7:15» = martes 29, 18:30 con alternativa 06:30 y `ambiguous_hour`; «recuerdame el dia 30 de cada mes
pagar» = mensual [30] con `alarm_needs_time`.

## Privacidad

- `git diff main --stat -- apps/api packages/contrato/openapi.json apps/app/lib/data`: **sin cambios**. Fuera de `apps/app`,
  `packages/task_parser`, specs, informes y docs, solo cambian `.github/workflows/ci.yml`, `CLAUDE.md`,
  `docs/especificacion.md`, `packages/contrato/casos/` (README y `asistente.json`) y el manifiesto de Android
  (`RECORD_AUDIO` y `<queries>`; sin Bluetooth, vigilado por `photo_permissions_test`).
- `grep` de `lib/features/assistant`: sin `print`, `debugPrint`, `dio`, `http`, `SharedPreferences` ni ficheros. Lo único que
  persiste es la aceptación del aviso de voz por usuario (`assistant_voice_notice:<userId>`); la frase vive en el estado
  de Riverpod. El parser no importa `dart:io` ni Flutter (`pureza_test`).
- Cero peticiones de red: probado con el test «red» de `assistant_screen_test` (cola de sincronización, sin cliente HTTP)
  y la guardia de código; **no** he hecho captura de tráfico real con la app de Windows en ejecución (ver «No comprobado»).
- Único camino de salida: el reconocedor del sistema Android, explicado en el aviso previo. En Windows el plugin no se toca.

## Guardias (mutaciones temporales, todas revertidas con `git checkout`)

| Mutación | Test que la detecta |
| :--- | :--- |
| `print(t)` en `assistant_screen.dart` | `assistant_screen_test` «guardia: lib/features/assistant no usa print…» falla |
| `DateTime.now` en `task_parser/lib/src/text.dart` | `pureza_test` falla |
| `heroTag: 'x'` en `assistant_button.dart` | `hero_tags_test` falla |
| `router.push('/tareas/nueva')` en vez de `/asistente` en `widget_launch.dart` | `router_rutas_test` y `widget_launch_test` fallan |
| Quitar `weekday_mismatch` en `dates.dart` | `dart test` del paquete falla (casos compartidos) |

Además, el QA del bloque 3 ya había mutado seis guardias de voz. `router_rutas_test` cubre `/asistente` (con y sin extra de
día), `hero_tags_test` el botón, `kotlin_contract_test` sigue verde (Kotlin no cambia) y los goldens cubren Calendario,
Cuadrante, asistente (compacto y amplio) y voz.

## Documentación

`CLAUDE.md` (sección Asistente, comandos del paquete y banco), `docs/especificacion.md` (M06 widget, M09 voz y LLM
«decidido: otra spec»), `specs/README.md` (010 implementada, T018 pendiente), `packages/task_parser/README.md` y
`packages/contrato/casos/README.md` coinciden con el código (425 casos > «más de 400»; 150 mínimo; el aviso de Android 11
y el reinicio por permiso sin responder están reflejados). Sin secretos.

## Hallazgos

1. **[leve]** `verificacion.md` omite `flutter build windows --debug` y actionlint de la batería. Los ejecuté: ambos pasan.
2. **[leve, recomendación]** SC-003: la primera llamada con 500 caracteres midió 14 ms en este PC; en un móvil de gama media
   puede pasar de 16 ms. Solo afecta a esa primera llamada y con texto largo (frase corta: 1,6 ms; régimen: 1,1 ms mediana),
   así que no es bloqueante. Recomiendo llamar una vez a `parseTask` con una frase de calentamiento al abrir `/asistente`
   (p. ej. tras el primer fotograma) solo si Manuel mide más de 16 ms en el móvil (`flutter run -d <android> --profile -t
   benchmark/rendimiento_main.dart`, líneas `H-parser`). Ahora no cambiar nada.
3. **[leve, riesgo]** El foco del teclado al llegar desde el `+` del widget no está probado con el router completo (el foco
   acaba en la pestaña de debajo en el banco; con la pantalla sola sí lo toma). El campo usa `autofocus: true`, que en un
   `push` real suele funcionar, y el peor caso es tocar el campo (no se pierde nada ni bloquea). Si en el móvil no sale el
   teclado, la solución fiable es pedir el foco con `_foco.requestFocus()` desde `addPostFrameCallback` al acabar la
   animación de la ruta (`ModalRoute.of(context)!.animation` en estado `completed`); añadir en ese caso un test con
   `ir(app, tester, ...)` que compruebe `FocusScope`.
4. **[leve]** Dos títulos poco naturales, sin pérdida de palabras: «hoy mismo enviar correo» → «Mismo enviar correo» y
   «aviso con alarma 15 minutos antes reunion…» → «Aviso reunion». Cosmético; pasarlos a casos si Manuel los quiere
   distintos.

Ningún hallazgo repetido: los de los bloques 1 y 3 (hallazgo medio del plugin ocupado y texto del aviso en Android 11) ya
están corregidos (commits `2183701` y `2e7c092`) y las filas de `reglas-de-errores.md` de la 010 tienen guardia comprobada.

## No comprobado (riesgo que queda)

- No arranqué la app de Windows en modo debug a mano ni capturé tráfico: lo cubren los tests de integración con repositorio
  real y los guardias de código; la cola de sincronización se comprueba en test, no contra un servidor.
- Móvil real: voz con reconocedor de Android, Android 11 y 12 o posterior, permiso denegado de forma permanente, modo avión,
  indicador de micrófono, retorno del permiso con la actividad destruida (corrección solo comprobada por mapeo).
- Windows + H en un campo de Flutter (si no escribe, ocultar el micrófono en Windows, research R4).
- TalkBack, cronómetros de SC-002, SC-003 en móvil y SC-004 con 30 frases de Manuel.

## Pendiente para Manuel (T018) y riesgo

1. Android 12+ y, si se puede, 11: aceptar el aviso, dictar tres frases, modo avión, salir a mitad y mirar que el indicador
   se apaga. Riesgo medio: es lo único que ningún test puede garantizar.
2. `+` del widget y «Añadir» de la notificación con la app cerrada: teclado, hoy por defecto, «Más opciones». Riesgo bajo.
3. Windows + H (riesgo bajo: el plan B está documentado).
4. 30 frases propias (SC-004); lo que falle pasa a `asistente.json`.
5. TalkBack; SC-002 con cronómetro; SC-003 con el banco en el móvil (ver hallazgo 2).
