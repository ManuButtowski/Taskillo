# QA 008-social-y-privacidad · cierre, segunda revisión · 2026-12-17

**Resultado:** PASS

Revisión hecha con Opus, solo de lo corregido tras el FAIL de `qa-cierre.md`: commits `624288f` a `32cb207`
de la rama `008-social-y-privacidad`.

- Los ocho hallazgos están corregidos y, salvo un detalle del 6, cada guardia nueva falla cuando se quita la
  protección.
- La privacidad del servidor sigue igual que en la primera auditoría.
- La batería completa está en verde.
- Queda un hallazgo leve que no bloquea: la parte del hallazgo 6 que toca al controlador funciona, pero
  ningún test la vigila.

Estado al terminar:

- Árbol limpio (solo `.claude/settings.json`, que no es mío).
- Todas las mutaciones, revertidas con `git checkout`.
- Los tests temporales, borrados.
- Las 8 cuentas que creé (`*_q84185`), borradas de la base de desarrollo; la novena (D) la borra el propio
  script.

## Tests ejecutados

Con la máquina libre y todo en serie, sin goldens en paralelo.

| Comando | Resultado |
| :--- | :--- |
| `pnpm typecheck` | sin errores |
| `pnpm test` (PostgreSQL 16 real) | 71 ficheros, **1670 aprobados**, 0 fallidos (incluye el nuevo `docs.test.ts`) |
| `pnpm build` | correcto |
| `pnpm contrato` | sin diferencias en `openapi.json` |
| `pnpm db:generate` | "No schema changes, nothing to migrate" |
| `flutter pub get`, `dart run swagger_parser`, `dart run build_runner build` | `git status` sin diferencias |
| `flutter analyze` | No issues found |
| `flutter test --exclude-tags golden` | **2028 aprobados**, 0 fallidos |
| `scripts/goldens.sh --check` | 59 aprobados |
| `./gradlew :app:testDebugUnitTest` | BUILD SUCCESSFUL: 38 tests, 0 fallos |

## Comprobación de cada hallazgo

### Hallazgo 1 (grave, repetido): resuelto

**El cambio.** Cada dato social de la red sale de una fuente `…SourceProvider`, que es `autoDispose` y lleva
el usuario en la clave. El provider público solo mira la fuente de la sesión actual (`_deLaSesion`). Además:

- `_sesionDe` lanza el error de sesión si la fuente ya no es de la sesión actual;
- `selectedFriendProvider` vuelve a `null` al cambiar de usuario.

**Reproducción con el escenario del FAIL.** Test temporal `zz_qa2_test.dart`: la versión ampliada del
`zz_qa_residuo_test.dart` anterior, con los providers reales, solo el adaptador HTTP falso y una sesión
controlable. Ya está borrado. La salida es esta:

```text
QA2 u1:          lista=[bea_de_u1] insignia=3 cups=9 cuadrante=2031-03-02 invites=1 blocks=[bloq_de_u1]
QA2 sin sesión:  lista=null insignia=0 ranking=null cups=null cuadrante=null invites=null blocks=null
QA2 u2 cargando: lista=null insignia=0 ranking=null cups=null cuadrante=null invites=null blocks=null
QA2 u2 error:    lista=null insignia=0 ranking=null cups=null cuadrante=null invites=null blocks=null
```

Abarca `friendsListProvider`, `incomingRequestsCountProvider` (la insignia), `friendCupsProvider`,
`friendScheduleProvider`, `invitesProvider` y `blocksProvider`. `friendRankingProvider` lo cubre el test del
repositorio y, con el cambio directo, también el mío.

**Pruebas añadidas.**

- **Carrera.** Las peticiones de u1 (`/friends`, `/blocks` y `/cups`) siguen en vuelo cuando la sesión pasa a
  anónima y después a u2. La traza confirma que se envían como u1 y vuelven tras el cambio. Resultado: u2 ve
  solo su propio error, la insignia vale 0 y en las preferencias no queda nada de u1.
- **Cambio directo de u1 a u2 sin red, con la copia de u1 en disco.** La lista y el ranking dan
  `AsyncError(network)` sin valor: no se usa la copia de u1.
- **Amigo abierto en ancho amplio.** Vuelve a `null` tras salir y tras cambiar de cuenta. El detalle lee
  `friendsListProvider`, que ya no tiene valor de la cuenta anterior.
- **Estado de widgets fuera de Riverpod**: el enlace creado en Añadir amigo y el resultado de la búsqueda. Al
  cerrar sesión, el router manda a `/entrar`, fuera del `StatefulShellRoute`, así que el armazón y sus pantallas
  se desechan.

**Repaso de los providers sociales.** No queda ninguno que guarde datos de otra persona fuera de una fuente con
el dueño en la clave:

- `pendingInviteProvider` guarda a propósito el token entre el enlace y el inicio de sesión, y se consume una
  vez.
