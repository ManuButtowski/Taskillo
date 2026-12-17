# Spec 008 · verificación por Desarrollo (T027)

Fecha: 2026-12-16. Rama `008-social-y-privacidad`. Entorno: Windows 11, Docker 29.9.3, PostgreSQL 16
(`docker compose`, :5433), API reconstruida con `docker compose up -d --build api` (migraciones hasta la
0007 aplicadas con `pnpm db:migrate`), Mailpit para los códigos de registro.

Resumen: **API comprobada de punta a punta (A, B, C, D, G, H e I.1–I.2, más F y SC-002) sin fallos.**
La app se ha comprobado con sus tests de widget y goldens. **No** se ha recorrido a mano en Windows ni en
el emulador: queda para Manuel con T029 (ver "Lo que queda").

## Cómo se ha probado

- **Escenarios A a D, H e I contra la API en Docker:** con scripts temporales de Node que no están en el
  repositorio. Crean cuentas de prueba (`ana_…`, `beto_…`, `caro_…` y `dani_…` por el registro real con
  el código de Mailpit; `eva_…`, `fede_…` y `gema_…` por SQL, por el límite de 10 registros por IP y
  hora) y siembran grupos, tareas y completados por `psql`. La lista completa de las 18 cuentas y cómo
  borrarlas está en "Lo que queda".
- **Cuerpos:** se leen **en bruto** (`res.text()`), nunca como pantalla.
- **Oráculo:** los textos privados se sembraron con la marca `SECRETO`; se busca en todo el cuerpo,
  sin distinguir mayúsculas.
- **Ids de las respuestas:** cada UUID del cuerpo se busca en `users`, `tasks`, `task_groups` y
  `task_completions`.
- **Script de G en el repositorio:** `apps/api/scripts/timing-404.ts`
  (`pnpm --filter api timing:404`; `TIMING_N` cambia el número de peticiones).

## A. Amigos

| Paso | Resultado |
| :--- | :--- |
| A.1 solicitar con lo social apagado | 403 `social_disabled` |
| A.3 buscar por nombre | 200 con `username`, `displayName` y `relation: none`; sin id ni correo en el cuerpo |
| A.4 solicitud y aceptación | la ve el destinatario; tras aceptar, los dos en `friends` |
| A.5 solicitudes cruzadas a la vez | 200/200 y una sola fila `accepted` |
| A.6 rechazo | la lista `outgoing` del que solicita es idéntica byte a byte antes y después |
| A.7 eliminar | desaparece de las dos listas |

## B. Privacidad del cuadrante (SC-001, SC-003)

Beto con Deporte (visible), Médico (no visible, BUSY), Pareja (no visible, HIDDEN) y una tarea sin grupo.

| Paso | Resultado |
| :--- | :--- |
| B.2 | `08:00 Correr`, `10:00 OCUPADO` y `12:00 OCUPADO`; Pareja no aparece |
| B.3 oráculo | ninguna marca `SECRETO` en el cuerpo; 3 ids en el cuerpo y 0 en la base; sin id de beto, zona ni correo |
| B.4 | dos peticiones seguidas dan ids distintos |
| B.5 | Deporte pasa a no visible por `PATCH /groups/{id}/privacy`: la siguiente consulta lo da como OCUPADO |
| B.6 | compartir apagado y lo social apagado dan el **mismo 404, byte a byte, que un id inexistente**; con lo social apagado, beto sale de la lista y del ranking de ana (SC-003) |

## C. Rankings (SC-006)

| Paso | Resultado |
| :--- | :--- |
| C.2 | `1.beto=5`, `2.ana=3` y `2.caro=3`: los empates comparten posición; cada entrada lleva su racha |
| C.3 | desglose `total 5`, el grupo visible con 3 y `others 2`; ni el nombre ni el título del grupo privado |
| C.4 FR-019 | un completado con `received_on = cup_date + 8` deja de contar: beto pasa de 5 a 4 copas |

## D. Bloqueo y enumeración (SC-002)

| Paso | Resultado |
| :--- | :--- |
| D.2 | buscar a quien me bloqueó, a un inexistente y a uno con lo social apagado da el mismo SHA-256 (`9e74de262610…`) y 57 B |
| D.1 | la bloqueada recibe el mismo 404 al solicitar, en el cuadrante y en el desglose; quien la bloqueó desaparece de su lista |
| D.3 | `200,404,…,200,404,429`: la undécima búsqueda en un minuto da 429, exista el nombre o no |

En la primera pasada, D.3 dio el 429 en la novena petición. La causa es que el límite `socialLookup`
(R10) cuenta también las solicitudes, vistas previas y aceptaciones del mismo minuto, como está
previsto. Repetida con la ventana vacía, da lo esperado.

## E. App sin conexión y datos residuales (R6)

No se ha recorrido a mano (ver "Lo que queda"). Lo cubren estos tests de la app, que pasan:

