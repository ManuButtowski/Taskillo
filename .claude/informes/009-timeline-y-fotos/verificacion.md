# Spec 009 · verificación por Desarrollo (T023)

Fecha: 2026-12-22. Rama `009-timeline-y-fotos`. Entorno: Windows 11, Docker 29.9.3, PostgreSQL 16
(`docker compose`, :5433) con las migraciones hasta la `0010` aplicadas con `pnpm db:migrate`, Mailpit para los
códigos de registro.

La API corre en Docker con la imagen ya construida (`docker compose up -d --no-build api`), **sin reconstruirla**:
la imagen es del 2026-12-18 05:25 y el último cambio de `apps/api/src` es del 2026-12-18 03:56. El escenario H no
ha necesitado reconstruirla.

## Resumen

**API comprobada de punta a punta en A, B, C, D, E.5, F y H: 41 de 41 comprobaciones sin fallos.** Las fotos
reales (E.1 a E.4, H.4 y H.8) no se han probado contra R2: las cubren los tests de la batería con el almacenamiento
en memoria y quedan para Manuel con la T024.

**La app no se ha recorrido a mano** en Windows ni en el emulador: la cubren sus tests de widget, la guardia de
accesibilidad (360 dp con la letra al 130 %, claro y oscuro, comprobada también en Linux) y los goldens. El
recorrido real queda para Manuel (ver "Lo que queda").

## Cómo se ha probado

- **Fotos desactivadas a propósito.** El `.env` de Manuel ya tiene las cuatro `R2_*`: se comprobó dentro del
  contenedor solo si estaban presentes o vacías, sin leer ni copiar valores. Para no subir nada al bucket real,
  el contenedor se recreó con las cuatro vacías en el entorno del comando
  (`R2_ACCOUNT_ID= R2_ACCESS_KEY_ID= R2_SECRET_ACCESS_KEY= R2_BUCKET= docker compose up -d --no-build
  --force-recreate api`). Al arrancar registra `photos_disabled`. **El `.env` no se ha tocado.**
- **Script temporal de Node, fuera del repositorio**, como en la 008:
  - crea cuatro cuentas por el registro real con el código de Mailpit: V = `beto`, A = `ana`, otra amiga
    `caro` y X = `xena`;
  - siembra grupos, tareas y completados por `/sync/push`, con el id determinista del completado;
  - lee los cuerpos en bruto (`res.text()`);
  - marca con `SECRETO-…` los títulos, notas, comentarios y nombres de grupo que A no debe ver;
  - busca cada UUID del cuerpo en `task_completions`, `tasks` y `task_groups`.
- **Límites de frecuencia.** La API se reinició (`docker compose restart api`, conserva el entorno) entre pasadas
  para vaciar el límite de registros por IP. H.6 y H.7 esperan la ventana de `completionSocial` (30/min) y H.6 lee
  a menos de 120/min.
- **Las tres primeras pasadas fallaron por errores del script, no de la API:**
  - el token está en `tokens.accessToken`;
  - el id del completado es el derivado de la tarea y la fecha (UUIDv5), y el servidor lo exige;
  - `GET /posts/{id}` devuelve `{ post }`;
  - volver a ocultar una publicación ya oculta da 204, como dice el contrato (§4, idempotente);
  - los límites de frecuencia frenaban el bucle de H.6.

  Corregido el script, la pasada final (sufijo `tzkw2`) dio 41 de 41.

## A. Publicar al completar (US1)

| Paso | Resultado |
| :--- | :--- |
| A.2 completar sin la casilla | `postId` nulo y el timeline de Ana vacío |
| A.3 comentario y la casilla | publicado; en el timeline de Ana con su comentario |
| A.4 grupo no visible con `publish: true` | no publica (`postId` y `publishedAt` nulos) |
| A.7 retirar y volver a publicar | retirar (200) lo quita del timeline de Ana; publicar de nuevo (200) da otro `postId` |
| A.3 (cronómetro), A.5 (widget y notificación), A.6 (modo avión) | en la app; no hechos a mano: ver "Lo que queda" |

En la app, SC-004 (completar con comentario, foto y publicar en 7 gestos o menos) lo comprueba
`test/features/tasks/task_detail_completion_test.dart`. Que completar con un toque, desde el widget o desde la
notificación nunca publique lo cubren los tests de `task_actions` y del widget de la 006 (`publish` es falso
salvo en la ficha).

## B. Timeline (US2)

