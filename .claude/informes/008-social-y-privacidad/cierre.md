# Cierre · 008-social-y-privacidad · 2026-12-17

**Veredicto: cerrada con condiciones.**

- La auditoría de privacidad de la Fase 4 (QA con Opus) dio FAIL en la primera vuelta (`qa-cierre.md`: un
  hallazgo grave y repetido, un medio y seis leves) y PASS en la segunda (`qa-cierre-segunda-revision.md`).
- El único hallazgo leve de la segunda revisión (ningún test vigilaba `_mismaSesion` en el controlador) está
  corregido en `a972297`: test en `apps/app/test/features/auth/session_controller_test.dart` (bucle con
  nombre, zona y ajustes sociales; PATCH retenido, sesión perdida, PATCH suelto, sesión anónima y sin perfil en
  disco), visto fallar sin la comprobación y anotado en la fila del hallazgo 6 de `reglas-de-errores.md`. El
  mismo commit añade a `docs/especificacion.md` los índices de `friendships` que faltaban (observación de QA).
  Comprobado por el Director: `flutter test test/features/auth`, 166 aprobados.
- Bloques 1 a 4 `[QA]` en PASS (`qa-bloque-1.md` a `qa-bloque-4.md`); sus hallazgos medios y casi todos los
  leves se corrigieron en `18d8b08`, `99e9896`, `bd58946` y `18fc3d1`.
- Batería completa de la segunda revisión: API 1670 tests en 71 ficheros, app 2028 (sin goldens), goldens 59,
  Kotlin 38; `typecheck`, `build`, `analyze`, contrato, modelos generados, drift y `db:generate` al día.

Las condiciones abiertas (abajo) son de entorno y de Manuel: no hay código pendiente que bloquee el PR a
`main`, pero **la 008 no se despliega** hasta cumplir las de "Antes de desplegar".

## Qué se entrega

### Por historia

| Historia | Entregado | Evidencia |
| :--- | :--- | :--- |
| US1 Tener amigos | Búsqueda exacta (`POST /social/lookup`), solicitudes, aceptar, rechazar sin aviso, eliminar, bloquear y desbloquear, invitaciones por enlace (un uso, 7 días, 5 activas, token en el fragmento y solo su hash en la base). Pantallas Amigos, Añadir amigo, Solicitudes e insignia en la pestaña Social | `friendships.test.ts`, `blocks.test.ts`, `invites.test.ts`, `uniform-404.test.ts`; verificación A, D e I.1–I.2; tests de widget de T022 y T023 |
| US2 Controlar mi privacidad | Interruptor social y compartir el cuadrante, apagados por defecto; visibilidad y modo `BUSY`/`HIDDEN` por grupo por `PATCH /groups/{id}/privacy`; pantalla Privacidad con "Qué ven tus amigos de ti" y Bloqueados; sección "Amigos" del editor de grupo | `me.test.ts`, `group-privacy.test.ts`, `schedule-privacy.test.ts`, `privacy_screen_test.dart`; verificación B.5–B.6 |
| US3 Cuadrante de un amigo | `GET /friends/{id}/schedule` filtrado en SQL, salida en lista blanca validada (`respondStrict`), ids aleatorios en cada petición; pantalla de solo lectura con bloques "OCUPADO" | `schedule.test.ts` (todos los casos `cuadrante` de `privacidad.json`), `strict-response.test.ts`, oráculo; verificación B; muestreo adversarial de QA (122 OK) |
| US4 Rankings entre amigos | Ranking semanal (lunes), mensual y anual con racha de cada uno, empates estables, FR-019 con `received_on`; desglose por grupo visible y "Otros"; estado vacío | `ranking.test.ts`, `cups-privacy.test.ts`, `streaks.test.ts` (casos de `rachas.json`), `ranking-plan.test.ts`; verificación C; `rendimiento.md` |

### Por requisito

