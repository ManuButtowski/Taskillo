# Tasks: Asistente por texto y voz

**Input**: `specs/010-asistente/` (spec.md, plan.md, research.md, data-model.md, contracts/, quickstart.md)

**Formato**: `- [ ] Txxx [P?] [USn?] [OPUS?] Descripción con ruta`. Una tarea, sus tests y un commit.

- `[OPUS]` = requiere Opus. `[MANUEL]` = necesita a Manuel. Bloque `[QA]` = QA lo revisa al acabarlo.
- `[P]` = independiente de las demás (no se lanzan agentes en paralelo: plan Pro).
- `contracts/gramatica.md` manda. Si una regla resulta imposible o contradictoria, se para y se consulta al
  Director; no se cambia el caso para que pase.
- **Sin cambios** en `apps/api`, `packages/contrato/openapi.json`, el esquema ni la base local. Si parece que
  hacen falta, se para.
- Un caso de frase nuevo se añade solo en `packages/contrato/casos/asistente.json`.
- Cada pantalla nueva o cambiada: test de widget, caso en `apps/app/test/features/accesibilidad_test.dart` y
  goldens regenerados en Linux (`scripts/goldens.sh`).
- Los guardias nuevos se anotan en `.claude/informes/reglas-de-errores.md`.

US1 = escribir y crear · US2 = corregir y avisos · US3 = voz · US4 = widget.

## Bloque 1 `[QA]` — Parser (fundacional, US1)

- [x] T001 Paquete `packages/task_parser` (`contracts/parser-y-casos.md`; research R1): `pubspec.yaml` (`publish_to: none`, SDK como la app, solo `test` y `lints` en desarrollo), `analysis_options.yaml`, `lib/task_parser.dart` con los tipos de `data-model.md` "ParsedTask" y un `parseTask` que devuelve la frase como título; dependencia por ruta en `apps/app/pubspec.yaml`. En `.github/workflows/ci.yml`, job `app`: `dart pub get`, `dart analyze` y `dart test` del paquete. Guardia en `packages/task_parser/test/pureza_test.dart`: `lib/` sin `DateTime.now`, `dart:io` ni `package:flutter`. Comprobar que `pnpm install` y `scripts/linux-test.sh` siguen funcionando.
- [x] T002 Casos compartidos `packages/contrato/casos/asistente.json` (formato de `contracts/parser-y-casos.md`): al menos 150, con 8 o más por categoría, todas las filas y ejemplos de `contracts/gramatica.md` y los casos límite de `spec.md`; `esperado` escrito a mano desde la gramática. Sección en `packages/contrato/casos/README.md`. Test de forma en `packages/task_parser/test/casos_forma_test.dart` (categorías, mínimos, campos conocidos, fechas reales, día de la semana del inicio coherente). El test que ejecuta los casos, `casos_test.dart`, compara solo una lista de campos activos (vacía al principio) que las tareas siguientes van ampliando.
- [x] T003 Tokens, números, horas, tramos y duración (G0, G2, G3) en `packages/task_parser/lib/src/`: normalización con posiciones del texto original, números en letras, franjas, tramos, hora relativa y `ambiguous_hour` con `ParsedTask.alternativeStartMinute`. Activa los campos `hora`, `horaAlternativa` y `duracion`. Tests unitarios de cada forma y de los límites (1440, inicio igual al fin, 23:59, medianoche). `ParsedTask.startMinute` y `ParsedTask.durationMinutes` según `data-model.md`.
- [x] T004 Fechas (G1) en `packages/task_parser/lib/src/`: relativas, día del mes, mes con nombre, numéricas, días de la semana, `nonexistent_date` y `weekday_mismatch`. El campo `fecha` se activa en T005, cuando se combina con la hora. Tests de fin de mes, 29 de febrero, fin de año y los siete días de la semana como «hoy». `ParsedTask.date` según `data-model.md`.
- [x] T005 [OPUS] Repetición y composición (G4 y la última regla de G2) en `packages/task_parser/lib/src/`: días, tramos de días, mensual, inicio y fin, no admitidas, y resolución conjunta de fecha, hora y repetición (hora ya pasada, noche que pasa al día siguiente). Activa los campos `fecha`, `repeticion` y `avisos` (salvo `alarm_needs_time`). Test de propiedad: el inicio cumple la regla y no es anterior a hoy. `ParsedTask.recurrence` según `data-model.md`.
- [x] T006 Grupo, alarma, título y robustez (G5, G6, G7) en `packages/task_parser/lib/src/`. Con esto se comparan todos los campos de todos los casos y se quita la lista de campos activos. Propiedades con semilla fija: nunca lanza; cada palabra está en el título, en las notas o en un tramo usado; mismo resultado dos veces. Rendimiento (research R8): crecimiento lineal con entradas adversas. `ParsedTask.title`, `ParsedTask.notes`, `ParsedTask.groupId` y `ParsedTask.alarmOffsetMinutes` según `data-model.md`.