| Paso | Resultado |
| :--- | :--- |
| B.1 campos | exactamente `author, colorHex, comment, commentCount, completedAt, completedOn, groupName, isMine, likeCount, likedByMe, photo, postId, publishedAt, taskTitle`; `author` solo con `userId`, `username` y `displayName` |
| B.1 oráculo | 0 ids reales en el cuerpo; ni `SECRETO`, ni correo, ni zona |
| B.2 paginación | 46 publicaciones en 3 páginas de 20, sin repetidas; la publicada entre la primera y la segunda página no se cuela ni desplaza nada, y sale arriba en la consulta siguiente |
| B.3 en la app | timeline, cargar más y "Sin conexión": tests de widget (`timeline_view_test.dart`) y accesibilidad; no a mano |
| B.4 grupo a no visible | fuera del timeline; `GET /posts/{id}` da el mismo 404, en bytes y cabeceras (salvo `Date`), que un id inexistente |
| B.4 visible otra vez | reaparecen; siguen 47 publicadas: no se publica nada nuevo |

## C. Me gusta y comentarios (US3)

| Paso | Resultado |
| :--- | :--- |
| C.1 | dos `PUT` dan `likeCount: 1`; `DELETE` deja 0 |
| C.2 | `"<b>hola</b>\nadiós"` se guarda y se devuelve tal cual; reenviar con el mismo `clientId` da 200 con el mismo comentario y la lista tiene uno. El `clientId` no sale en ninguna respuesta. En la app se pinta como texto plano en dos líneas (`timeline_view_test.dart`) |
| C.3 | 501 caracteres dan 422 con "El comentario debe tener entre 1 y 500 caracteres."; la app conserva lo escrito (`post_detail_screen_test.dart`) |
| C.4 | Caro ve `canDelete: false` en el comentario de Ana; si lo intenta, 204 y el comentario sigue; Beto, dueño de la publicación, lo borra |
| C.5 | Beto elimina a Ana: Beto sale del timeline de Ana; ver, me gusta y comentarios dan el mismo 404 que `noexiste`; Caro sigue viendo el comentario antiguo de Ana |

## D. Control (US4)

| Paso | Resultado |
| :--- | :--- |
| D.1 | Ana oculta una publicación de Caro (204): deja de verla; Beto la sigue viendo |
| D.2 | Ana bloquea a Caro: nada de Caro en su timeline ni en los comentarios de la publicación de Beto; Beto sigue viendo el comentario de Caro; el `commentCount` de Ana coincide con su lista |

## E. Fotos

| Paso | Resultado |
| :--- | :--- |
| E.5 sin `R2_*` | la API arranca con `photos_disabled`; subir da 503 `photos_unavailable`; `/me` dice `photosEnabled: false`. La app no ofrece foto sin fotos en la cuenta (`history_and_sheet_test.dart` y `task_detail_completion_test.dart`) |
| E.1 a E.4 | **no hechos contra R2** (fotos desactivadas a propósito). Los cubre la batería con el almacenamiento en memoria; ver la tabla de abajo |

| Escenario | Test |
| :--- | :--- |
| E.1 inválida (422), 400 KB (413) y EXIF/GPS saneado | `apps/api/test/photos/upload.test.ts` ("ninguna foto inválida llega a guardarse", "se guarda SANEADA") y `webp.test.ts` con `packages/contrato/casos/fotos.json` |
| E.2 la 21.ª da 429 `photo_quota` | `upload.test.ts` y `upload-quota.test.ts` (también en bucle, fallidas y concurrencia) |
| E.3 sustituir borra la anterior | `upload.test.ts` ("sustituir") y `gc.test.ts` |
| E.4 retirar, desmarcar, borrar la tarea y la cuenta | `gc.test.ts` ("sea cual sea el camino", "DELETE FROM users") y `upload-quota.test.ts` (SC-007) |

## F. Rendimiento (SC-005)

`pnpm --filter api bench:timeline` (200 amigos, 1000 publicaciones, 51 000 completados), presupuesto de 300 ms:

```
BENCH|timeline|page1|median_ms=14.1|p95_ms=16.6|items=20|budget_ms=300|OK
BENCH|timeline|page2|median_ms=11.8|p95_ms=14.0|items=20|budget_ms=300|OK
BENCH|timeline|page3|median_ms=11.9|p95_ms=13.2|items=20|budget_ms=300|OK
BENCH|timeline|page4|median_ms=11.7|p95_ms=12.7|items=20|budget_ms=300|OK
BENCH|timeline|total|peor_mediana_ms=14.1|budget_ms=300|OK
```

