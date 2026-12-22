# Implementation Plan: Timeline, me gusta, comentarios y fotos

**Branch**: `009-timeline-y-fotos` | **Date**: 2026-12-17 | **Spec**: [spec.md](spec.md)

**Input**: `specs/009-timeline-y-fotos/spec.md`. Fuente funcional: `docs/especificacion.md` M08 ("Completar
con foto y comentario", "Publicar en el timeline", "Timeline", "Me gusta y comentarios"), §5.2
(`task_completions`, `post_likes`, `post_comments`), §5.4 y §5.5; constitución, "Reglas de privacidad"
(puntos 3 y 5). Se apoya en la 008 (`specs/008-social-y-privacidad/`).

Planificado con Opus (privacidad, esquema de datos, sincronización y almacenamiento externo).

## Summary

La parte social que se ve. Publicar es una decisión explícita en cada completado: una casilla desmarcada en
la ficha (solo con el grupo visible), con comentario y foto opcionales; desde la lista, el widget o la
notificación nunca se publica. El timeline de amigos, los me gusta y los comentarios se sirven por rutas
REST con red y pasan **el mismo filtro de la 008**: la puerta `resolveAccess` + `decideAccess` gana el
destino "publicación", con el mismo 404 uniforme, la misma consulta única y los mismos guardias.

Privacidad por construcción: la publicación tiene un **id aleatorio nuevo en cada publicación** (ningún id
real sale hacia otros); un **disparador** borra me gusta, comentarios y ocultaciones al retirar o desmarcar
y vacía la parte social de un completado borrado; la foto se **sube a través de la API**, que valida la
estructura WebP, quita EXIF/GPS y aplica la cuota antes de guardarla; se **lee** con URLs prefirmadas de
300 s emitidas solo tras el filtro; y una **recolección por referencias** borra del almacenamiento toda foto
que ningún completado use, venga de donde venga (retirar, desmarcar, sustituir, borrar la tarea o la cuenta).

Sincronización: comentario e intención de publicar viajan con el completado **solo al darlo de alta**
(funciona sin conexión); después, publicar, retirar, cambiar el comentario y la foto van por rutas directas
con red, para que un dispositivo atrasado no pueda volver a publicar algo retirado (excepción al principio
III, como la privacidad de grupo de la 008). Las columnas sociales **no existían** (R0): las crea la
migración `0008`. En la app: casilla y foto en la ficha, historial de completados, timeline como primer
segmento de la pestaña Social, detalle con comentarios, sin nada del timeline en disco. Detalle y
alternativas: [research.md](research.md).

## Technical Context

**Language/Version**: TypeScript (Node 24 LTS) en la API; Dart 3 / Flutter 3.50.1 en la app.

**Primary Dependencies**: Hono + `@hono/zod-openapi`, Drizzle ORM, postgres-js (API; **ninguna nueva**: S3
SigV4 con `node:crypto` y `fetch`). App: Riverpod, drift, go_router, dio, `material_symbols_icons`;
**`image_picker`** (nueva, flutter.dev, BSD-3, gratis) e **`image` 4.13.1** (MIT, ya en `pubspec.lock`,
pasa a directa).

**Storage**: PostgreSQL 16, migración `0008_timeline` (columnas en `task_completions`, tablas
`photo_objects`, `post_likes`, `post_comments`, `hidden_posts`, disparador `trg_task_completions_social`) y
migración `0009_photo_uploads` (registro de subidas para la cuota de fotos; corrección del bloque 2, T025).
Cloudflare R2 (bucket `taskillo-assets`, privado) por la interfaz `PhotoStorage`; en memoria en los tests.
SQLite con drift v7 (columnas en `task_completions` y tabla `pending_photos`).

**Testing**: Vitest con PostgreSQL real y almacenamiento en memoria (API), vectores oficiales de SigV4,
ficheros WebP de `packages/contrato/casos/fotos/`, oráculo sobre el cuerpo en bruto; `flutter test`
(unitarios y de widget) y goldens y accesibilidad en Linux (`scripts/goldens.sh`). R2 real solo con el
script manual `r2:check`.

**Target Platform**: API en Docker (local y VPS); app en Windows y Android.

**Project Type**: monorepo móvil/escritorio + API.

**Performance Goals**: SC-005, primera página del timeline con 200 amigos y 1000 publicaciones < 2 s
(presupuesto del servidor 300 ms, banco `bench:timeline`); SC-004, completar con comentario, foto y
publicación < 45 s (compresión en un aislado).

**Constraints**: filtrado siempre en el servidor (principio II); 404 indistinguible (SC-002); foto WebP de
hasta 300 000 bytes validada en el servidor (SC-006); nada del timeline en disco (FR-013); 0 €; PostgreSQL
estándar y almacenamiento compatible con S3; textos en español; 360 dp con letra al 130 %, claro y oscuro.

**Scale/Scope**: uso personal; cientos de amigos, miles de publicaciones. 4 historias, 2 rutas de app nuevas
y un segmento, ~14 rutas de API.

## Constitution Check

*GATE: antes de la fase 0 y otra vez tras el diseño. Resultado: PASA, con una excepción justificada al
principio III (tabla final).*

| Principio | Cómo se cumple |
| :--- | :--- |
| I. Fricción cero | Completar desde la lista sigue siendo un toque y nunca publica. En la ficha, comentario, foto y casilla son opcionales y están plegados: sin tocarlos, Completar es el de siempre. La compresión va en un aislado; la foto se sube después sin bloquear. |
| II. Privacidad soberana (sin excepciones) | Casilla desmarcada por defecto y solo con grupo visible; nada se publica desde lista, widget ni notificación (guardia). Filtro de §5.5 punto 3 en SQL, con la puerta de la 008 (R6) y el 404 uniforme; tipos de salida en lista blanca y estrictos; ids de publicación aleatorios; me gusta y comentarios con el mismo filtro y conteos coherentes (R8); fotos solo con URL prefirmada de 300 s emitida tras el filtro (punto 5), metadatos EXIF/GPS eliminados en el servidor, borrado garantizado por referencias (R5). Nada del timeline en el dispositivo y limpieza al cambiar de cuenta (R9). Las decisiones nuevas de privacidad se toman aquí, con Opus. |
| III. Local-first | Completar con comentario e intención de publicar funciona sin conexión (drift + cola) y la foto espera en `pending_photos` hasta 7 días. El timeline y las reacciones necesitan el estado de otros y van por red (como la 008). **Excepción:** tras el alta, publicar, retirar, el comentario y la foto se cambian con red (R2); ver "Complexity Tracking". |
| IV. Coste 0 € | R2 en su capa gratuita (10 GB); la subida pasa por la API para que nadie pueda llenar el bucket (R3); cuota de 20 fotos/24 h por usuario en `photo_uploads` (cuenta toda subida intentada, también las quitadas, sustituidas o fallidas). Dependencias nuevas gratuitas (`image_picker`, BSD-3) y ninguna en la API. Revisar límites de R2 antes de desplegar (T024). |
| V. Portabilidad | Interfaz `PhotoStorage` con implementación S3 genérica (SigV4, estilo de ruta) y configuración por variables (`R2_*`); PostgreSQL estándar (`gen_random_uuid()` es del núcleo desde la 13, disparador PL/pgSQL, sin extensiones). |
| VI. Alcance mínimo | Solo lo que pide la spec: sin foto de perfil, sin denunciar, sin notificaciones push de me gusta o comentarios, sin "quién dio me gusta", sin editar comentarios de publicaciones, sin deshacer el ocultar, sin galería ni descarga. El comentario del completado se puede cambiar después porque publicar más tarde desde el historial lo necesita (duda 6). |
| VII. Tests primero (sin excepciones) | Privacidad con tests sobre el cuerpo HTTP en bruto (oráculo), escritos antes del código: acceso a publicaciones, 404 uniforme, timeline, comentarios y me gusta, URLs de foto; sincronización de la parte social (dispositivo atrasado, alta sin red, desmarcar); sesión viva en las rutas nuevas (autenticación). |
| VIII. Un contrato, dos lenguajes | Rutas y esquemas en Zod → OpenAPI → modelos Dart generados. Casos compartidos: `privacidad.json` (`acceso` con `post`, `comentarios`, `publicar`, este último leído por la API y la app) y `fotos.json` con ficheros WebP (incluido el que produce el compresor de la app). |
| IX. Errores → reglas | Guardias de R12 (push que no republica, disparador, recolección, foto inválida que no se guarda, respuesta estricta, oráculo, registro de rutas, matriz de 404, plan del timeline, logs sin URLs firmadas, payload sin `publish` desde la lista, residuo entre cuentas con estados intermedios y de error, `Authorization` que no sale hacia R2, `cableado:`), anotados en `reglas-de-errores.md`. Pantallas con test de widget, accesibilidad (también en Linux) y goldens. |

"Cada consulta del backend filtra por el `user_id` del token": las rutas de publicaciones leen datos de otra
persona por diseño; la puerta es `resolveAccess` + `decideAccess`, que parte del `user_id` del token, y los
datos se leen en la misma transacción que la comprobación.

Revisión tras el diseño: igual. Cambia el contrato (`TaskCompletionInput`, `TaskCompletionRow`, `User`, rutas
nuevas) y el esquema (0008), decidido aquí por el Director.

## Project Structure

### Documentation (this feature)

```text
specs/009-timeline-y-fotos/
├── spec.md
├── plan.md                     # este fichero
├── research.md                 # R0–R14: decisiones y alternativas
├── data-model.md               # 0008, tipos de salida, acceso, base local v7
├── quickstart.md               # escenarios A–I; H = auditoría adversarial de privacidad
├── contracts/
│   ├── api.md                  # rutas, esquemas, 404 uniforme y textos
│   └── casos-compartidos.md    # privacidad.json (post, comentarios, publicar) y fotos.json
├── checklists/requirements.md
└── tasks.md
```

### Source Code (repository root)

```text
packages/contrato/
├── openapi.json                       # regenerado
└── casos/
    ├── privacidad.json                # + acceso "post", comentarios, publicar
    ├── fotos.json                     # nuevo
    ├── fotos/*.webp                   # nuevo (ficheros de prueba)
    └── README.md

apps/api/
├── drizzle/0008_timeline.sql          # columnas, tablas, disparador, índices
├── drizzle/0009_photo_uploads.sql     # registro de subidas para la cuota (T025)
├── scripts/                           # bench-timeline.ts, r2-check.ts (fuera de la CI)
├── src/
│   ├── config.ts                      # R2_* (las cuatro o ninguna)
│   ├── db/schema.ts
│   ├── lib/body-limit.ts              # tope propio de la ruta de la foto
│   ├── lib/rate-limit.ts              # timelineRead, postLike, postComment(Day), completionSocial, photoUpload
│   ├── photos/
│   │   ├── storage.ts                 # interfaz PhotoStorage y fábrica desde la configuración
│   │   ├── sigv4.ts                   # firma S3 (pura)
│   │   ├── s3-storage.ts              # R2
│   │   ├── memory-storage.ts          # tests
│   │   ├── webp.ts                    # validar y sanear (pura)
│   │   ├── keys.ts                    # clave aleatoria
│   │   ├── upload.ts                  # cuota, subida y enlace
│   │   └── gc.ts                      # recolección (inmediata y cada 10 min)
│   ├── posts/
│   │   ├── publication.ts             # publicar, retirar, comentario (mi completado)
│   │   ├── timeline.ts                # consulta y cursor
│   │   ├── comments.ts, likes.ts      # comentarios, me gusta, ocultar
│   │   └── schemas.ts                 # TimelinePost, PostComment… .strict()
│   ├── social/access.ts               # destino { postId } y ruta 'post'
│   ├── sync/entities.ts, sync/schemas.ts  # comment y publish solo en alta; onDeleted de la tarea
│   └── routes/
│       ├── me.ts                      # photosEnabled
│       ├── completions.ts             # /me/completions/{id}/…
│       └── posts.ts                   # /timeline, /posts/…
└── test/                              # db, posts, photos, social (registro y matriz)

apps/app/lib/
├── data/local/database.dart           # v7 (+ pending_photos)
├── data/local/local_session.dart      # kSyncSchemaVersion 6
├── sync/sync_entities.dart            # campos sociales del completado
├── domain/social/publish_rule.dart    # canOfferPublish (privacidad.json → publicar)
├── features/completions/              # parte social de mis completados
│   ├── completion_social_repository.dart
│   ├── photo_compressor.dart
│   ├── pending_photos.dart            # subida diferida (7 días)
│   ├── completion_sheet.dart          # comentario, foto, publicar/retirar
│   └── history_screen.dart            # /perfil/historial
├── features/timeline/
│   ├── timeline_repository.dart
│   ├── timeline_providers.dart        # fuentes por usuario, sin disco
│   ├── timeline_view.dart             # segmento de Social
│   ├── post_card.dart, post_photo.dart
│   └── post_detail_screen.dart        # /social/publicaciones/:postId
├── features/tasks/task_detail.dart    # casilla, comentario y foto; completado hecho
├── features/tasks/task_tile.dart      # icono de publicado
├── features/social/social_screen.dart # segmento Timeline
└── core/router.dart                   # rutas nuevas
```

**Structure Decision**: el monorepo existente. Fotos en `apps/api/src/photos/` (almacenamiento e higiene
de ficheros) y publicaciones en `apps/api/src/posts/`, que reutilizan `social/access.ts` y
`social/not-found.ts`. En la app, lo del dueño (`features/completions/`) separado de lo que se ve de otros
(`features/timeline/`).

## Fases y bloques

Detalle en [tasks.md](tasks.md). Seis bloques, en orden:

1. **`[QA]` Casos, esquema y sincronización** (fundacional, US1): casos compartidos, migración 0008 con su
   disparador, y la parte social del completado en el `push`/`pull` (solo en el alta; borrar la tarea
   retira).
2. **`[QA]` Fotos en la API** (US1, FR-006 a FR-009): almacenamiento (SigV4, R2, memoria, configuración),
   validación y saneado WebP, rutas de mi completado (publicar, retirar, comentario, foto) y recolección.
3. **`[QA]` Timeline, me gusta y comentarios en la API** (US2 a US4): acceso a publicaciones, timeline con
   oráculo, me gusta, comentarios y ocultar, registro de rutas y matriz de 404, rendimiento.
4. **`[QA]` App: datos, fotos y timeline sin disco** (US1, US2): drift v7, compresor, repositorio del
   completado y fotos pendientes, repositorio y proveedores del timeline con limpieza entre cuentas.
5. **Pantallas** (US1 a US4): ficha, historial, timeline, detalle con comentarios; rutas, accesibilidad y
   goldens.
6. **Documentación, verificación y cierre**: documentación, verificación con medidas y lo de Manuel (R2
   real, móvil, `/security-audit`).

La revisión de cierre de QA es la **auditoría de privacidad de la Fase 4**, con Opus y adversarial
(`quickstart.md` H).

## Riesgos

- **Validación sin decodificar** (R3): un WebP con cabeceras correctas y datos basura pasa; solo falla al
  pintarse. Aceptado y anotado para la auditoría.
- **URL prefirmada como portador** (R5): sirve a quien la tenga hasta 300 s, salvo que la foto se borre
  antes. Constitución, punto 5; anotado.
- **Firma SigV4 propia**: probada con los vectores oficiales y `r2:check` contra R2 real; plan B `aws4fetch`
  con el visto bueno de Manuel.
- **Compresión en Dart puro**: el codificador WebP de `image` es más lento que `libwebp`; se mide en el banco
  de la app (T014). Si una foto tarda demasiado en un móvil modesto, se baja el lado largo a 1280 px.
- **Zona horaria del autor** deducible de `completedAt` + `completedOn` (duda 2).
- **Re-descarga completa** en cada dispositivo al subir `kSyncSchemaVersion` (como en la 007 y la 008).
- **Deuda S2** (anterior): cerrada en las rutas nuevas con `requireLiveSession`; sigue en `sync/*`.
- **Despliegue**: la API antes que la app, y `R2_*` en el `.env` del VPS.

## Complexity Tracking

| Excepción | Por qué hace falta | Alternativa más simple descartada |
| :--- | :--- | :--- |
| Principio III: después del alta, publicar, retirar, el comentario y la foto de un completado se cambian con rutas directas con red (`/me/completions/{id}/…`), no escribiendo en drift y encolando; el `push` solo aplica `comment` y `publish` al dar de alta o revivir | Con "gana el último en llegar", un dispositivo atrasado que sube su copia del completado volvería a publicar algo que el usuario retiró desde otro dispositivo (fuga de privacidad, como la visibilidad de grupo de la 008). La foto, además, debe pasar por la validación del servidor antes de guardarse | Todo por la cola (riesgo descrito); fusionar por campo (la constitución lo prohíbe); publicar siempre con red, también al completar (contradice el caso límite "sin conexión al completar") |
| §4.3 de la especificación (no la constitución): la foto se sube a través de la API y no con URL prefirmada de subida; la lectura sí es prefirmada | SC-006 ("ninguna foto inválida llega a guardarse") y el coste: R2 no admite `POST` con límite de tamaño, y una URL de `PUT` dejaría subir gigas a quien la tenga | URL prefirmada de `PUT` y validar después (la foto ya estaría guardada; riesgo de coste) |