| Requisito | Estado | Evidencia |
| :--- | :--- | :--- |
| FR-001 búsqueda exacta, inexistente = apagado | Cumple | `friendships.test.ts`; verificación D.2 (mismo SHA-256 y 57 B) |
| FR-002 enlace que caduca y se revoca | Cumple (en Android se pega el enlace hasta T028) | `invites.test.ts`; verificación I.1–I.2 |
| FR-003 rechazo sin aviso | Cumple | `outgoing` idéntica byte a byte (A.6) |
| FR-004 cruzadas → una amistad | Cumple | 20 rondas concurrentes en `friendships.test.ts`; A.5 |
| FR-005 eliminar y bloquear | Cumple | `blocks.test.ts`; D.1; H.4 |
| FR-006 listas en la app | Cumple | tests de widget de T022 y T023; hallazgo 1 del cierre corregido (nada de la cuenta anterior en memoria) |
| FR-007 interruptor apagado por defecto e invisibilidad | Cumple | `DEFAULT false`, `me.test.ts`, B.6 |
| FR-008 compartir independiente y subordinado | Cumple | `decideAccess` y `privacidad.json` → `acceso`; cuenta O del muestreo |
| FR-009 filtro en el servidor | Cumple | filtro en SQL, `respondStrict`, oráculo en bruto |
| FR-010 404 uniforme | Cumple | `socialNotFound`, `uniform-404.test.ts`, `not-found.test.ts` |
| FR-011 cambios en la siguiente consulta | Cumple | `schedule-privacy.test.ts`; H.6 |
| FR-012 cuadrante por tipo de grupo | Cumple | casos `cuadrante` y `clasificacion` (TS y Dart) |
| FR-013 ids de "OCUPADO" no relacionables | Cumple | UUID distintos por petición y ausentes de la base (B.3–B.4) |
| FR-014 ranking semanal, mensual y anual con racha | Cumple | `ranking.test.ts`; C.2 |
| FR-015 total con todas las copas | Cumple | `ranking.test.ts`; C.3 |
| FR-016 desglose visible + "Otros" | Cumple | `cups-privacy.test.ts` con oráculo |
| FR-017 sin ranking de grupos ajeno | Cumple | `cups-privacy.test.ts` sobre todo el OpenAPI |
| FR-018 empates estables | Cumple | `cups DESC, username ASC`, posiciones 1, 1, 3 en 10 consultas |
| FR-019 plazo de 7 días | Cumple | `received_on`, `RANKING_LATE_DAYS`; 7 cuenta, 8 no; C.4 |
| FR-020 pantallas y accesibilidad | Cumple en tests | `accesibilidad_test.dart` (360 dp, 130 %, claro y oscuro), goldens; recorrido a mano y TalkBack en T029 |
| FR-021 pruebas sobre el cuerpo HTTP | Cumple | oráculo `apps/api/test/social/oracle.ts` sobre el cuerpo en bruto |

### Criterios de éxito

| Criterio | Estado | Evidencia |
| :--- | :--- | :--- |
| SC-001 ningún dato oculto en ninguna respuesta | Cumple | oráculo en tests, verificación B.3 y C.3, muestreo de QA |
| SC-002 inexistente = sin permiso (contenido, tamaño, tiempo) | Cumple | bytes y cabeceras iguales; `timing:404` con 0,8 % de diferencia máxima |
| SC-003 apagar lo social rige en la siguiente consulta | Cumple | B.6 y `schedule-privacy.test.ts` |
| SC-004 solicitud en menos de 30 s | Cumple en test (4 gestos); **falta medirlo con una persona** (T029) | `add_friend_and_requests_test.dart` |
| SC-005 ranking de 200 amigos en menos de 2 s | Cumple en el servidor (anual 219–230 ms de mediana, presupuesto 500 ms); **falta medirlo en la app** (T029) | `rendimiento.md`, verificación F |
| SC-006 reloj atrasado más de 7 días no da posiciones | Cumple | de punta a punta en `ranking.test.ts` y en el muestreo de QA (10 días: 0 → 0; 6 días: 0 → 1) |

## Decisiones y supuestos corregidos

Detalle en `decisiones.md` y `research.md` (R0 a R15).

- **Columnas sociales "de la spec 002".** La spec suponía que la visibilidad y el modo de cada grupo ya
  existían; no era así. Las crea la migración `0007_social` (con `users.social_enabled`, `share_schedule`,
  `task_completions.received_on` y las tablas `friendships`, `user_blocks` y `friend_invites`). Corregido en
  "Key Entities" de `spec.md` y en `docs/especificacion.md` §5.2.
- **Ventana de 7 días de FR-019.** Se mantiene, configurable con `RANKING_LATE_DAYS` (0..60) sin desplegar
  código. Se mide con `received_on - cup_date` (día en que el servidor aplica el alta o el revivir) y vale
  para todos los miembros, también para uno mismo; las copas atrasadas siguen contando en las estadísticas
  personales. A revisar con uso real.
- **Bloqueo.** Tabla aparte, unilateral y silenciosa (no un estado de la amistad). Solo actúa si hay relación:
  si A bloquea a su amiga B, la amistad se borra y B ya no puede bloquear a A; si A desbloquea, B puede volver
  a solicitar. El bloqueo mutuo solo se da con una solicitud pendiente de por medio. Residuo aceptado, conforme
  a spec y contrato.
- **Invitación vieja que vuelve a valer.** Una invitación creada antes de apagar lo social vuelve a valer al
  encenderlo, hasta que caduca (7 días desde su creación) o se usa. Mientras lo social está apagado da el 404
  uniforme. Decisión del coordinador al cerrar (2026-12-17): se deja así (plazo corto, un solo uso, revocable a
  mano).
- **Grupos visibles con el mismo nombre.** La API los devuelve como entradas separadas en el desglose (agrupa
  por grupo sin exponer su id) y la pantalla del amigo (T024) los muestra separados, sin sumarlos por nombre; el total no cambia. No es una fuga.
- **Ventana de la racha en el ranking.** Cambia R4: 64 días de todos y, solo para quien llega al borde, el
  resto en una única consulta `LATERAL` por el índice (lo vigila `ranking-plan.test.ts`). Sin plan B.
