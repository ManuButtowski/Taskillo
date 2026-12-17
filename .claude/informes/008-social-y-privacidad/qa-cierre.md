# QA 008-social-y-privacidad · cierre (auditoría de privacidad de la Fase 4) · 2026-12-17

**Resultado:** FAIL

**Qué bloquea el cierre:** solo el hallazgo 1, que es grave y repetido. Cuando se cambia de cuenta en la
misma app, la cuenta nueva ve en pantalla los amigos, las solicitudes y el ranking de la anterior, porque se
quedan en memoria. El servidor no falla: el filtrado en el backend, el 404 uniforme, el oráculo, FR-019 y la
sesión viva aguantan todas las pruebas adversarias. La batería completa está en verde. El hallazgo 2 (la
especificación corrompida) no bloquea por sí solo, pero conviene corregirlo en la misma vuelta.

Revisión hecha con Opus. Rama `008-social-y-privacidad` (`9947239`) contra `main`, sobre todo desde `b0a0ad5`.
Árbol limpio al terminar (solo `.claude/settings.json`, que no es mío). Todas las mutaciones se revirtieron con
`git checkout`. Los tests temporales se borraron. El worktree temporal de `main` se quitó. Las 8 cuentas de
prueba que creé (`*_q86413`) se borraron de la base de desarrollo.

## Tests ejecutados

| Comando | Resultado |
| :--- | :--- |
| `pnpm typecheck` | sin errores |
| `pnpm test` (PostgreSQL 16 real) | 70 ficheros, **1663 aprobados**, 0 fallidos |
| `pnpm build` | correcto |
| `pnpm contrato` | sin diferencias en `openapi.json` |
| `pnpm db:generate` | "No schema changes" |
| `dart run swagger_parser` (88 ficheros) y `dart run build_runner build` | `git status` sin diferencias |
| `flutter analyze` | No issues found |
| `flutter test --exclude-tags golden` | **2018 aprobados**, 0 fallidos |
| `scripts/goldens.sh --check` | 59 aprobados (tres pasadas, también con carga) |
| `./gradlew :app:testDebugUnitTest` | BUILD SUCCESSFUL: 38 tests, 0 fallos |

**Tests intermitentes** (`cross_isolate_lease_test`, `stats_rendimiento_test` y `session_controller_test`):

- Sin carga, los tres juntos pasan 5 de 5 veces en la rama.
- Con carga (CPU saturada con hilos de Node y `goldens.sh` en Docker) pasan 4 de 4 veces en la rama y 4 de
  4 en `main` (worktree temporal).
- La batería completa de la app con `goldens.sh` en paralelo pasa entera en la rama (2018) y en `main`
  (1825).
- No reproduje ningún fallo ni el mensaje «Cannot use the Ref». La 008 no toca el código ni los tests de
  `cross_isolate_lease` ni de `stats` (`git diff --stat`). En el tercero, ver el hallazgo 7.

## Auditoría adversarial contra la API real (Docker, código de la rama)

**Montaje.** Script fuera del repositorio:
`C:\Users\Manuel\AppData\Local\Temp\claude\s\832613898253\scratchpad\adv\adv.mjs`. Para reproducirlo, con
`docker compose up -d` en marcha: `node adv.mjs` (crea cuentas con un sufijo aleatorio).

- **Cuentas.** Nueve, creadas por SQL con el hash de la contraseña de los tests e iniciando sesión por
  `/auth/login`:
  - A, que mira;
  - B, la dueña de los datos (lo social y compartir encendidos);
  - X, ex amigo (A lo elimina por la API);
  - K, que bloquea a A;
  - M, bloqueado por A (por la API);
  - S, sin relación;
  - O, amigo con lo social apagado;
  - H, amigo con compartir apagado;
  - D, que luego se borra.