## Bloque 2 — Pantalla y tarjeta (US1, US2)

- [x] T007 [P] [US2] Extraer el solape a `apps/app/lib/features/tasks/task_overlap.dart` (research R6) desde `task_form.dart`, sin cambiar el formulario, y que `TaskFormScreen` devuelva `true` al crear. Tests propios del módulo (cruce de medianoche, marcas, borrado pendiente, repetición por su primera fecha); los de `task_form_test.dart` siguen en verde sin tocarlos.
- [x] T008 [US1] Borrador (`data-model.md` "AssistantDraft"; research R2) en `apps/app/lib/features/assistant/assistant_draft.dart` y `assistant_providers.dart`: `parsed` + `defaultDate` + `overrides`, `toTaskValues`, `isPast` y `overlaps` con descarte de resultados viejos. Tests: coherencia al quitar campos, cambio a mano que sobrevive al texto, grupo borrado con el borrador abierto, cambio de día a medianoche, y propiedad: todos los casos de `asistente.json` con título pasan `_validate` del repositorio (vía `create`). `cableado:` zona, reloj y grupos con los providers reales.
- [x] T009 [US1] Pantalla `/asistente` (research R5) en `assistant_screen.dart` y `assistant_card.dart`: campo de 500 caracteres con foco, ejemplos cuando está vacío, tarjeta en vivo con lo entendido, atajos «Hoy» y «Mañana» si no hay fecha, «Crear tarea» (Intro también; un solo alta con doble toque), `ConfirmarSalida` con texto y mensaje «Tarea creada». Ruta en `apps/app/lib/core/router.dart` y su caso en `router_rutas_test.dart`. Tests de los escenarios de US1, incluida la cola de sincronización tras crear y ninguna petición de red del asistente. Guardia: `lib/features/assistant/` sin `print`, `debugPrint`, `dio` ni cliente de la API.
- [x] T010 [US2] Edición y avisos en `assistant_card.dart`: cambiar o quitar título, fecha, hora, duración, grupo, repetición y alarma (estas dos se cambian con «Más opciones» y se quitan en la tarjeta), alternativa de `ambiguous_hour` con un toque, textos de todos los avisos, pasada y solape anunciados al lector de pantalla, y «Más opciones» con ida y vuelta. Tests de los seis escenarios de US2.
- [x] T011 [US1] Botón del asistente en `assistant_button.dart`: pequeño, encima del `+`, en `calendar_screen.dart` y `day_screen.dart`, con `heroTag: null`, etiqueta «Asistente», icono en `AppIcons` y hueco inferior de las listas ajustado para no tapar la última fila. Casos en `hero_tags_test.dart` y `accesibilidad_test.dart` (pantalla vacía, tarjeta llena con todos los avisos y título largo). Golden nuevo `asistente_golden_test.dart` en compacto y amplio, claro y oscuro, y goldens de Calendario y Cuadrante regenerados.

## Bloque 3 `[QA]` — Voz (US3)

