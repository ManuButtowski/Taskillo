# Quickstart: comprobar la spec 009 (timeline, me gusta, comentarios y fotos)

Guion de verificación de extremo a extremo. Contratos en [contracts/api.md](contracts/api.md) y reglas en
[research.md](research.md). Resultados en `.claude/informes/009-timeline-y-fotos/verificacion.md`
(Desarrollo, T023) y la auditoría de privacidad en el informe de cierre de QA.

## Preparación

```bash
cp .env.example .env            # si no existe; R2_* vacías = fotos desactivadas
pnpm install
docker compose up -d postgres mailpit
pnpm db:migrate                 # aplica la 0008
pnpm dev                        # API en http://localhost:3000
```

Para probar fotos de verdad, Manuel pone en `.env` las cuatro `R2_*` (nunca en el repositorio) y comprueba
la conexión con `pnpm --filter api r2:check` (sube, firma, lee y borra un objeto de prueba). Sin ellas, los
escenarios con foto se hacen con la API de los tests (almacenamiento en memoria) o se saltan, y se anota.

Cuentas `ana`, `beto` y `caro`, con lo social encendido y amigas entre sí como en la 008 (escenario A de
`specs/008-social-y-privacidad/quickstart.md`). Tokens en `$TA`, `$TB`, `$TC`. Ayudante:

```bash
api() { curl -s -w '\n%{http_code} %{size_download}\n' -H "Authorization: Bearer $1" \
  -H 'Content-Type: application/json' "http://localhost:3000/api/v1$2" "${@:3}"; }
```

## A. Publicar al completar (US1)

1. Beto crea "Deporte" (visible para amigos) y "Médico" (no visible), y una tarea de hoy en cada uno.
2. En la app de Beto (Windows), ficha de "Correr" (Deporte): Completar sin tocar nada → no se publica (el
   timeline de Ana no la tiene). Desmarcar.
3. Ficha de "Correr": comentario "Con lluvia", foto (galería), casilla "Publicar en el timeline" → Completar.
   Cronometrar desde abrir la ficha (SC-004, < 45 s). Icono de publicado en la lista, en la ficha y en
   `/perfil/historial`.
4. Ficha de "Cita" (Médico): la casilla no aparece.
5. Completar "Correr" de mañana con un toque desde la lista y, en Android, desde el widget y la
   notificación: nunca se publica (comprobar `GET /timeline` de Ana y la cola de la app de Beto).
6. Sin conexión (modo avión): completar otra tarea de Deporte con comentario, foto y la casilla. Ver
   "publicación pendiente". Volver a la red: aparece en el timeline de Ana sin foto y, tras subirla, con foto.
7. Historial: Retirar → confirma el aviso; desaparece del timeline de Ana con sus me gusta y comentarios y
   `hasPhoto` pasa a `false`. Publicar de nuevo → otro `postId`.

## B. Timeline (US2)

1. Ana: `api $TA "/timeline"` → las publicaciones de Beto y Caro, de más nueva a más antigua, con todos los
   campos; ningún id de completado, tarea ni grupo; `photo.url` firmada con caducidad de 300 s.
2. Paginación: con 45 publicaciones, `?limit=20` y `nextCursor` tres veces → 45 distintas; publicar otra
   entre la primera y la segunda página no repite ni salta ninguna.
3. En la app de Ana: Social > Timeline; cargar más al llegar al final; sin conexión → "Sin conexión" y
   ninguna publicación antigua.
4. Beto pasa Deporte a no visible → la siguiente consulta de Ana ya no tiene sus publicaciones y
   `GET /posts/<id>` da el 404 uniforme. Vuelve a hacerlo visible → reaparecen (no se publica nada nuevo).

## C. Me gusta y comentarios (US3)

1. Ana: `PUT /posts/<id>/like` dos veces → `likeCount: 1`; `DELETE` → 0.
2. Ana comenta "<b>hola</b>\nadiós" → en la app se ve tal cual, en dos líneas, sin negrita. Reenviar el
   mismo `commentId` → no duplica.
3. Comentario de 501 caracteres → 422 con el texto de §6; la app conserva lo escrito.
4. Beto (dueño) borra el comentario de Ana; Caro no tiene opción de borrarlo.
5. Beto elimina a Ana como amiga → Ana: timeline sin Beto; `GET`, `like` y `comments` sobre la publicación
   de Beto → el mismo 404 que `noexiste`. Caro sigue viendo el comentario antiguo de Ana.

## D. Control (US4)

1. Ana oculta una publicación de Caro → deja de verla; Beto la sigue viendo.
2. Ana bloquea a Caro desde el menú de una publicación → desaparece todo lo de Caro; los comentarios de
   Caro en publicaciones de Beto dejan de verse para Ana y para Beto si Beto la bloquea.

## E. Fotos (FR-006 a FR-009, SC-006, SC-007)

Con R2 configurado (o con la API de los tests):

1. `curl -X PUT --data-binary @foto.png -H 'Content-Type: image/webp' …/me/completions/<id>/photo` → 422
   `invalid_photo`; con un WebP de 400 KB → 413; con un WebP con EXIF y GPS → 200 y el objeto guardado no
   tiene EXIF (descargarlo con la URL y buscar `Exif`/`GPS`).