- `rankingOffsetProvider`, `RankingPeriodChoice` y `socialSegmentProvider` solo guardan qué periodo o segmento
  se ve (ver observaciones).

**Mutaciones** (todas revertidas):

| Mutación | Resultado |
| :--- | :--- |
| Quitar el dueño de la clave: `source('actual')` y `_sesionDe` sin comparar el usuario | detectada: `cambio directo de cuenta, sin pasar por anónima` y el test de widget |
| `_deLaSesion` devuelve el último valor si la cuenta nueva carga o falla | detectada por el test de widget `cambio de cuenta: nada de la anterior, cargando ni con error` («Found 1 widget with text containing DeU1»), ejecutado aislado para que no lo contaminen otros tests |
| `SelectedFriend.build` sin vigilar la sesión | detectada: `el amigo abierto en la columna derecha no pasa a otra cuenta` |

La fila nueva de `reglas-de-errores.md` (2026-12-17, repetido) está escrita.

### Hallazgo 2 (medio): resuelto

**El documento.** `git diff main -- docs/especificacion.md` solo trae cambios de la 008, sin pérdidas ni
duplicados (623 → 663 líneas):

- `received_on`;
- `friendships` con `declined` y `accepted_at`;
- `user_blocks`;
- `friend_invites`, completa;
- la nota «Lo social (spec 008)»;
- el id aleatorio en los elementos visibles;
- un único §5.5, con «Cómo quedó en la spec 008».

**Contra la migración 0007.** `friend_invites` coincide: CHECK del hash `^[0-9a-f]{64}$`, `UNIQUE`,
`expires_at > created_at`, `used_by IS NULL OR used_at IS NOT NULL`, `ON DELETE CASCADE` y `SET NULL`, y el
índice parcial. También coinciden `friendships` (CHECK de estado, `accepted_at` y `uq_friendships_pair`) y
`user_blocks`.

**La guardia** (`apps/api/test/docs.test.ts`) falla en los dos casos:

- Con la copia rota de `9947239`, falla por `bloqueAbierto: true`.
- Con el documento bueno y §5.5 añadido otra vez al final, falla con
  `repetidos: ["### 5.5. Reglas de privacidad en el backend …"]`.

### Hallazgos 3 a 8: resueltos

**3. Página `/invitacion`.** La API está recompilada en Docker. La página ya no promete que el enlace abra la
app en Android: dice «Si aún no tienes la app, instálala y crea tu cuenta antes de pegar el enlace». El test de
`invites.test.ts` prohíbe `abre directamente|se abre en la app`.

**4. Caso 5d de `privacidad.json`.** Hay un caso `schedule` y otro `cups` con `esperado: not_found`.

- Los lee la API (`access.test.ts` en la unidad y por HTTP).
- La app solo lee el apartado `clasificacion` (`classify_test.dart`): no decide el acceso, así que es lo
  correcto.
- Quitar `!f.blockedByViewer` en `cups` se detecta (2 fallos). Quitarlo en `schedule`, también (2 fallos).

**5. `parseInviteToken`.** Hay un caso `?x=1#<token>`. La mutación `!u.hasQuery` → `true` se detecta
(`rechaza consulta y fragmento a la vez`).

**6. PATCH /me en vuelo.** Funciona en las dos capas:

- **Repositorio.** `AuthRepository` lleva una época que sube en `clearLocal`. Quitar `_localEpoch++` se
  detecta en los tres tests (nombre, zona y ajustes sociales).
- **Controlador.** `cambiarNombre`, `cambiarZonaHoraria` y `cambiarAjustesSociales` solo aplican la respuesta
  con `_mismaSesion`. Lo comprobé con un test temporal: PATCH retenido, `cerrarSesion()` y después se suelta el
  PATCH. En los tres casos queda `SessionAnonymous`, sin perfil en disco.
- **Pero ningún test del repositorio vigila el controlador:** ver el hallazgo leve 1.

**7. `sesionCaducada`.** Comprueba `ref.mounted` tras cada espera, y su test espera al estado en vez de 20 ms
fijos. Quitar las seis comprobaciones se detecta: `sesionCaducada con el contenedor desechado a mitad no usa el
Ref`.

**8. `verificacion.md`.** Lista las 18 cuentas y da el comando de borrado. Comprobado en la base de desarrollo,
solo con SELECT (el `DELETE` no lo ejecuté):

- la lista explícita del comando da 18;
- la expresión `^[a-z]+_p[a-z0-9]{4}$` también da 18.

**Residuo de la invitación vieja.** Está anotado en `decisiones.md` como decisión del coordinador.

## Muestreo adversarial contra la API (Docker, código de la rama)

**Montaje.**

- Imagen reconstruida con `docker compose up --build -d api`.
- Mismo script que en la primera revisión:
  `C:\Users\Manuel\AppData\Local\Temp\claude\s\832613898253\scratchpad\adv\adv.mjs`, con el sufijo `q84185`.