- **Dudas para Manuel** (tabla de `decisiones.md`): se implementaron todos los valores por defecto (un uso,
  amistad directa al aceptar la invitación, sin zona del amigo, racha con todas las copas, "Copiar enlace" sin
  `share_plus`, desaparecer de las listas ajenas con lo social apagado, rechazo "sin respuesta", un bloque
  "OCUPADO" por tarea). Si Manuel cambia alguno, se planifica aparte.

## Condiciones abiertas

### Antes de desplegar la 008

1. **`/security-audit` en modo guía** sobre las rutas sociales (o incluir la 008 en la auditoría completa
   prevista antes del primer despliegue). Parte de T029.
2. **Despliegue en orden** (`deploy/README.md`): primero la API con la migración `0007` (`pnpm db:migrate`,
   nunca `push`), después la app. En el `.env` del VPS: `RANKING_LATE_DAYS` (por defecto 7) y, cuando exista,
   `ANDROID_APP_LINK_SHA256`.
3. Siguen en pie las condiciones generales del primer despliegue (T020 de la pasada de seguridad, correo de
   IONOS, T033 del pulido) y revisar `DAILY_CUP_CAP` (de la 007).

### T028, App Links de Android (abierta)

- Hecho: el servidor sirve `/.well-known/assetlinks.json` con `ANDROID_APP_LINK_SHA256`.
- Falta: el dominio de producción, la huella SHA-256 del keystore de release y, en la app, el `intent-filter`
  con `autoVerify` y un canal nativo que pase el enlace a Flutter (`flutter_deeplinking_enabled` está a
  `false` por los URI `taskillo://` del widget).
- Mientras tanto: el enlace abre una página genérica en el navegador y se pega en Añadir amigo ("Tengo una
  invitación"). La página ya no promete abrir la app.

### T029, de Manuel (abierta)

- Escenarios A, E e I de `quickstart.md` con el móvil real.
- Recorrido a mano en Windows y en Android con dos cuentas: pantallas en claro y oscuro, compacto y amplio,
  y E.1–E.3 leyendo `shared_preferences`.
- SC-004 con cronómetro y SC-005 (ranking anual) medidos en la app.
- TalkBack real en las pantallas sociales.
- Resultado en `.claude/informes/008-social-y-privacidad/verificacion-manual.md`.

### Cuentas de prueba en la base de desarrollo

Las 18 cuentas de la verificación (`ana_`, `beto_`, `caro_`, `dani_`, `eva_`, `fede_` y `gema_` con sus
sufijos) siguen en el volumen local de Docker; no llegan a nada que se despliegue. Se pueden reutilizar en
T029 o borrar con el comando de lista explícita de `verificacion.md` ("Lo que queda"; debe responder
`DELETE 18`). No se ha ejecutado. Quedan además cuentas `qa*`, `u*` y `prueba*` de specs anteriores.

### Base local de la app en el PC de Manuel

Durante T027 la virtualización MSIX mezcló dos copias de `taskillo.sqlite`; quedó la del 16-12. Es caché de la
API local: si algo no cuadra, cerrar sesión y volver a entrar (`verificacion.md`).

## Deuda técnica y residuos (leves, ninguno bloquea)

- **Deuda S2** (anterior): `/sync/*` acepta tokens de una familia revocada hasta 15 minutos. La 008 la cierra
  solo en las rutas sociales (`requireLiveSession`).
- **Estado de interfaz no ligado a la cuenta**: `rankingOffsetProvider`, `RankingPeriodChoice` y
  `socialSegmentProvider` conservan el periodo y el segmento que miraba la cuenta anterior. No es un dato de
  otra persona.
- **Modelos Dart más permisivos con enteros** (`_readJsonInteger`, QA del bloque 2, hallazgo 5): salida del
  generador, reproducible; sin acción salvo que Manuel quiera investigarlo.
- **Residuos de privacidad aceptados** (para la auditoría): el registro revela `username_taken` a quien tiene
  un código de correo válido (spec 001); un bloqueado puede deducir el bloqueo buscando desde otra cuenta; el
  token de "Copiar enlace" pasa por el portapapeles del sistema.
- **Tests intermitentes bajo carga** (`cross_isolate_lease_test`, `stats_rendimiento_test`): fallaron una vez
  con `goldens.sh` en paralelo; QA no lo reprodujo ni en la rama ni en `main`, y la 008 no toca su código. La
  carrera de `sesionCaducada` está corregida.

## Siguiente

- PR de `008-social-y-privacidad` a `main`, con la CI en verde.
- Siguen en el roadmap (`specs/README.md`): **009-timeline-y-fotos** (timeline, publicar completados, me
  gusta, comentarios y fotos; necesita el almacenamiento de fotos) y **010-asistente** (M09, Fase 5). Por el
  principio de alcance mínimo, la 009 se escribe cuando la 008 esté desplegada y en uso.
