# Verificación de la spec 010 (asistente) · T017

Fecha: 2026-12-23. Desarrollo, en Windows 11 (PC de Manuel) y sin móvil real ni dictado de Windows.

## Batería completa (resultados reales)

| Comando | Resultado |
| :--- | :--- |
| Paquete: `dart analyze`, `dart test` | Sin avisos; 1027 tests pasan |
| App: `flutter analyze` | Sin avisos |
| App: `flutter test --exclude-tags golden` | 2487 tests pasan |
| `dart run swagger_parser`, `dart run build_runner build` | Sin diferencias en git |
| `scripts/goldens.sh --check` (incluye `accesibilidad_test`) | Pasa (72 tests de accesibilidad y goldens) |
| Kotlin: `./gradlew :app:testDebugUnitTest` | Build correcto |
| APK: `flutter build apk --debug` | Generado |
| `flutter build windows --debug` | Generado (ejecutado por QA) |
| actionlint de los workflows | Pasa (ejecutado por QA) |
| API: `pnpm typecheck`, `pnpm test` (94 ficheros, 528 s), `pnpm build` | Pasan |
| `pnpm contrato`, `pnpm db:generate` | Sin diferencias; «No schema changes» |

## Escenarios del quickstart

| | Cómo se ha comprobado | Resultado |
| :--- | :--- | :--- |
| A | `assistant_screen_test` (escenario 1: «mañana de 9 a 9:30 dentista» se ve y se crea; la creación es local, sin red) y `assistant_providers_test` | Pasa. No se ha hecho a mano con el modo avión del dispositivo |
| B | `assistant_screen_test` (escenario 2: repetición, inicio y grupo) | Pasa |
| C | `assistant_providers_test` (hora pasada y solape con otra tarea; se puede crear) | Pasa |
| D | Casos de `asistente.json` («cada 2 semanas…»: aviso, sin repetición, texto en el título) | Pasa |
| E | `assistant_screen_test` (cambios a mano sobreviven al texto; «Más opciones» y cancelar) y `assistant_providers_test` | Pasa |
| F | `assistant_voice_test`, `voice_controller_test`, `voice_notice_test`, `android_speech_input_test` (aviso, denegar permiso, cancelar; nunca se escucha sin aceptar) | Pasa; con el plugin simulado, no con Android real |
| I | `router_rutas_test` (T015): `taskillo://new-task` abre el asistente con el día del enlace, con la app cerrada, con un formulario a medias (queda debajo y se conserva) y sin sesión (no hace nada) | Pasa. **Excepción:** el foco del campo (teclado) no se puede comprobar con el router completo en el banco de pruebas, ver abajo |
| J | `accesibilidad_test` (360 dp, letra al 130 %, claro y oscuro) y goldens del asistente | Pasa; sin TalkBack |

## Rendimiento del parser (SC-003)

Medido en Windows, modo perfil (`flutter run -d windows --profile -t benchmark/rendimiento_main.dart`, sección H):

| Medida | Valor |
| :--- | :--- |
| Primera llamada, 500 caracteres | **14,0 ms** |
| Primera llamada, frase corta | 1,6 ms |
| 500 caracteres, 50 llamadas | mediana 1,1 ms, máximo 1,4 ms |
| Frase corta, 50 llamadas | mediana 0,1 ms, máximo 0,3 ms |

El límite es 16 ms **en un móvil de gama media**. En régimen sobra más de un orden de magnitud, pero la primera llamada
ya ocupa 14 ms en un PC: en un móvil de gama media podría pasarse. Es lo que debe medir Manuel (T018). Si se pasa, la
solución es llamar una vez al parser con una frase de calentamiento al abrir `/asistente` (no se hace ahora: la tarea
no lo pedía y es cambiar la spec).

## Lo que no se ha podido comprobar

- Móvil real: voz con el reconocedor de Android (dictar tres frases, modo avión, salir a mitad, indicador de micrófono),
  Android 11 y 12 o posterior (servicio del sistema frente a reconocimiento local).
- Windows + H escribiendo en un campo de Flutter (si no escribe, se oculta el micrófono en Windows, research R4).
- Que el teclado se abra al llegar desde el `+` del widget. En el banco con el router completo el foco acaba en la
  pestaña de debajo al montarse; con la pantalla sola el campo sí lo toma (`assistant_screen_test`). Se probó pedir el
  foco al acabar la transición y no lo resolvía, así que se ha dejado como estaba. Si en el móvil no sale el teclado,
  es un fallo a abrir.
- TalkBack, y los cronómetros de SC-002.
- Cambio del permiso de micrófono con la actividad destruida (corrección del QA, medio): solo comprobado el mapeo.

## Pendiente para Manuel (T018)

1. Móvil real (Android 12 o posterior) y, si se puede, otro con Android 11: aceptar el aviso, dictar tres frases,
   probar en modo avión, salir a mitad y mirar que el indicador de micrófono se apaga; comprobar el texto del aviso
   sobre Android 11.
2. Con la app cerrada, pulsar el `+` del widget y «Añadir» de la notificación: ¿se abre el asistente con el teclado?
   ¿propone hoy? ¿«Más opciones» lleva al formulario con lo escrito?
3. Windows: abrir el asistente, tocar el micrófono, pulsar Windows + H y dictar en el campo. Si no escribe, avisar para
   ocultar el micrófono en Windows.
4. 30 frases propias (SC-004: al menos 24 sin corregir y ninguna pierde palabras). Las que fallen se pasan a casos de
   `packages/contrato/casos/asistente.json`.
5. TalkBack: recorrer el asistente, el micrófono y la tarjeta.
6. SC-002 con cronómetro («los lunes y jueves de 9 a 9:30 pesas en Gimnasio»: menos de 15 s escribiendo y 10 s dictando)
   y SC-003 en el móvil: ejecutar el banco en el móvil (`flutter run -d <android> --profile -t benchmark/rendimiento_main.dart`)
   y mirar las líneas `H-parser`, en especial la primera llamada.
