# Decisiones técnicas · 010-asistente

Planificación del 2026-12-22. Detalle en `specs/010-asistente/research.md` (R0 a R9).

| Fecha | Decisión | Por qué | Modelo |
| :--- | :--- | :--- | :--- |
| 2026-12-22 | Parser local + voz, sin LLM (Manuel) | El texto no sale hacia un tercero y no se depende de capas gratuitas | Opus |
| 2026-12-22 | Sin cambios de API, contrato ni esquema; `assistant_llm_opt_in` no existe y no se crea | Principio VI; queda para la spec del LLM (R0) | Opus |
| 2026-12-22 | Parser en `packages/task_parser`, Dart puro, con hoy y ahora como parámetros | Tests deterministas y rápidos (R1, R2) | Opus |
| 2026-12-22 | Casos en `packages/contrato/casos/asistente.json` | Sirven para medir el LLM si llega su spec | Opus |
| 2026-12-22 | Solo sale del título lo que acaba en un campo | Nunca perder lo dicho | Opus |
| 2026-12-22 | Android: `speech_to_text` 7.5.0 tras `SpeechInput`, prefiriendo el reconocimiento en el dispositivo | Gratis y mantenido; el plugin cae sin avisar en el servicio del sistema, así que el aviso cubre siempre a Google (R3) | Opus |
| 2026-12-22 | Windows: no se usa el plugin; se indica Windows + H | Probado: compila, pero solo ofrece inglés; además escribe en la salida lo reconocido (R4) | Opus |
| 2026-12-22 | El `+` del widget y «Añadir» abren el asistente, con hoy por defecto | M06 lo pide «cuando exista»; no toca Kotlin (R7) | Opus |
| 2026-12-22 | Ruta `/asistente` y tarjeta en vivo, sin botón «Interpretar» | Menos toques; sirve a botón, widget y teclado (R5) | Opus |

## Dudas para Manuel

Se implementa el valor por defecto salvo que diga otra cosa.

| # | Duda | Por defecto | Conviene saberlo antes de |
| :--- | :--- | :--- | :--- |
| 1 | «Cada 2 semanas» no existe en Taskillo (haría falta otra spec con esquema y motores) | Avisar y proponer solo la primera fecha, sin repetición | T002 |
| 2 | Voz en Android cuando no hay reconocimiento local en español | Usar el servicio del sistema (puede ser Google), tras aceptar el aviso. Alternativa: solo local, y sin voz en muchos móviles | T012 |
| 3 | Micrófono en Windows | Recordar Windows + H (envía la voz a Microsoft). Alternativa: no mostrar micrófono en el PC | T014 |
| 4 | El `+` del widget cambia de formulario a asistente | Sí; el formulario queda a un toque, en «Más opciones» | T015 |
| 5 | «A las 5» sin más | 17:00 (de 1 a 6, tarde), con un toque para cambiar a 05:00 | T002 |
| 6 | «El próximo viernes» | El primer viernes después de hoy, igual que «el viernes» | T002 |
| 7 | Frase sin fecha desde Calendario o Cuadrante | Sin fecha, con atajos «Hoy» y «Mañana» (el `+` sí usa el día visto) | T009 |

## Comprobaciones de la planificación

- Descargado de pub.dev para la prueba, fuera del repositorio: `speech_to_text` 7.5.0,
  `speech_to_text_windows` 1.0.1 y sus dependencias. Quedan en la caché de pub de este PC; la app no ha
  cambiado.
- Sin comprobar: que el plugin compile con el Gradle del proyecto (T012), que Windows + H escriba en un campo
  de Flutter (T014 y T018) y la calidad del reconocimiento real (T018).