2. 21 subidas en 24 h → la 21.ª da `429 photo_quota`.
3. Sustituir la foto → el objeto anterior desaparece del bucket (comprobarlo en el panel de R2).
4. Retirar, desmarcar, borrar la tarea y borrar la cuenta (SQL `DELETE FROM users …` en la base de
   desarrollo) → tras la pasada de recolección no queda ningún objeto de esa cuenta en el bucket.
5. Sin `R2_*`: la API arranca con `photos_disabled`, la app no ofrece foto y lo demás funciona.

## F. Rendimiento (SC-005)

```bash
pnpm --filter api bench:timeline   # 200 amigos, 1000 publicaciones; escribe BENCH|timeline|…
```

Presupuesto del servidor: primera página y siguientes ≤ 300 ms (mediana de 20). En la app (Windows y
emulador), abrir el timeline con esos datos: < 2 s hasta ver la primera página y el desplazamiento fluido.

## G. Datos residuales en la app

1. Con el timeline y una publicación abiertos (fotos cargadas), cerrar sesión e iniciar con otra cuenta:
   nada de la anterior, ni mientras carga ni si la primera petición falla (cortar la red justo después de
   iniciar sesión).
2. Fotos pendientes de Ana sin subir, cerrar sesión y entrar como Beto en el mismo equipo: no se suben a la
   cuenta de Beto y desaparecen de la base local (`pending_photos`).
3. En disco (Windows `%APPDATA%\…`, Android `adb shell run-as dev.devkomp.taskillo ls -R`): ninguna foto ni
   JSON del timeline.

## H. Auditoría de privacidad de la Fase 4 (QA, cierre, con Opus): escenario adversarial

Cada prueba con su comando y resultado en el informe de cierre de QA. Tres cuentas: **V** (víctima, publica),
**A** (atacante, amiga de V al principio) y **X** (desconocida). Datos centinela: títulos, comentarios y
nombres de grupo `SECRETO-…` en publicaciones que **no** pasan el filtro para A.

1. **Enumeración de publicaciones.** A pide `GET /posts/<id>` con: un `postId` inexistente, uno de una
   publicación retirada, uno de un grupo no visible, uno de X (no amiga), uno oculto por A, el **id del
   completado** de V en lugar del `postId`, ids mal formados. Todos: el mismo 404 en bytes, cabeceras (salvo
   `Date`) y número de sentencias; medianas de 200 peticiones dentro de ±10 % (`timing:404` ampliado).
2. **IDOR por id.** A llama a `PUT/DELETE /me/completions/<id de V>/publication`, `…/photo` y `…/comment`
   → 404 uniforme y nada cambia en la base. A borra un comentario de X en una publicación de V que puede
   ver → 204 y el comentario sigue. A borra un comentario con un `postId` que no ve → 404.
3. **Fotos fuera de filtro.** Ninguna respuesta de A contiene la clave (`p/…webp`) ni una URL de una
   publicación que no pasa el filtro (oráculo sobre el cuerpo en bruto de timeline, detalle y comentarios).
4. **URL copiada y caducada.** A copia la URL de una foto visible. a) V retira la publicación: la URL deja de
   servir (R2 404) tras la pasada inmediata; anotar el tiempo. b) Con otra foto, esperar 301 s sin retirar:
   la URL da 403. c) Una URL caducada de una publicación que existe y otra de una retirada dan la misma
   respuesta de R2. d) X (sin cuenta amiga) usa una URL vigente → sirve hasta que caduca: residuo aceptado
   (portador, 300 s), anotarlo.
5. **Cambios de visibilidad entre dos consultas.** V oculta el grupo, apaga lo social, elimina a A, A bloquea
   a V, V bloquea a A, V desmarca, V borra la tarea: cada uno rige en la siguiente consulta de A (timeline,
   detalle, comentarios, me gusta) y la foto deja de servirse.
6. **Carrera retirar-ver.** A pagina el timeline mientras V retira y vuelve a publicar en bucle: ninguna
   página contiene una publicación retirada en el momento de la consulta; ninguna repetida ni perdida entre
   las que siguen publicadas.
7. **Dispositivo atrasado.** V retira desde el PC; el móvil de V, sin red desde antes, cambia algo y
   sincroniza (push con el completado en cola y `publish: true`): la publicación **no** vuelve.
8. **Manipulación de la foto.** Subir: PNG con cabecera RIFF falsa, WebP animado, WebP con trozos que se
   salen, 300 001 bytes, cuerpo troceado sin `Content-Length` de 2 MB, `Content-Type: text/html` con un WebP
   válido, WebP con EXIF/GPS (se guarda sin él). Ninguno inválido aparece en el bucket (panel de R2) ni en `photo_objects`.
9. **Comentarios y conteos.** X bloquea a V y comenta antes en una publicación de un amigo común:
   `commentCount` y la lista coinciden para cada cuenta con la regla de `comentarios`.
10. **Datos residuales y logs.** Escenario G, y en el log de la API ni URLs firmadas (`X-Amz-Signature`), ni
    credenciales, ni textos de comentarios.

## I. Despliegue

Orden y variables en `deploy/README.md` (API antes que la app, `0008`, `R2_*` en el `.env` del VPS).
Antes de desplegar: `r2:check` contra el bucket real y la pasada de `/security-audit` en modo guía (T024).