- **Datos de B.** Grupos y tareas por `/sync/push`, con textos centinela `SECRETO-…`. La privacidad se
  cambia por `PATCH /groups/{id}/privacy`. Hay:
  - un grupo visible;
  - uno `BUSY`;
  - uno `HIDDEN`;
  - uno visible borrado;
  - una tarea sin grupo;
  - una recurrente diaria desde 2000 con `MOVE`;
  - una tarea que cruza la medianoche;
  - una tarea sin hora;
  - completados.

Las tres líneas `FAIL` de la salida eran errores de expectativa del propio script, revisados uno a uno:

- Eran 6 elementos, no 5: la tarea del grupo visible borrado sale como `OCUPADO`, que es lo correcto.
- La fila que se contaba era la amistad A-O de la preparación.
- La palabra `secreto` estaba en la nota de una tarea **propia** de A.

| Prueba | Resultado |
| :--- | :--- |
| Cuadrante de B visto por A | 6 elementos: visible `Correr` con su grupo y color; `OCUPADO` para el cruce de medianoche (con su fecha de inicio), la recurrente movida a las 09:00, Médico, sin grupo (duración `null`) y el grupo borrado. Ni Pareja (`HIDDEN`) ni la tarea sin hora |
| Oráculo sobre el cuerpo en bruto | Sin `secreto`, ids reales de B (con y sin guiones), correo, zona ni colores privados. Los 6 UUID del cuerpo no existen en ninguna tabla, son distintos en cada petición y las cabeceras no llevan datos |
| 404 uniforme: `GET schedule` y `GET cups` | Inexistente, inexistente en mayúsculas, mal formado, inyección (`'; select 1;--`), ex amigo, me bloquea, apagado, sin relación, yo mismo y bloqueado por mí: **mismo estado, cabeceras (salvo `Date`) y bytes**. Compartir apagado también en el cuadrante |
| 404 uniforme: `POST accept` | Lo mismo, y además "amigo sin solicitud" |
| 404 uniforme: `lookup` y `POST /friends/requests` | Inexistente = me bloquea = apagado (nombre en mayúsculas y con espacios). Ninguna solicitud denegada crea fila |
| Validación antes del acceso | 9 formatos de `date` (`2026-2-3`, `2026-02-30`, `20261216`, espacio, `T00:00`, `1999-12-31`, `2101-01-01`, vacía, `date` duplicada) y sin `date`: el mismo 422 con amigo y con inexistente. El 422 del PATCH de privacidad es igual con grupo ajeno e inexistente |
| Días lejanos | `2100-12-31`, `2000-01-01` y `2024-02-29` con la diaria desde 2000: 200 en ≤ 5 ms; oráculo limpio |
| Tiempos (12 por caso, real por HTTP) | Medianas del 404 de `cups`: inexistente 51,5, me bloquea 51,9, apagado 51,5 y sin relación 51,6 ms (0,8 %). Suelo ≥ 50 ms |
| IDOR | `PATCH` del grupo de B por S = grupo inexistente = id mal formado = grupo propio borrado (404 idéntico) y el grupo no cambia. S: `DELETE /friends/B`, `POST /blocks B`, `decline B` y `DELETE /blocks/B` dan 204 sin efecto (la amistad A-B intacta, ningún bloqueo creado, `GET /blocks` vacío). Revocar la invitación de B desde S: sin efecto |
| Ranking (A) | Solo A, B y H. Ni X, K, M, O ni S (ni id ni nombre). Oráculo limpio. `total` del desglose = `cups` del ranking. El desglose solo nombra "Deporte visible" y el resto va a `others` |
| Sincronización | El `pull` de A no trae nada de B. Un `push` de A con el `groupId` de B se aplica con `group_id` NULL, igual que con un grupo inexistente (no sirve para enumerar ni enlaza cuentas) |
| `received_on` y `cup_date` | Un `push` con `receivedOn`, `received_on`, `cupDate` y `pointsAwarded` inventados: el servidor guarda `received_on` = hoy y `cup_date` = el día real. El `pull` no lleva `received_on` |
| FR-019 y SC-006 de punta a punta | Completado con el reloj 10 días atrás: el ranking anual de A no sube (0 → 0); con 6 días sí (0 → 1). Reloj adelantado 3 días: `cup_date` = `received_on` = hoy |
| Invitaciones | URL con el token solo en el fragmento; en la base solo el SHA-256. `/invitacion?token=…` es estática, no refleja nada y el log registra solo `/invitacion`. El token en la consulta de `preview` da 422. Reutilizarla, revocada, invitador con lo social apagado, invitador que me bloqueó (`preview` y `accept`) y cuenta borrada (con sus invitaciones en cascada): todo igual en bytes que un token inexistente. Al volver a encender lo social, una invitación vieja vuelve a valer hasta caducar (anotado abajo) |
| Carreras | Aceptar y bloquear a la vez, 8 rondas: siempre bloqueo y sin amistad (`none` o `declined`). Eliminar y consultar a la vez: la consulta en vuelo dio 200 (con el oráculo limpio) y la siguiente, el 404 |
| Sesión viva (R11) | Tras `logout-all` desde otro dispositivo, el token de acceso aún válido recibe 401 en 9 rutas sociales y `DELETE /friends/H` no borra nada. `/sync/pull` sigue dando 200 (deuda S2, conocida y fuera de lo social) |
| Quien llama con lo social apagado | `lookup` y cuadrante dan 403; `GET /friends` da 200 con su propia información |
| Límites | El 429 llega con el mismo `Retry-After` para nombres que existen y que no |
| Unicode | Ver abajo |
| Logs (`docker logs` del intervalo) | 235 líneas, todas `request` con método, ruta y estado. Ningún token (búsqueda de cadenas de 43 caracteres), nombre buscado, correo ni `secreto`. Ningún 500 |

