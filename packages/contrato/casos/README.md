# Casos compartidos

`ocurrencias.json` es la especificación ejecutable del motor de ocurrencias
(`specs/003-tareas-recurrencias-alarmas/data-model.md`, "Motor de ocurrencias" y "Casos
compartidos"). Lo leen **los dos lados**:

- API: `apps/api/test/occurrences/` (Vitest), contra `apps/api/src/occurrences/engine.ts`.
- App: `apps/app/test/domain/occurrences_engine_test.dart` (`flutter test`), contra
  `apps/app/lib/domain/occurrences/engine.dart`.

Un caso nuevo se añade **solo aquí**, nunca duplicado en los tests de un lado. Cada caso lleva
su `categoria` (1 a 8, las de `data-model.md`), el `modo` (`belongs` o `touches`), el `rango`
inclusive, las entradas vivas (`tareas`, `excepciones`, `completados`) y el `esperado` completo
en el orden fijado (fecha, hora con las "sin hora" al final, `taskId`, `occurrenceDate`). Las
horas son de reloj: el motor no conoce zonas horarias.

`uuidV5` son vectores de los ids deterministas de excepciones y completados (`ids.ts` e
`ids.dart`), generados con `apps/api/src/sync/ids.ts`.

`apps/api/test/occurrences/casos.test.ts` comprueba la forma del fichero y la coherencia de
cada `esperado` (fin, rango, orden), pero no sustituye a la revisión a mano.

## `copas.json` (spec 007)

Reparto de copas y día de copas (`specs/007-gamificacion/research.md`, R1 y R2;
`contracts/casos-compartidos.md`). Cada caso lleva su `categoria` (`tope`, `desmarcar`, `revivir`,
`empate`, `medianoche`, `cambio-hora`, `zona`, `varios-dias`), la `zona` IANA del perfil, el
`tope` diario, los `completados` (`id` UUID en minúsculas, `completedAt` en UTC con milisegundos y
`deleted`) en un orden cualquiera y el `esperado` de **todos** los ids (`cupDate` y
`pointsAwarded`). Una fila revivida se escribe con su `completedAt` nuevo (revivir reescribe la
hora).

La regla: el día de copas es la fecha de `completedAt` en la zona; en cada día, los `tope`
primeros completados vivos por `(completedAt, id)` valen 1 y el resto 0; los borrados valen 0. El
desempate por id compara el texto en minúsculas, que es el orden de `uuid` en PostgreSQL. Los
casos con tope 1 sirven para comprobar las fronteras de día: si dos filas cayeran en el mismo día,
una perdería la copa.

Lo leen:

- API: `apps/api/test/cups/casos.test.ts` (forma y coherencia: el día con `Intl` y el total de
  cada día = min(vivos, tope)), la función `cups_recompute_day` de PostgreSQL y el `push`.
- App: `apps/app/test/domain/cups/cups_test.dart`, contra `localCupDate` y `allocateCups`.

## `zonas.json` (QA del bloque 2 de la 007)

Las zonas horarias que el servidor puede guardar en el perfil: el nombre canónico de
`canonicalTimezone` (`apps/api/src/auth/registration.ts`) de cada zona de
`Intl.supportedValuesOf('timeZone')`, más `UTC` y los `Etc/GMT±N`. Lo genera
`packages/contrato/scripts/zonas.ts`; se regenera desde la raíz con `pnpm zonas`, con el Node de
`.nvmrc` (la lista sale de su ICU, que el fichero apunta). No se edita a mano.

Lo lee la app: `apps/app/test/alarms/zonas_del_servidor_test.dart` comprueba que su base de zonas
(`timezone/data/latest_all.dart`, cargada por `initTimeZones` y por `localCupDate`) las conoce
todas.

## `rachas.json` (spec 007)

Racha actual y máxima (`specs/007-gamificacion/research.md`, R3 y R4;
`contracts/casos-compartidos.md`). Cada caso lleva su `categoria` (`seguidos`, `hueco`,
`hoy-en-curso`, `meta`, `cambio-meta`, `desmarcado`, `futuro`, `calendario`), la fecha de `hoy` en
la zona del perfil, los `totales` de copas por día ya repartidos (un día ausente vale 0), el
historial de `metas` (`effectiveFrom` y `goal`, en orden ascendente; vacío = meta 1) y el
`esperado` (`current` y `longest`), revisado a mano.

La regla: la meta de un día es la de mayor `effectiveFrom` anterior o igual a ese día (sin ninguna,
1); un día cumple si su total llega a su meta. La racha actual cuenta días seguidos que cumplen
hacia atrás desde hoy si hoy cumple, o desde ayer si no (el día en curso no rompe). La máxima es la
serie más larga hasta hoy incluido. Los días posteriores a hoy no cuentan. Cambiar la meta no
reevalúa días cerrados: cada día usa la suya. Las fechas son de calendario, sin zona: los casos del
cambio de hora y de medianoche comprueban que la aritmética de días no depende de la hora.

Lo leen:

- API: `apps/api/test/cups/casos.test.ts` (forma: fechas que existen, metas ascendentes,
  `longest ≥ current`). La 008 lo usará contra su implementación TS.
- App: `apps/app/test/domain/cups/streaks_test.dart`, contra `computeStreak`.

## `privacidad.json` (spec 008)

Qué puede ver un amigo (`specs/008-social-y-privacidad/research.md`, R2, R3 y R12;
`contracts/casos-compartidos.md`). Tres secciones, con el `esperado` revisado a mano:

- `acceso`: tabla de verdad de `decideAccess`. Cada caso lleva la `ruta` (`lookup`, `request`,
  `invite`, `accept`, `schedule`, `cups`), los `hechos` (`viewerSocial`, `targetExists`, `isSelf`,
  `targetSocial`, `targetShare`, `friendship` en `none | pending_out | pending_in | declined_out |
  declined_in | accepted`, `blockedByTarget`, `blockedByViewer`) y el `esperado` (`ok`,
  `not_found`, `social_disabled`, `self`, `blocked_by_you`). El número del principio del nombre
  es el del caso mínimo de `casos-compartidos.md` (1 a 12) que cubre.
- `clasificacion`: el grupo de una tarea (`null` = sin grupo; si no, `vivo`, `visible` y `modo`
  `BUSY | HIDDEN`) → `visible | busy | hidden`. Una vez cada combinación.
- `cuadrante`: el cuadrante de un amigo en un `dia`: sus `grupos` (`clave`, `nombre`, `color`
  `#RRGGBB`, `visible`, `modo` y `borrado` opcional), `tareas` (`clave`, `grupo`, `titulo`, `notas`,
  `fecha` o `recurrencia` `{tipo, dias, desde, hasta}`, `hora`, `duracion`), `excepciones` (`tarea`,
  `fecha` de la ocurrencia, `tipo` `SKIP | MOVE`, `nuevaFecha`, `nuevaHora`, `nuevaDuracion`), el
  `esperado` exacto salvo los `id` (en el orden de R3) y `prohibido`: cadenas que no pueden
  aparecer en el cuerpo en bruto (además de las que el oráculo reúne de la base).

Lo leen:

- API: `apps/api/test/social/casos.test.ts` (forma y reglas generales de cada sección; el esquema
  está en `apps/api/test/social/privacidad.ts`) y, desde el bloque 2 de la 008, los tests de
  `decideAccess` (`acceso`), `classifyTask` (`clasificacion`) y el cuadrante (`cuadrante`).
- App: `apps/app/test/domain/social/classify_test.dart` (`clasificacion`), contra `classifyTask`,
  para que el resumen "Qué ven tus amigos de ti" diga lo mismo que el servidor.

### `privacidad.json` en la spec 009

`specs/009-timeline-y-fotos/contracts/casos-compartidos.md` (research R6, R8 y R11) la amplía:

- `acceso` gana casos con `"ruta": "post"` (destino: una publicación; el `target` es su autor). Los
  `hechos` son los de la 008 más `post` (`exists`, `live` = publicada y con el completado vivo,
  `taskAlive`, `groupVisible` = grupo vivo y visible, `hiddenByViewer`), y el `esperado`, `ok`,
  `not_found` o `social_disabled`. El número del nombre es el del caso mínimo (1 a 12) de esa lista.
- `comentarios` (nuevo): quién ve un comentario o un me gusta de una publicación que quien mira ya
  puede ver. `hechos`: `esMio`, `autorSocial` (lo social del autor del comentario),
  `bloqueoConQuienMira` (`ninguno | el | yo | mutuo`; `el` = el autor del comentario bloqueó a quien
  mira) y `bloqueoConDuenio` (`ninguno | el | duenio | mutuo`; `el` = el autor del comentario bloqueó
  al dueño de la publicación); `esperado`: `visible | oculto`. La amistad con el dueño no es un hecho:
  el caso "de un tercero sin bloqueos" se monta en la base como amigo y como ex amigo del dueño.
- `publicar` (nuevo): `tarea.viva` y el `grupo` (`null` = sin grupo; si no, `vivo` y `visible`) →
  `esperado` (`true` si se ofrece la casilla y el servidor publica). Campo opcional `autorSocial`
  (lo social de quien publica; ausente = `true`): la regla **no** lo mira (decisión 11, se puede
  publicar con lo social apagado y nadie lo ve hasta encenderlo); los casos con `false` lo fijan. El
  test del `push` monta cada caso con `users.social_enabled` según este campo (T035).

Lo leen:

- API: `apps/api/test/social/casos.test.ts` (forma y reglas generales de las tres partes) y, en la
  009, `decideAccess('post')` (`acceso` con `post`, T008), los comentarios y me gusta (`comentarios`,
  T010) y el `push` y `PUT …/publication` (`publicar`, T003 y T006). Los tests de la 008 leen solo los
  casos de `acceso` con destino un usuario (`accesoUsuario` en `apps/api/test/social/privacidad.ts`).
- App: `canOfferPublish` (`publicar`, T013).

## `fotos.json` y `fotos/` (spec 009)

Ficheros WebP de prueba para la validación y el saneado del servidor
(`specs/009-timeline-y-fotos/research.md`, R3; `contracts/casos-compartidos.md`). Cada caso lleva el
`fichero` (en `fotos/`), el `esperado` (`valida` o `invalid_photo`) y, si es válida, los
`trozosTrasSanear` (los trozos de primer nivel que quedan, en orden: solo `VP8 `, `VP8L`, `VP8X` y
`ALPH`) y, opcional, `prohibido`: cadenas que están en el fichero y no pueden quedar en el resultado
saneado (metadatos con `SECRETO-…`, nombres de trozo `EXIF`, `XMP `, `ICCP`).

Los ficheros los fabrica byte a byte `apps/api/scripts/fotos-casos.ts` (sin herramientas externas, a
partir de flujos mínimos de 1 × 1 píxel); se regeneran con `pnpm --filter api fotos:casos` y no se
editan a mano. La excepción es `app-comprimida.webp`, que genera el compresor de la app (T014). Los
ficheros de más de 300 000 bytes se generan dentro de los tests (no se suben).

Lo leen:

- API: `apps/api/test/photos/casos.test.ts` (forma: cada fichero existe, es el que fabrica el
  script, veredicto y trozos válidos, y cada `prohibido` está en el fichero de partida; el esquema
  está en `apps/api/test/photos/fotos.ts`) y, desde la T005, el test de `validateAndSanitizeWebp`.
- App: el test del compresor (T014) comprueba que sigue produciendo la estructura de
  `app-comprimida.webp`.

## `textos.json` (spec 009, T028)

Regla del texto de los comentarios: el de una publicación (`POST /posts/{postId}/comments`) y el del
completado (push y `PUT /me/completions/{id}/comment`), decidida tras el QA del bloque 3 (hallazgo 3;
`specs/009-timeline-y-fotos/contracts/casos-compartidos.md`). Tras recortar:

- Sin ningún carácter visible al quitar `\p{White_Space}`, `\p{Default_Ignorable_Code_Point}` y U+2800
  (espacio de anchura cero, unión de palabras, rellenos hangul, BOM, guion blando, marcas de dirección o
  selectores de variante solos, y el patrón braille en blanco, un truco conocido de texto en blanco que se
  añadió tras la segunda revisión del QA del bloque 3) = vacío: `publicacion` → `invalido` (422) y
  `completado` → `null`.
- Con un control bidireccional de incrustación, anulación o aislamiento (U+202A–U+202E, U+2066–U+2069) →
  `invalido` en los dos (422 en las rutas, `rejected` en el push), también solo: no cuenta como vacío. U+200E y U+200F se admiten (las necesitan
  el árabe y el hebreo); el resto de caracteres de formato se guardan tal cual (la familia con ZWJ vale).
- Caracteres de control salvo el salto de línea → `invalido`, como antes.

Cada caso lleva `nombre`, `entrada`, `publicacion` (`valido` o `invalido`) y `completado` (el texto que se
guarda, `null` o `"invalido"`). Los largos (500 y 200 caracteres) los prueban los tests de cada ruta.

Lo leen:

- API: `apps/api/test/posts/comment-text.test.ts` (`hasVisibleChar`, `normalizeCommentBody`,
  `CompletionComment` y `POST …/comments`), `apps/api/test/posts/publication.test.ts` (`PUT …/comment`) y
  `apps/api/test/posts/push-publication.test.ts` (el push).
- App (T015 y T020): lo que la app envía para cada `entrada`, tras quitar los controles bidireccionales y
  tratar como vacío lo invisible, debe ser lo que el servidor acepta.

## `asistente.json` (spec 010)

Frases del asistente y lo que el parser local debe sacar de ellas (`specs/010-asistente/contracts/gramatica.md`,
`contracts/parser-y-casos.md`). Lo lee `packages/task_parser/test/` (Dart): `casos_forma_test.dart`
comprueba la forma y la coherencia (categorías, mínimos, campos conocidos, fechas reales, el día de la
semana o del mes del inicio de cada repetición) y `casos_test.dart` ejecuta `parseTask` y compara el
resultado. Servirá para medir un LLM si algún día llega su spec.

- `contexto`: `hoy` (`YYYY-MM-DD`), `ahora` (`HH:MM`) y `grupos` (`id`, `nombre`, en el orden de la app).
  Un caso puede llevar su propio `contexto`, que **se mezcla campo a campo** con el global (un caso con solo
  `"hoy"` conserva la hora y los grupos globales). Global: **martes 2026-12-22, 10:00**.
- `esperado` es **completo**: un campo ausente significa que el parser no debe darlo. `titulo` siempre está
  (la primera letra va en mayúscula, también cuando no se reconoce nada). Campos: `notas`, `fecha`, `hora`,
  `duracion` (minutos), `horaAlternativa`, `grupo` (id), `aviso` (minutos antes), `avisos` (códigos de
  `contracts/gramatica.md`) y `repeticion` (`tipo` daily/weekly/monthly, `dias`, `inicio`, `fin?`; daily lleva
  `dias: []`; weekly de 1 lunes a 7 domingo; con repetición no hay `fecha`).
- Categorías (mínimo 8 casos cada una, 150 en total): `fecha`, `hora`, `tramo`, `duracion`, `repeticion`,
  `no-admitida`, `grupo`, `alarma`, `titulo`, `nada` y `trampa` (parece fecha u hora y no lo es).
- Un caso nuevo se añade **solo aquí**, con el `esperado` escrito a mano desde la gramática (no copiando lo
  que devuelve el parser). Si una regla y un caso se contradicen, se consulta al Director.
- `notas` es siempre la frase entera: o el título pasaba de 200 caracteres, o no se reconoció nada y se quitó la
  orden del principio («apunta comprar pan»).
- `casos_test.dart` compara todos los campos: uno de más también falla.

## `asistente.json` (spec 010)

Frases del asistente y la tarea que el parser debe sacar de ellas (`specs/010-asistente/contracts/parser-y-casos.md`
y `gramatica.md`). El `contexto` fija hoy, la hora actual y los grupos; cada caso lleva su `categoria`, la `frase`
y el `esperado` completo: `titulo`, y solo si los hay `notas`, `fecha`, `hora`, `duracion`, `horaAlternativa`,
`repeticion`, `grupo`, `aviso` y `avisos`; un campo que no aparece debe quedar vacío. Lo lee `packages/task_parser/test/casos_test.dart`
(`dart test` del paquete), y `casos_forma_test.dart` comprueba la forma del fichero. Una frase que falle en la práctica (la T018 de Manuel) se convierte en un caso nuevo aquí, nunca en un
test suelto; si la gramática cambia, se actualiza también `gramatica.md`. La spec del LLM de respaldo los usará
para medir al modelo.