- [x] T012 [US3] [OPUS] Voz en Android (research R3; `data-model.md` "Estado de la voz"). Primero, `speech_to_text` en `pubspec.yaml` y comprobar que compilan `flutter build apk --debug` y `flutter build windows`; si falla, se para. Después `apps/app/lib/features/assistant/speech/`: interfaz `SpeechInput`, implementación de Android (sin Bluetooth, sin `locales()`, `debugLogging` apagado, preferir el dispositivo y un solo reintento con el servicio del sistema si falta el idioma, 60 s) y aviso del primer uso por usuario (`voice_notice.dart`). `RECORD_AUDIO` y `<queries>` en el manifiesto. Tests con un `SpeechInput` falso y con la plataforma del plugin simulada: nunca escucha sin aceptar (tampoco tras cambiar de usuario); permiso denegado; cada error con su texto; reintento único. Guardias: `package:speech_to_text` en un solo fichero y nunca activo en Windows.
- [x] T013 [US3] Micrófono en `assistant_screen.dart`: estados visibles y anunciados, texto parcial en el campo, resultado añadido a lo ya escrito, parar con otro toque, recordatorio «La voz la reconoce Android y puede pasar por Google» y apagado al salir, en segundo plano y a los 60 s. Tests de los escenarios 1 a 4 de US3 (texto intacto tras cada error, resultado tardío tras salir). Accesibilidad y golden escuchando y con error.
- [x] T014 [US3] Micrófono en Windows (research R4): enfoca el campo y enseña «Pulsa Windows + H para dictar. El dictado de Windows envía la voz a Microsoft y necesita Internet». Test de widget con plataforma Windows. Comprobar en este PC que Windows + H abre el dictado con el foco en el campo; dictar de verdad es de T018. **Pendiente, pasa a T018:** en este PC nunca se ha aceptado el reconocimiento de voz en línea de Windows, y eso solo lo puede aceptar Manuel; si el dictado no escribe en el campo, se oculta el micrófono en Windows (research R4).

## Bloque 4 — Widget, documentación y verificación (US4)

- [x] T015 [US4] `NewTaskTarget` abre `/asistente` con `defaultDate` en `apps/app/lib/features/today_widget/widget_launch.dart` (research R7), sin tocar Kotlin ni la URI. Actualizar `widget_launch_test.dart` y `router_rutas_test.dart` (app cerrada, formulario a medias, sin sesión) y la fila `new-task` de `specs/006-widget-y-notificacion/contracts/widget-snapshot.md`. Tests de los tres escenarios de US4.
- [x] T016 Documentación: sección "Asistente (spec 010)" en `CLAUDE.md` (paquete, casos, voz y sus límites, comandos), `dart test` del paquete en "Comandos" y banco del parser en `apps/app/benchmark/rendimiento_main.dart`.
- [x] T017 Verificación de Desarrollo: `quickstart.md` A a F, I y J en Windows y emulador de Android, batería completa, `scripts/goldens.sh --check` y banco en modo perfil (SC-003). Resultado en `.claude/informes/010-asistente/verificacion.md`, con lo que no se haya podido probar.
- [ ] T018 [MANUEL] Manuel: `quickstart.md` G (móvil real), H (dictado de Windows), K (30 frases, SC-004), SC-002 con cronómetro y TalkBack. No bloquea lo demás; las frases que fallen se convierten en casos. Pasos en `.claude/informes/010-asistente/verificacion.md` («Pendiente para Manuel»), más el foco del teclado desde el `+` del widget.

## Dependencias y orden

- Bloques 1 → 2 → 3 → 4.
- T001 → T002 → T003 → T004 → T005 → T006.
- T008 necesita T006 y T007; T009 → T010 → T011.
- T012 → T013 → T014; T015 necesita T009; T017 necesita todo lo anterior; T018 tras T017.
- **`[OPUS]`**: T005 (recurrencias) y T012 (privacidad del audio). **`[QA]`**: bloques 1 y 3; el resto, en el
  cierre. **`[MANUEL]`**: T018.
- Fundacional: T001 a T006 · US1: T008, T009, T011 · US2: T007, T010 · US3: T012 a T014 · US4: T015.

## Estrategia

- **MVP**: bloques 1 y 2: asistente por texto, sin conexión, en PC y móvil.
- La voz es aparte: si T012 falla con el plugin, el asistente sigue siendo entregable.
- Si Manuel cambia un valor por defecto de `decisiones.md`, el Director ajusta gramática, casos y tarea.