**Unicode.** El signo Kelvin (U+212A) se normaliza a `k`: es inocuo, equivale a escribir la letra. Espacio de
ancho cero, letras de ancho completo e `İ` dan 422 exista o no el nombre. Tabulador y espacio duro se
recortan.

## Criterios de aceptación

**Historia 1 (amigos)**

- [x] Escenario 1, buscar y enviar: `friendships.test.ts`; aquí, `lookup` de K por S con `relation: none`.
- [x] Escenario 2, aceptar y rechazar sin aviso: `friendships.test.ts`; la lista `outgoing` es idéntica byte
  a byte (verificación A.6).
- [x] Escenario 3, solicitudes cruzadas: 20 rondas con dos conexiones (`friendships.test.ts`).
- [x] Escenario 4, invitación: S acepta la de B y son amigos; uso único y caducidad (`invites.test.ts`).
- [x] Escenario 5, bloqueo: K bloquea a A y para A da el 404 idéntico en búsqueda, solicitud, cuadrante,
  desglose y aceptar; la amistad desaparece (`blocks.test.ts`).
- [x] Escenario 6, inexistente = apagado: bytes iguales (arriba).

**Historia 2 (privacidad)**

- [x] Escenario 1, apagados por defecto: columnas `DEFAULT false` y `me.test.ts`.
- [x] Escenario 2, apagar lo social: B desaparece al instante de la lista, el cuadrante, el ranking y las
  invitaciones de A sin perder la amistad (al encenderlo, vuelve).
- [x] Escenario 3, compartir apagado: H sale en el ranking y su desglose da 200; su cuadrante, el 404
  uniforme.
- [x] Escenario 4, compartir encendido con lo social apagado: O tiene `share_schedule = true` y da 404
  (`decideAccess` y `privacidad.json`).
- [x] Escenario 5, cambio de grupo en la siguiente consulta: `schedule-privacy.test.ts` y verificación B.5.

**Historia 3 (cuadrante de un amigo)**

