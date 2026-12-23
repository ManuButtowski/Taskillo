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

## Decisiones de la T005 (Desarrollo, 2026-12-22)

Detalle y ejemplos en `contracts/gramatica.md`; cada una tiene su caso en `asistente.json`.

| Decisión | Por qué |
| :--- | :--- |
| «El primer lunes de cada mes»: sin repetición, aviso, fecha el próximo lunes, texto intacto | Encargo del coordinador; no se inventa otra regla |
| La noche de 12 a 5 corre la regla un día («los viernes a las 12 de la noche» = sábados 00:00); mensual 28 a 30, no admitida | Es lo que ya hace una fecha suelta; el día después del 28, 29 o 30 cambia con el mes y el motor no lo sabe repetir |
| «El último día de cada mes» = mensual [31] | Es justo lo que significa el 31 en el motor |
| «Cada mes el lunes» y «a finales de cada mes»: no admitidas | Si no, saldrían en silencio como «cada mes el 28» o el día de hoy |
| «Cada noche», «cada mañana»: diaria | «Cada mañana» salía como la fecha de mañana |
| Con una fecha inexistente no se aplica la hora | La hora exige fecha y habría que inventarla |
| «Del 3 al 5 de marzo»: fecha el 3 y texto intacto | Antes salía el 5; la tarea no tiene fecha de fin |
| Corregido el caso «pagar el 1 y el 15 de cada mes»: propone 2027-01-01 | G4 pide la primera fecha si se dice el día del mes; el caso no la llevaba |

## Decisiones de la T006 (Desarrollo, 2026-12-22)

| Decisión | Por qué |
| :--- | :--- |
| «Recuérdame comprar pan» y «apunta comprar pan»: título sin la orden y frase original en las notas | Encargo del coordinador. Cambia G7.5 y los casos «apunta comprar pan» y «nueva tarea comprar pan», que dejaban la orden en el título |
| Si se reconoce algo más («recuérdame mañana comprar pan»), la orden se quita sin notas | Ya lo fijaba su caso; la orden sin hora se avisa con `alarm_needs_time` |
| Título de más de 200: recortado ya limpio, y la frase original en las notas | Encargo del coordinador |
| Tildes NFD: se componen al entrar con una tabla propia (letras del español y parecidas) | Dart no trae NFC y el paquete no lleva dependencias. Se hace antes de calcular posiciones, así que el 1:1 se mantiene. Otras marcas se dejan |
| «Antes del viernes»: fecha el viernes y texto entero en el título | «Entregar antes» no se entiende |
| Con «recuérdame» y «avísame 10 minutos antes» valen los 10 minutos | Es el dato concreto; el «recuérdame» del principio es la orden |

## Decisiones de las correcciones tras el QA del bloque 1 (Desarrollo, 2026-12-22)

Cada una tiene su caso en `asistente.json` y su texto en `contracts/gramatica.md`. Ninguna cambia lo decidido por Manuel
(«cada 2 semanas» sigue sin representarse, «a las 5» = 17:00 con aviso, «el próximo viernes» = el primero después de hoy).

| Decisión | Por qué |
| :--- | :--- |
| Lista de días sin comas («lunes miércoles y viernes») = repetición con todos | Antes salía [3, 5] y «lunes» quedaba en el título sin avisar |
| Meses abreviados (ene a dic, sep, sept, set), con o sin punto; «el 3 marzo» solo con «el» o «día» delante | «El 3 de sept» daba el 3 de enero. Sin «el», «un mar de dudas» sería una fecha |
| «Dentro de N meses»: mismo día; si no existe, el último del mes | Era una de las frases que se quedaban en el título sin decir nada |
| Minutos dichos aparte («9 y 30», «9 y treinta», «9h 30», «veintiuna treinta», «9 horas 30 minutos») son la hora | Salía 09:00 y «y 30» en el título (o 30 minutos de duración). Si «y N» es otra cosa («y 10 de enero», «y 20 personas»), la hora queda sin ellos |
| `5pm` y `5:30pm` valen sin «a las» | La franja basta para saber que es una hora |
| «La cuota de cada mes» = «cada mes» (mensual desde hoy); «finales de cada mes» y «la primera semana de cada mes» siguen sin admitirse | El aviso falso movía la tarjeta a «no admitida» aunque «cada mes» sí lo está |
| «Semanal», «semanalmente», «mensual», «mensualmente» y «una vez a la semana/al mes/al día» se entienden; «dos veces al día», «tres veces por semana», «una vez al año» avisan de repetición no admitida | Nada se ignora sin avisar (hallazgo 6). «Diario» no se entiende: también es un sustantivo |
| La regla de las horas de noche **no cambia**: es la general («hoy si aún no ha pasado») medida con el reloj de esa hora. «Esta noche a la 1» con ahora 00:30 es hoy; «a las 12», mañana | El comportamiento era coherente; lo que faltaba era escribirlo (G2) y fijarlo con casos |
| `apunta que` y `añade que` quitan también el «que»; `recuérdame que mañana…` ya no deja «Que» | Era el mismo fallo para las tres órdenes |
| «Comprar pan, mañana, y leche» = «Comprar pan y leche» | La coma que sobra iba pegada al fragmento quitado (G7.2) |
| Sin entender y sin aviso, por ahora: «mañana 25 de diciembre cena» (gana la primera fecha), «a las 9 menos 5», «el mes que viene», «el próximo año», «a medio día», «28.12.2026» | Frases poco naturales o con otro significado; quedan en el título sin perderse |