- `test/features/social/social_cache_test.dart` y `social_providers_test.dart`: la copia
  `social_cache` se borra al cerrar sesión, al perderla y al apagar lo social, y no pasa de una cuenta
  a otra.
- `test/features/auth/session_controller_test.dart` y `test/core/wiring_test.dart`.
- `test/background/background_tasks_test.dart`.
- Las pantallas sociales con "Sin conexión · actualizado el …" y "Necesitas conexión" (tests de
  widget de T022 a T024).

## F. Rendimiento (SC-005)

`pnpm --filter api bench:ranking` (base de tests; 201 miembros, 366 825 completados, rachas de 365 días):

| Periodo | Mediana | p95 | Presupuesto |
| :--- | ---: | ---: | ---: |
| Semana | 159,5 ms | 175,3 ms | 500 ms |
| Mes | 164,7 ms | 180,0 ms | 500 ms |
| Año | 229,6 ms | 266,2 ms | 500 ms |

Lo medido es solo el servidor; los 2 s de SC-005 incluyen además la red y el pintado. Queda por
medir con la app en Windows y en el emulador (T029).

## G. Tiempos del 404 (SC-002)

`pnpm --filter api timing:404`: app real en el proceso con el suelo de 50 ms, sin límites de
frecuencia, 200 peticiones por caso y ruta, alternadas. Cada respuesta se comprueba como el 404
uniforme, byte a byte.

| Ruta | Casos | Medianas | p90 | Diferencia máx. |
| :--- | :--- | :--- | :--- | ---: |
| `POST /social/lookup` | no existe, apagado, bloqueado | 62,4–62,5 ms | 63,3–63,8 ms | 0,8 % |
| `POST /invites/preview` | no existe, apagado, bloqueado | 62,2–62,5 ms | 63,4–63,6 ms | 0,3 % |
| `GET /friends/{id}/schedule` | no existe, apagado, bloqueado, no amigo | 62,3–62,4 ms | 63,2–63,6 ms | 0,6 % |
| `GET /friends/{id}/cups` | no existe, apagado, bloqueado, no amigo | 62,4–62,6 ms | 63,3–63,5 ms | 0,4 % |

Peor diferencia: **0,8 %**, dentro del objetivo de ±10 %.

## H. Pruebas adversarias (research R14), en lo posible desde aquí

| Punto R14 | Resultado |
| :--- | :--- |
| 1 Enumeración | D.2 y D.3, más la matriz `uniform-404.test.ts` de la batería |
| 2 Temporización | G |
| 3 IDOR | `PATCH /groups/{ajeno}/privacy`: 404 uniforme y el grupo no cambia. Revocar la invitación de otro: 204 y la invitación sigue viva. Aceptar una solicitud que no es para mí: 404 y sigue `pending`. Cuadrante y desglose de quien no es amigo: 404 uniforme |
| 4 Bloqueo | la bloqueada no puede ver ni usar una invitación vieja de quien la bloqueó (404/404); al solicitar recibe 404 y quien bloquea no recibe nada; quien bloquea la ve en `GET /blocks`; bloquear de vuelta da 204 como con cualquiera |
| 5 Amigo eliminado | la consulta siguiente al borrado da 404 y la persona sale del ranking |
| 6 Cambios entre consultas | BUSY → HIDDEN → visible en tres consultas seguidas: 1, 0 y 1 elementos, sin la marca hasta que es visible |
| 7 Oráculo | B.3 y C.3, más `privacidad.json` y `strict-response.test.ts` de la batería |
| 8 Datos residuales en la app | por tests (E); falta leer `shared_preferences` en un dispositivo |
| 9 Logs | en `docker compose logs api` no aparece ningún token de invitación ni los nombres buscados |

En la primera versión del script, H.4 bloqueaba sin relación previa y la API no hacía nada (y daba
204). Es lo que dice el contrato ("Sin relación, no hace nada"): el error estaba en el script. Con
una solicitud previa, todo sale bien.

La auditoría de privacidad completa de la Fase 4 (con Opus) sigue siendo la revisión de cierre de QA.

## I. Enlace de invitación

| Paso | Resultado |
| :--- | :--- |
| I.1 | `POST /invites` devuelve `http://localhost:3000/invitacion#<token>` (token de 43 caracteres). `GET /invitacion` es genérica, sin el nombre de quien invita. En la base solo está el hash SHA-256 del token, nunca el token. El token no sale en el log de la API |
| I.2 | la vista previa muestra a quien invita; aceptar crea la amistad; reutilizar la invitación y usar una revocada dan el 404 uniforme |
| I.3 | no aplica: la app no declara App Links (T028 abierta, abajo) |

## SC-004 (solicitud en menos de 30 s desde la lista de amigos)

Comprobado por el test de widget de `test/features/social/add_friend_and_requests_test.dart`: desde
Amigos, la solicitud se envía con 4 gestos (Añadir amigo, escribir el nombre, Buscar y Enviar
solicitud). El tiempo real con una persona queda para T029.

## Lo que queda