- [x] Escenarios 1 a 4: los 6 elementos de arriba y `schedule.test.ts` con todos los casos `cuadrante`.
- [x] Escenario 5: matriz de arriba y `uniform-404.test.ts`.
- [x] Escenario 6: `schedule-privacy.test.ts` (la hora cambiada rige en la petición siguiente).

**Historia 4 (rankings)**

- [x] Escenarios 1 a 5: `ranking.test.ts` y `cups-privacy.test.ts`; aquí, miembros, oráculo y `total`.
- [x] Escenario 6, estado vacío: `social_screen_test.dart` ("Añade amigos").

**Requisitos funcionales**

- [x] FR-001 a FR-006 (amigos). Pero la lista de amigos de la app enseña la de otra cuenta (hallazgo 1).
- [x] FR-007 a FR-011 (privacidad): servidor, arriba.
- [x] FR-012 y FR-013 (cuadrante): arriba.
- [x] FR-014 a FR-019 (rankings). FR-017, sobre todo el OpenAPI (`cups-privacy.test.ts`). FR-019, de punta a
  punta (arriba).
- [x] FR-020 (pantallas): `accesibilidad_test.dart` (360 dp y 130 %, claro y oscuro, nombres de 30 y 100
  caracteres), goldens de Social, amigo, cuadrante y Privacidad, y `privacy_screen_test.dart` ("Qué ven tus
  amigos de ti"; la mutación ocupado → oculto se detecta).
- [x] FR-021 (cuerpo HTTP, no pantalla): el oráculo en bruto, aquí y en los tests.

**Criterios de éxito**

- [x] SC-001 y SC-003: arriba.
- [x] SC-002: bytes y cabeceras iguales; tiempos con un 0,8 % de diferencia (aquí y en `timing:404`).
- [x] SC-004: test de pasos en `add_friend_and_requests_test.dart`. El tiempo con una persona real queda en
  T029.
- [x] SC-005: `ranking-plan.test.ts` en verde; el banco del anual dio 229,6 ms
  (`verificacion.md`; no lo repetí). El tiempo en la app queda en T029.
- [x] SC-006: de punta a punta (arriba).

**Fuera de alcance:** ninguna ruta del OpenAPI de timeline, fotos, me gusta, comentarios, publicaciones ni
Google. No hay `google_sign_in` y el esquema no tiene `photo_key` ni `published_at`.

**Datos residuales en la app**

- [x] `shared_preferences`: `social_cache` se borra al cerrar sesión, al perderla en segundo plano y al
  apagar lo social. Comprobado por mutación: las de `endLostSession`, la época y guardar con lo social
  apagado se detectan.
- [x] drift: solo guarda la privacidad de los grupos propios, nada de otras personas.
- [x] Token de invitación: solo en memoria y se consume una vez.
- [ ] **Memoria: no se cumple** (hallazgo 1).
- [ ] Caché de perfil: carrera con una petición en vuelo (hallazgo 6, leve).

## Mutaciones (todas revertidas)

**API:** 10 aplicadas, 8 detectadas.

| Mutación | Resultado |
| :--- | :--- |
| `respondStrict` sin validar | detectada (7 tests) |
| Solicitud entrante de alguien con lo social apagado | detectada |
| `receivedOn` del cliente aceptado en `TaskCompletionInput` y usado en `normalize` | detectada |
| Revocar una invitación ajena | detectada |
| Sin purga de invitaciones | detectada |
| Sesión viva sin `revoked_at` | detectada |
| Aceptar una invitación sin gastarla | detectada |
| 404 con una cabecera de más | detectada |
| Desglose que ignora mi bloqueo con amistad aceptada | **no detectada** (hallazgo 4) |
| `normalize` con `input.receivedOn ?? …` sin tocar el esquema | inerte: Zod quita el campo antes de llegar |

**App:** 6 aplicadas, 5 detectadas.

| Mutación | Resultado |
| :--- | :--- |
| `endLostSession` sin borrar `social_cache` | detectada |
| `clear()` sin subir la época | detectada |
| El router no guarda el token | detectada |
| Guardar la lista con lo social apagado | detectada |
| Resumen de privacidad "Ocupado" → "Oculto" | detectada |
| `parseInviteToken` sin `!u.hasQuery` | **no detectada** (hallazgo 5) |

## Hallazgos

### 1. [grave] (repetido) La cuenta nueva ve en pantalla la lista de amigos, las solicitudes y el ranking de la anterior

**Bloquea el cierre.**

**Qué pasa.** `friendsListProvider`, `incomingRequestsCountProvider` y `friendRankingProvider` no son
`autoDispose`. Al pasar la sesión a anónima y después a otra cuenta, Riverpod 3 conserva el valor anterior en
`AsyncLoading` y en `AsyncError`. Las vistas lo pintan, porque usan el patrón `AsyncValue(value: final v?)` en
`friends_view.dart`, `ranking_view.dart` y `requests_screen.dart`, y la insignia usa `.value`.

**Consecuencia.** Con un PC compartido (cerrar sesión o caducar, y entrar con otra cuenta sin reiniciar la
app), la cuenta nueva ve:

- nombres, usuarios y "comparte su cuadrante" de los amigos de la anterior;
- sus solicitudes recibidas y enviadas, y el número de la insignia;
- su ranking: nombres, copas, rachas y la etiqueta "Tú" en la fila de la otra persona.

Lo ve mientras carga y, si su `GET /friends` o el ranking fallan (sin red justo después de entrar, 5xx o 429),
**indefinidamente y sin la marca de caducado** (`stale = false`). R6 y T018 prometen que "otra cuenta en el
mismo equipo no ve nada", y el principio II pide el mínimo dato ajeno en el dispositivo.

**Por qué es repetido.** Lo vigila la fila de T018 de `reglas-de-errores.md`, cuyo test
`al cambiar de cuenta en la misma app, la lista es la de la nueva` solo mira el estado final tras cargar, así
que no lo detectó. Es además la misma clase de error que el grave de la 006 (estado en memoria que sobrevive
a la sesión, fila del 2026-12-14).

**Cómo reproducirlo.** Test temporal (`zz_qa_residuo_test.dart`, copia en el scratchpad), con el montaje de
`social_providers_test.dart`:

1. Sesión `u1`: `GET /friends` devuelve `bea_de_u1` y 3 solicitudes recibidas.
2. `salir()`.
3. `cambiar(u2)`, con el `GET /friends` de u2 retenido y luego con un 500.

Salida:

```text
QA tras salir: … value=[bea_de_u1] | insignia=3
QA u2 cargando: isLoading=true value=[bea_de_u1] insignia=3
QA u2 tras fallo: hasError=true value=[bea_de_u1] stale=false insignia=3
```

**Esperado:** con la cuenta u2 no hay valor (cargando o error, sin datos) y la insignia vale 0. **Obtenido:**
la lista y el número de la cuenta u1. `friendRankingProvider` tiene el mismo mecanismo (familia no
`autoDispose` que mira `socialSessionProvider`).

**Guardia propuesto.** Un test en `social_providers_test.dart`, como el temporal pero con aserciones:

- tras `salir()` y con la nueva cuenta cargando, `friendsListProvider.value` es `null` y la insignia es 0;
- con un 500 o sin red, igual;
- lo mismo para `friendRankingProvider`.

Más un test de widget en `social_screen_test.dart`: tras cambiar de cuenta con la petición retenida, no hay
ningún texto de la cuenta anterior. Cómo arreglarlo lo decide Desarrollo; dos ideas:

- Que la instantánea lleve el dueño y que las vistas descarten la de otra cuenta.
- Que los providers sean `autoDispose` o familia por `userId`.

Ojo: `ref.invalidate` sobre el provider no basta si sigue enseñando el valor anterior al recargar; lo dirá el
test. Anotarlo en `reglas-de-errores.md`.

### 2. [medio] `docs/especificacion.md` quedó corrupta en T026 (`c9e92f3`)

**Qué pasa.**

- El `CREATE TABLE friend_invites` se corta en `CHECK (token_hash ~ '^[0-9a-f]{64}`.
- Detrás se duplican unas 165 líneas: §5.3 a §8 aparecen dos veces (líneas 487-652 y 653-818). El fichero
  pasa de 623 a 818 líneas.
- La segunda copia de **§5.5 es la antigua**: los elementos visibles salen sin id aleatorio y falta "Cómo
  quedó en la spec 008". Contradice a la primera.
- La constitución dice que §5.5 "manda en caso de duda".
- Parece el `$'` de un `String.replace` de JavaScript con el `$` de la expresión regular.

**Cómo verlo:** `grep -n "^### 5\.\|^## [678]" docs/especificacion.md`, o `wc -l` frente a
`git show main:docs/especificacion.md`.

**Esperado:** un único §5.2 a §8, con la tabla completa. **Obtenido:** secciones duplicadas y SQL roto.

**Guardia propuesto:** un paso de CI o un test (por ejemplo en `packages/contrato`) que falle si un
`docs/*.md` repite un encabezado `##` o `###` o deja un bloque ```` ``` ```` sin cerrar.

### 3. [leve] La página `/invitacion` promete algo que aún no existe

Dice "En Android, si tienes la app instalada, el enlace la abre directamente", pero T028 está abierta y la app
no declara App Links. Hasta T028 debería decir solo "pega este enlace".

### 4. [leve] `privacidad.json` → `acceso` no tiene el caso "amistad aceptada y lo bloqueé yo" para el cuadrante y el desglose

Quitar `!f.blockedByViewer` de la rama `cups` de `decideAccess` deja en verde `access.test.ts` y
`uniform-404.test.ts` (122 tests). Hoy ese estado no se alcanza por la API: bloquear borra la amistad bajo el
cerrojo de la pareja, y aceptar o solicitar con un bloqueo propio dan 409. Es solo defensa en profundidad.

**Guardia propuesto:** añadir el caso con `esperado: not_found` para `cups` y `schedule`.

### 5. [leve] El caso "consulta" del enlace de invitación no ejercita `!u.hasQuery`

El único caso con consulta (`/invitacion?token=…`) no tiene fragmento, así que lo rechaza `hasFragment`.
Quitar `!u.hasQuery` deja los 28 casos en verde. No es una fuga: el token sigue en el fragmento.

**Guardia propuesto:** el caso `https://taskillo.test/invitacion?x=1#<token>` → `null`.

### 6. [leve] Un `PATCH /me` de lo social que vuelve tras cerrar sesión reescribe el perfil en disco

`AuthRepository.updateSocialSettings` escribe `cache.write(user)` sin comprobar que la sesión sigue. Es el
mismo patrón que ya tenían `updateDisplayName` y `updateTimezone`, ahora también en la 008.

**Cómo reproducirlo.** Test temporal (`zz_qa_perfil_test.dart`, en el scratchpad):

1. PATCH retenido.
2. `clearLocal()` (cerrar sesión).
3. Se suelta el PATCH.

Salida: `perfil tras clearLocal: null` → `perfil cuando vuelve el PATCH: ana social=true`.

Queda el perfil propio (correo, nombre y zona) en disco tras cerrar sesión, hasta el siguiente inicio de
sesión. No es un dato de otra persona.

**Guardia propuesto:** un test de "PATCH en vuelo durante el cierre" en `session_controller_test.dart`, y
escribir la copia solo si la sesión sigue siendo la misma (como ya hace `refrescarPerfil`).

### 7. [leve] «Cannot use the Ref … after it has been disposed» (`auth_providers.dart:396`): carrera del test, anterior a la 008

- `sesionCaducada` asigna `state` tras varios `await` sin comprobar `ref.mounted`. La línea existe desde
  `c28a5bd` (spec 001).
- El test `si la renovación falla definitivamente…` espera un `Future.delayed(20 ms)` fijo. Con carga, la
  cadena (aviso, `clearLocal`, alarmas, renovación, borrados pendientes, widget) tarda más, la aserción falla,
  el `tearDown` desecha el contenedor y el `state =` posterior lanza ese mensaje.
- En producción el contenedor no se desecha: no tiene efecto. La 008 solo añade un `await` más (`clearSocial`,
  un `remove` de las preferencias).
- No lo reproduje en 9 pasadas sin carga ni en 6 con carga.
- Los otros dos tests intermitentes (presupuesto de 300 ms y arrendamiento) son de tiempo real y la 008 no
  los toca.

**Guardia propuesto:** esperar al estado con un `Completer` o un `listen` en vez de 20 ms fijos, y un
`if (!ref.mounted) return;` antes de cada `state =` tras un `await` en `SessionController`.

### 8. [leve] `verificacion.md` cita 7 cuentas de prueba en la base de desarrollo; hay 18

Son las de los sufijos `_peru7`, `_pfbht`, `_pifkq`, `_pin9c`, `_pixpg` y `_pj410`, todas del 2026-12-16. No
llegan a nada que se despliegue: el volumen local de Docker no se despliega, `deploy/` y `drizzle/` no tienen
semillas, producción va a Neon solo con migraciones, y `git grep` solo las encuentra en `verificacion.md`.

**Propuesta:** corregir la lista o borrarlas con
`DELETE FROM users WHERE username ~ '^[a-z]+_p[a-z0-9]{4}$';` en la base de desarrollo.

## Residuos aceptados y observaciones (no son hallazgos)

- **Invitación tras apagar y encender lo social.** Una invitación creada antes vuelve a valer hasta caducar.
  Mientras lo social está apagado da el 404, como dice el contrato. Conviene dejarlo escrito en `decisiones.md`.
- **Detectar un bloqueo con otra cuenta.** El bloqueado puede saber que lo bloquearon si busca desde una
  segunda cuenta. Es inherente a cualquier bloqueo; está limitado por los topes de registro.
- **"Copiar enlace".** El token pasa al portapapeles del sistema (en Windows, también al historial y la
  nube si están activos). Es el supuesto 5 de `decisiones.md`; el enlace es de un uso y caduca a los 7 días.
- **Deuda S2.** `/sync/*` acepta tokens de una familia revocada hasta 15 minutos (comprobado); lo social no.

## Documentación y condiciones abiertas

- Al día:
  - `CLAUDE.md` (sección de la 008);
  - `deploy/README.md` (`RANKING_LATE_DAYS`, `ANDROID_APP_LINK_SHA256`, la 0007 y la API antes que la app);
  - `docker-compose.yml` y `.env.example` (las dos variables);
  - `deploy/docker-compose.prod.yml` (lee el `.env`);
  - `specs/README.md`.
- `docs/especificacion.md`: ver el hallazgo 2.
- T028 (App Links) está bien anotada como abierta en `tasks.md`, `CLAUDE.md`, `deploy/README.md` y
  `verificacion.md`, salvo la página del hallazgo 3.
- T029 (móvil real, escenarios A, E e I, recorrido a mano y SC-004/SC-005 en la app) y `/security-audit` en
  modo guía antes de desplegar siguen abiertas y anotadas.
- Guardias nuevas: todas las de los bloques 1 a 4 y sus correcciones están en `reglas-de-errores.md`. Las
  marcas `cableado:` de los providers sociales están y `cableado_test` vigila `socialSessionProvider`.
  Falta la del hallazgo 1.