Coincide con `rendimiento.md` (T012, peor mediana de 16,8 ms). No he medido la app con esos datos
(< 2 s hasta la primera página en Windows y en el emulador): queda para Manuel.

Compresión de la foto (T014): `flutter run -d windows --profile -t benchmark/foto_main.dart`, otra vez en este
PC. Sale lo mismo que en `rendimiento.md`; el emulador no se ha repetido (sigue valiendo la medida del 2026-12-18).

```
BENCH|foto 4000x3000|entrada 4623192 B|salida 56400 B|1600x1200|mediana 349 ms|peor 381 ms
BENCH|foto 3000x4000|entrada 4623818 B|salida 56262 B|1200x1600|mediana 342 ms|peor 356 ms
BENCH|ruido 4000x3000|entrada 24299328 B|salida 278052 B|1600x1200|mediana 1584 ms|peor 1599 ms
```

## Capturas (claro y oscuro, compacto y amplio)

T023 pedía capturas de la app en Windows y en el emulador. **No las he hecho a mano**: el coordinador acotó la
verificación a lo que se pudiera sin R2 real ni móvil, y manejar la ventana exigiría control del escritorio. En su
lugar están los goldens de T021, generados y comprobados en Linux (`scripts/goldens.sh --check`, 67 de 67), en
`apps/app/test/goldens/referencias/`:

- `timeline_compacto_claro/oscuro` y `timeline_amplio_claro/oscuro`;
- `publicacion_compacto_claro/oscuro` (detalle con comentarios);
- `historial_compacto_claro/oscuro`;
- la ficha (`detalle_hoja_claro/oscuro`), las filas, el perfil y Social, que cambian con la 009.

Las capturas de la app real en el móvil van con la T024.

## G. Datos residuales en la app

No hecho a mano. Lo cubren estos tests (todos en la batería):

- **Cambio de cuenta sin datos de la anterior**, ni cargando ni con error: `test/features/timeline/timeline_providers_test.dart`
  ("con la nueva cargando", "con la nueva en error", "al cerrar la sesión", "la publicación elegida vuelve a null").
  Lo vigila además la guardia `test/core/session_sinks_test.dart` (T031).
- **Nada del timeline en disco:** "nada se escribe en SharedPreferences ni en drift" (mismo fichero).
- **Caché de imágenes vaciada al cambiar de cuenta:** `test/features/timeline/image_cache_guard_test.dart`.
- **Fotos pendientes de otra cuenta, ni se suben ni quedan:** `test/features/completions/pending_photos_test.dart`
  ("con la sesión de otra cuenta no sube") y `completion_social_repository_test.dart`.

La comprobación en disco (G.3: `%APPDATA%` y `adb shell run-as … ls -R`) queda para Manuel.

## H. Escenario adversarial

A = `ana` (atacante, amiga de V), V = `beto` (víctima), X = `xena` (desconocida).