## Decisiones del bloque 3, voz (Desarrollo, 2026-12-22)

| Decisión | Por qué |
| :--- | :--- |
| `speech_to_text` 7.5.0 confirmado: BSD-3 (también sus dos paquetes auxiliares), compila en Android y Windows y no añade permisos. La app suma solo `RECORD_AUDIO` y la consulta de `RecognitionService` | Primera parte de la T012 |
| La aceptación del aviso se retira en Perfil, «Voz del asistente», que solo sale si se ha aceptado | Encargo del coordinador («revocable en ajustes»). El plan descartaba una pantalla de ajustes: es una sección, no una pantalla |
| Parar (otro toque) y los 60 s conservan lo entendido; cancelar y el segundo plano lo descartan y dejan lo escrito antes. Un fallo conserva las dos cosas | Nunca se pierde lo escrito, y a los 60 s borrar un minuto de dictado sería perder lo dicho |
| Fase nueva `finishing`: micrófono apagado, falta el resultado (5 s como mucho) | El plugin avisa de que deja de escuchar antes de dar el error o el resultado |
| **Límite conocido:** en un móvil en español sin reconocedor propio (o con Android 11 o anterior), el plugin no pasa al servicio del sistema la preferencia «sin conexión» | Es un fallo de su código (`setupRecognizerIntent` no mira `onDevice` si el idioma no cambia). El aviso cubre siempre que el audio pueda ir a Google. Corregirlo exigiría el plan B (canal propio) |
| Windows: tocar el micrófono enfoca el campo y enseña el aviso, que se queda visible; en Linux y macOS no hay micrófono | El recordatorio de adónde va la voz tiene que verse mientras se dicta |

Probado en el emulador (Android 16, en inglés, sin audio, con un arranque temporal que no se ha subido): sin aceptar no pide
permiso; denegado una y dos veces, mensaje y texto intacto; concedido, el reconocedor del móvil no tenía español, se reintentó
una vez con el servicio de Google y su fallo se dijo; HOME y Atrás a mitad, micrófono cerrado; modo avión, mensaje de red. Falta
dictar de verdad (T018) y que Windows + H escriba en el campo.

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

## Decisiones de cierre (2026-12-23)

| Fecha | Decisión | Por qué | Modelo |
| :--- | :--- | :--- | :--- |
| 2026-12-23 | Calentar el parser tras el primer fotograma de `/asistente` solo si Manuel mide más de 16 ms en la primera llamada en móvil (SC-003) | No añadir código sin una medida que lo pida | Sonnet |
| 2026-12-23 | Si el teclado no sale desde el `+` del widget, el camino fiable es `requestFocus` en `addPostFrameCallback` al completarse la animación de la ruta | El foco pedido antes de que acabe la transición se pierde | Sonnet |
| 2026-12-23 | Residuo aceptado: los títulos «hoy mismo enviar correo» y «aviso con alarma 15 minutos antes…» | Cosméticos; no pierden palabras ni datos | Sonnet |
| 2026-12-23 | Cierre con condiciones: T018 abierta (de Manuel) | Necesita móvil real, voz y TalkBack | Sonnet |