- Salida en `adv\out2.txt` y log de la API en `adv\apilog2.txt`.
- Para reproducirlo, con `docker compose up -d`: `node adv.mjs`.

**Resultado: 122 OK, como en la primera vuelta.** Las tres líneas `FAIL` son las mismas expectativas erróneas
del script que ya se revisaron entonces:

- son 6 elementos, porque el grupo borrado sale como `OCUPADO`;
- la fila es la amistad A-O de la preparación;
- `secreto` está en la nota de una tarea propia de A.

El `diff` contra `out1.txt` solo cambia fechas, tiempos y el `content-length` de la página (el texto nuevo).

| Prueba | Resultado |
| :--- | :--- |
| 404 uniforme: cuadrante, desglose y aceptar | Mismo estado, cabeceras y bytes en los 10 u 11 casos: inexistente, mayúsculas, mal formado, inyección, ex amigo, me bloquea, apagado, sin relación, yo y bloqueado por mí. Medianas de tiempo: 52,0, 51,9, 52,2 y 52,5 ms |
| Cuadrante y desglose | Oráculo limpio, también en `2100-12-31` y `2000-01-01`: ni `HIDDEN`, ni ids reales, ni textos `SECRETO`. Ranking y desglose sin datos de X, K, M, O ni S |
| Invitaciones | Iguales en bytes al token inexistente si están usadas, revocadas, con el invitador apagado o que me bloqueó, o con la cuenta borrada. La página es estática y no refleja nada |
| Sesión viva tras `logout-all` | 401 en las 9 rutas sociales; `DELETE` no borra |
| Logs | 235 líneas, todas `request`. Ningún 5xx, ninguna cadena de 43 caracteres, ningún `secreto` ni correo |

## Criterios de aceptación

- [x] Los criterios de la primera revisión (Historias 1 a 4, FR-001 a FR-021 y SC-001 a SC-006) siguen
  cumpliéndose: muestreo adversarial y batería completa.
- [x] FR-001 a FR-006 en la app y R6/T018 («otra cuenta en el mismo equipo no ve nada»): ahora también en
  memoria, mientras carga, con error y sin red (hallazgo 1).
- [x] Datos residuales en la app, en memoria: se cumple.
- [x] Caché de perfil con una petición en vuelo: se cumple (hallazgo 6).

## Hallazgos

1. **[leve]** El controlador no reabre la sesión con un PATCH /me en vuelo, pero ningún test lo vigila.
   - **Qué pasa.** La fila del hallazgo 6 en `reglas-de-errores.md` dice que «el controlador solo aplica la
     respuesta si sigue la misma sesión (`_mismaSesion`)». Su guardia, `auth_repository_test.dart`, solo
     prueba la copia en disco.
   - **Pasos para reproducirlo.**
     1. En `apps/app/lib/features/auth/auth_providers.dart`, quita `if (_mismaSesion(antes, user))` de
        `cambiarNombre`, `cambiarZonaHoraria` y `cambiarAjustesSociales` (líneas 302, 310 y 325).
     2. Ejecuta
        `flutter test test/features/auth test/core/wiring_test.dart test/features/profile`.
   - **Esperado y obtenido.**
     - Esperado: algún test falla.
     - Obtenido: 225 aprobados.
     - Con mi test temporal (PATCH retenido, `cerrarSesion()` y soltar), la mutación deja `SessionActive` sin
       tokens; sin la mutación queda `SessionAnonymous`.
   - **Efecto si alguien lo quita.** Se vería el armazón con la sesión cerrada hasta el primer 401. Hoy el
     código está bien, así que no bloquea.
   - **Guardia propuesto.** Llevar a `session_controller_test.dart` el test temporal, hecho con su propio
     montaje:
     1. Un bucle con las tres acciones (nombre, zona y ajustes sociales).
     2. El PATCH, retenido con un `Completer`.
     3. `await ctl().cerrarSesion()`.
     4. Soltar el PATCH.
     5. `expect(estado(), isA<SessionAnonymous>())` y `expect(cache.user, isNull)`.

     Después, añadirlo a la fila del hallazgo 6.

## Observaciones (no son hallazgos)

- **Estado de interfaz no ligado a la cuenta.** `rankingOffsetProvider`, `RankingPeriodChoice` y
  `socialSegmentProvider` no dependen del usuario. La cuenta nueva abre Social con el segmento y el periodo que
  miraba la anterior (por ejemplo, «mes, -3»). No es un dato de otra persona.
- **Índices.** `docs/especificacion.md` no recoge `idx_friendships_requester` ni `idx_friendships_addressee`
  de la 0007. Son de rendimiento y no cambian el modelo.
- **Otras cuentas en la base de desarrollo.** Quedan cuentas `qa*`, `u*`, `prueba*`, etc. de specs anteriores.
  No son de la 008 ni se despliegan.
- **Siguen abiertos**, como en la primera revisión: T028 (App Links), T029 (móvil real) y `/security-audit` en
  modo guía antes de desplegar.