| Paso | Resultado |
| :--- | :--- |
| H.1 enumeración | 8 casos × 4 rutas (`GET /posts/{id}`, `PUT …/like`, `GET …/comments`, `POST …/hide`): inexistente, retirada, id de un completado de un grupo no visible, de X, oculta por A, el id del completado en lugar del `postId`, y dos mal formados. Todos dan el mismo 404 en bytes y cabeceras (salvo `Date`). Excepción del contrato: volver a ocultar la propia ocultación da 204 (idempotente). Tiempos: `pnpm --filter api timing:404`, 200 peticiones por caso, diferencia máxima entre casos del 0,5 % en las rutas de publicaciones (objetivo ±10 %), `TIMING|total|peor=0.5%|objetivo=10%|OK` |
| H.2 IDOR | A sobre el completado de V (`PUT`/`DELETE …/publication`, `PUT …/comment`, `DELETE` y `GET …/photo`): el 404 de un completado inexistente, y la fila de V no cambia (comparada por SQL antes y después). A borra el comentario de Caro en una publicación de V que ve: 204 y el comentario sigue. Borrar con un `postId` que no ve: el 404 uniforme |
| H.3 oráculo | timeline, detalle y comentarios de A sin `SECRETO`, sin claves `p/…webp` y sin ids reales |
| H.4 URL copiada y caducada | no hecho contra R2. Batería: `memory-storage.test.ts` ("borrada → 404 con la URL vigente; caducada → 403 exista o no", URL manipulada → 403), `publication.test.ts` (caduca a los 300 s) y `gc.test.ts` ("pasada inmediata": tras retirar, el objeto deja de servirse sin esperar al barrido). Con R2 real, en la T024 |
| H.5 cambios de visibilidad | V oculta el grupo, V apaga lo social, V elimina a A, A bloquea a V y V bloquea a A: cada uno rige en la consulta siguiente (fuera del timeline; 404 en detalle, comentarios y me gusta), y al deshacerlo vuelve a verse. V desmarca: 404. V borra la tarea: 404, y el completado sigue vivo, sin publicar y con su copa |
| H.6 carrera retirar-ver | 40 s paginando de 10 en 10 mientras V retira y publica en bucle (10 ciclos completos, sin 429): en cada vuelta salen todas las publicaciones que siguen publicadas, una vez, ni repetidas ni perdidas. Batería: `race.test.ts` |
| H.7 dispositivo atrasado | tras retirar, un `push` con el completado, `publish: true` y la versión de antes da `unchanged`, y la publicación no vuelve |
| H.8 manipulación de la foto | no hecho contra R2. Batería: `upload.test.ts` ("300 001 bytes, 2 MB troceado sin Content-Length y Content-Type mentiroso", y cada inválido de `fotos.json`: RIFF falso, animado, trozos que se salen) y `upload-quota.test.ts` (no se reserva nada) |
| H.9 comentarios y conteos | X, amiga de A y de V, comenta en la publicación de V y luego bloquea a V: su comentario no sale ni cuenta para V, A ni Caro; en las tres cuentas `commentCount` coincide con la lista |
| H.10 logs | `docker compose logs --since 30m api` sin `X-Amz-Signature`, contraseñas, `accessToken` ni textos de comentarios o tareas. Batería: `apps/api/test/photos/logs.test.ts`; en la app, `timeline_view_test.dart` ("la URL firmada no llega a ningún log") |

## I. Despliegue

Orden y variables documentados en `deploy/README.md` (T022): la API antes que la app, migraciones 0008 a 0010 y
`R2_*` en el `.env` del VPS. `r2:check` y `/security-audit` son de la T024.

## Lo que queda para Manuel (T024)

No lo hace Desarrollo:

1. **R2 real.**
   - `pnpm --filter api r2:check` con las `R2_*` de su `.env`: sube un WebP de prueba, firma una URL, la lee, borra
     el objeto y comprueba que la URL ya no sirve.
   - Revisar los límites de la capa gratuita de R2: 10 GB, y operaciones de clase A y B.
   - Con R2 configurado, repetir E.1 a E.4 y H.4 con la API real:
     - foto con EXIF descargada sin `Exif` ni `GPS`;
     - la 21.ª subida da 429;
     - el objeto sustituido desaparece del panel de R2;
     - una URL de una publicación retirada deja de servir, y una sin retirar da 403 a los 301 s.
   - Para usar R2 con la API de Docker basta `docker compose up -d --no-build --force-recreate api` **sin** vaciar
     las variables: la recreé con ellas vacías.
2. **Móvil real.**
   - Escenarios A (con cronómetro, SC-004 por debajo de 45 s) y G, en Windows y en el móvil;
   - completar desde el widget y la notificación sin que se publique (A.5);
   - modo avión con foto pendiente (A.6);
   - SC-005 en la app (menos de 2 s hasta la primera página con muchos datos);
   - TalkBack en la ficha, el historial, la hoja, el timeline y el detalle de una publicación;
   - comprobación en disco de G.3.
3. **Antes de desplegar:** `/security-audit` en modo guía sobre la subida de fotos, la firma y las rutas de
   publicaciones, o incluir la 009 en la auditoría completa prevista antes del primer despliegue.

Resultado en `.claude/informes/009-timeline-y-fotos/verificacion-manual.md`. No bloquea el cierre si se deja como
condición abierta.

## Cuentas de prueba creadas en la base de desarrollo

26 cuentas con correo `…@verif.test`, de todas las pasadas del script, incluidas las que fallaron:

- `beto_`, `ana_`, `caro_` y `xena_` con los sufijos `m5je0`, `awmh3`, `nrb1u`, `upqfg`, `gwiz7` y `tzkw2`
  (24 cuentas);
- `beto_pq4p8` y `ana_pq4p8`.

Ninguna tiene fotos (`photo_objects` está vacía). Se pueden borrar con
`DELETE FROM users WHERE email LIKE '%@verif.test';` (cascada a sus grupos, tareas, completados, amistades, me
gusta y comentarios), si Manuel quiere limpiar la base.