- **T028, App Links de Android (condición abierta).**
  - **Hecho:** el servidor sirve `/.well-known/assetlinks.json` cuando `ANDROID_APP_LINK_SHA256`
    tiene valor.
  - **Falta en la app:** el `intent-filter` con `autoVerify` para `https://<dominio>/invitacion`.
  - **Falta además** un canal nativo que pase el enlace a Flutter. `flutter_deeplinking_enabled` está a
    `false` para que los URI `taskillo://` del widget no lleguen a `go_router`, así que no basta con
    declarar el filtro.
  - **Hace falta:** el dominio definitivo de la API y la huella SHA-256 del keystore de release.
  - **Mientras tanto:** el enlace se abre en el navegador (página genérica) y se pega en Añadir amigo.
- **T029 (Manuel).**
  - Escenarios A, E e I con el móvil real.
  - Recorrido a mano en Windows y en el emulador con dos cuentas: pantallas en claro y oscuro,
    compacto y amplio, y E.1–E.3 leyendo `shared_preferences`.
  - Tiempo del ranking anual en la app (SC-005).
  - `/security-audit` en modo guía antes de desplegar la 008.
- **Base local de la app en este PC.**
  - **Qué pasó:** al intentar apartar `%APPDATA%\dev.devkomp\taskillo` para probar la app sin tocar la
    sesión de Manuel, la virtualización MSIX del proceso de Claude mezclaba dos copias de
    `taskillo.sqlite`.
  - **Qué quedó:** en la ubicación real está ahora la copia del 16-12 a las 13:15 (la que usaban las
    ejecuciones lanzadas desde Claude), en lugar de la del 15-12.
  - **Sin cambios:** la sesión (`flutter_secure_storage.dat`) y las preferencias.
  - **Riesgo:** es la caché de la API local y se rehace al sincronizar. Si algo no cuadra, cerrar
    sesión y volver a entrar.
- **Cuentas de prueba en la base de desarrollo** (no en la de tests). *(Corregido tras el QA de cierre,
  hallazgo 8: la primera versión citaba 7; son 18, de todas las pasadas de los scripts, incluidas las
  que fallaron a medias.)* Todas con la contraseña de los tests de la API
  (`apps/api/test/support/accounts.ts`):
  - `ana_`, `beto_`, `caro_` y `dani_` con los sufijos `peru7` y `pfbht` (8 cuentas);
  - `eva_` y `fede_` con `pifkq`, `pin9c`, `pixpg` y `pj410` (8 cuentas);
  - `gema_pin9c` y `gema_pj410`.

  No llegan a nada que se despliegue: viven solo en el volumen local de Docker. Se pueden reutilizar en
  T029 o borrar. Para borrarlas (no se ha ejecutado; borra en cascada sus grupos, tareas, completados,
  amistades, bloqueos e invitaciones), desde la raíz con `docker compose up -d postgres`:

  ```bash
  docker compose exec -T postgres psql -U taskillo -d taskillo -c "DELETE FROM users WHERE username IN (
    'ana_peru7','beto_peru7','caro_peru7','dani_peru7','ana_pfbht','beto_pfbht','caro_pfbht','dani_pfbht',
    'eva_pifkq','eva_pin9c','eva_pixpg','eva_pj410','fede_pifkq','fede_pin9c','fede_pixpg','fede_pj410',
    'gema_pin9c','gema_pj410');"
  ```

  Con la lista explícita, no con una expresión regular, para no borrar por error una cuenta real con un
  nombre parecido. Debe responder `DELETE 18`.

## Batería completa (al cerrar el bloque 6)

| Comando | Resultado |
| :--- | :--- |
| `pnpm typecheck` | sin errores |
| `pnpm test` | 70 ficheros, 1663 tests, todo en verde |
| `pnpm build` | correcto |
| `flutter analyze` | No issues found |
| `flutter test --exclude-tags golden` | 2018 en verde |
| `scripts/goldens.sh --check` | 59 en verde |

**Intermitencias bajo carga, para QA.** Con `scripts/goldens.sh` corriendo a la vez en Docker, dos
pasadas de `flutter test` fallaron en tests distintos, y los tres pasan solos y en la batería con la
máquina libre:

- `cross_isolate_lease_test` («un bloqueo inmediato de la base…»).
- `stats_rendimiento_test` (presupuesto de 300 ms).
- `session_controller_test` («si la renovación falla definitivamente, la sesión pasa a anónima»). Este
  muestra además `Cannot use the Ref of NotifierProvider<SessionController…> after it has been disposed`
  en `SessionController.sesionCaducada` (`auth_providers.dart:396`), a la vuelta de la renovación con
  arrendamiento. Parece una carrera previa a la 008: se asigna `state` tras una espera sin comprobar
  `ref.mounted`. *(Corregido tras el QA de cierre, hallazgo 7: `sesionCaducada` comprueba `ref.mounted`
  tras cada espera y el test espera al estado en vez de 20 ms fijos.)*
