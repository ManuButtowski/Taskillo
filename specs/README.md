# Specs de Taskillo

Cada spec sigue el ciclo de Spec-Kit: `spec.md` (qué y por qué) → `plan.md` (cómo, lo
escribe el Director con `/speckit-plan`) → `tasks.md` (lo escribe el Director con
`/speckit-tasks`) → implementación (Desarrollo) → informe de QA → cierre (Director).

## Fase 1 — MVP (PC con Windows + Android)

Se implementan **en este orden**, porque cada una se apoya en la anterior.

| Spec | Módulos | Estado | Depende de |
| :--- | :--- | :--- | :--- |
| [001-cuenta-y-sesiones](001-cuenta-y-sesiones/spec.md) | M01 (correo y contraseña) + base del monorepo | cerrada (PASS de QA; ver `.claude/informes/001-cuenta-y-sesiones/cierre.md`) | — |
| [002-grupos-y-sincronizacion](002-grupos-y-sincronizacion/spec.md) | M02 + M05 | cerrada (PASS de QA y CI en verde en el PR #3; ver `.claude/informes/002-grupos-y-sincronizacion/cierre.md`) | 001 |
| [003-tareas-recurrencias-alarmas](003-tareas-recurrencias-alarmas/spec.md) | M03 | cerrada (PASS de QA y CI en verde en el PR #4; Windows verificado a mano en la T001 de la 004, punto 18 cerrado; ver `.claude/informes/003-tareas-recurrencias-alarmas/cierre.md` y `verificacion-windows.md`) | 002 |
| [004-lista-calendario-cuadrante](004-lista-calendario-cuadrante/spec.md) | M04 | cerrada con condiciones (PASS de QA en los 5 bloques; abiertas: T015 en móvil Android real y CI en verde del PR antes del merge; ver `.claude/informes/004-lista-calendario-cuadrante/cierre.md`) | 003 |
| [005-diseno-interfaz](005-diseno-interfaz/spec.md) | Transversal (M01–M05): diseño de interfaz de los mockups del MVP | cerrada con condiciones (PASS de QA en los 7 bloques; PR #13 fusionado; abiertas: T032 rendimiento en Android y decisión sobre la semana del Cuadrante y Día ↔ Semana, alarmas exactas en Android real, capturas de correos e iconos; ver `.claude/informes/005-diseno-interfaz/cierre.md`) | 004 |

**Pasada de pulido tras la 004** (rama `pulido-tras-004`; plan en
[`pulido-tras-004/`](pulido-tras-004/spec.md), sin número de spec; antes del primer despliegue
real). Al cerrar
la 004, Claude la abre y la hace sin esperar a que se la pidan (Manuel, 2026-11-27). Incluye
los pendientes de la 001 (`.claude/informes/001-cuenta-y-sesiones/cierre.md`):

- S3: tests de `reset-password` concurrente (API) y del 429 de login (app).
- S4: rechazar `API_BASE_URL` con `http` en release de Windows, salvo localhost.
  **Obligatoria antes de publicar cualquier release.**
- S6: documentar ATL, NDK 28.2 y Modo desarrollador en la guía de entorno.
- S7: volver a medir SC-001 de la 001 con cronómetro.
- Deuda 10: diseño de las pantallas de cuenta (Cambiar correo, campos editables al enviar,
  tabulación, texto "Enviando"), junto con una revisión `/impeccable` de las pantallas de
  las specs 001–004.

Y los de la 002 (`.claude/informes/002-grupos-y-sincronizacion/cierre.md`):

- D1: test del controlador de sesión (arranque con refresh 5xx y login de otra cuenta; carrera
  de un refresh lento que acaba en 401) y arreglo de `_renovar` en `api_client.dart`.
  **Primera tarea de la pasada**; pasa a la 003 si A1 se repite.
- D2, D3: `/auth/refresh` con 503 sin PostgreSQL; singular en el aviso de cierre de sesión.
- D7, D8: validar `batchSize` de la purga y tests que faltan de la purga.
- D11 a D15: `Retry-After`, ciclo inmediato al arrancar sin red, indicador desde el arranque,
  `_reordenar`, `_color` duplicado.
- D17: diseño P3 de `impeccable-t019.md`.

Y los de la 003 (`.claude/informes/003-tareas-recurrencias-alarmas/cierre.md`):

- Punto 1: limitar fechas en Zod a 2000-2100 (cambia el contrato). **Antes del primer despliegue.**
- Punto 11: cancelar las alarmas de Android al caducar la sesión. **Antes del primer despliegue.**
- Punto 16: reprogramar las alarmas futuras al arrancar el servicio.
- Puntos 3, 15, 17 y 19 (c) a (g): `HH:MM` mal formada, zona del dispositivo al volver a primer
  plano, H4 a H7 de T024 y deuda de diseño menor.

Y los de la 004 (`.claude/informes/004-lista-calendario-cuadrante/cierre.md`):

- Instancia única en Windows (mutex en `windows/runner/main.cpp`). **Antes del primer despliegue.**
- Test con el router real de todas las rutas y sus hijas; una ruta nueva lleva el suyo.
- V2 a V4, deuda de diseño de T014, tests menores de QA (`localMinuteIn`, borrado durante el
  arrastre, solapamiento entre días, `writeStartTime`) y valorar mover la base local de Windows.
- T015: medir SC-003 y el arranque en frío en el móvil de Manuel. **Antes del primer despliegue.**

**Estado de la pasada de pulido (2026-12-01): cerrada con condiciones** (T031 y T033 de Manuel antes del primer despliegue; ver `.claude/informes/pulido-tras-004/cierre.md`). Las tareas de código T001 a T030 están
hechas, con los seis bloques en PASS de QA y la batería local en verde (app 912, API 831;
`.claude/informes/pulido-tras-004/t029-bateria-y-deuda.md`). Qué quedó hecho de la lista anterior:

- Hecho: S3, S4, S6, deuda 10 (cuentas) y revisión `/impeccable`; D1, D2, D3, D7, D8, D11 a D15 y D17;
  puntos 1, 3, 11, 15, 16, 17 y 19 (c) a (g) de la 003; instancia única, test de rutas con el router
  real, V2 a V4, tests menores y base local de Windows movida (con migración), de la 004.
- Pendiente, con guiones en `pulido-tras-004/quickstart.md` (pruebas `[MANUEL]` T031 a T038, resultado
  en `.claude/informes/pulido-tras-004/verificacion-manual.md`):
  - **T031, antes del primer despliegue:** dos arranques en Windows (cierra V1).
  - **T033, antes del primer despliegue:** T015 de la 004, SC-003 y arranque en frío en el móvil.
  - T032 (S7, SC-001 de la 001 con cronómetro), T034 (sonido en Windows), T035 (alarmas en Android y
    TalkBack), T036 (base movida), T037 (pasada visual), T038 (SC-001 de la 002 y arranque sin red).
- **Verificación manual y seguridad (2026-12-02):** Claude hizo T035, T036 y T038 (pasan), T031 (salvo
  "pasa al frente") y T037 (falla el cuadrante). Siguen para Manuel: T031 paso 2, **T033 (obligatoria
  antes del despliegue)**, T032, T034 y T037 en PC y lo no probado en móvil. El bloque 7 de
  `pulido-tras-004/tasks.md` (T039 a T045) corrige S1 (límite de cuerpo en API y Caddy), el cuadrante
  a 130 % y sin separación entre bloques, y el guion de T035. Antes del primer despliegue: bloque 7 en
  PASS y auditoría completa con `/security-audit`.
- **Deuda de seguridad aplazada:** S2, que la API rechace en `sync/*` los tokens de una familia de
  sesión revocada (ventana de hasta 15 min tras "cerrar sesión en todos"); spec futura, ver
  `.claude/informes/pulido-tras-004/decisiones.md`. S3 (Argon2id, mensaje de `push`) informativo.
  Nota de la 006: al abordar S2, el aviso de cierre de sesión debe vaciar también el widget y la
  notificación (hoy no se vacían por aviso remoto; ver `.claude/informes/006-widget-y-notificacion/cierre.md`).
- Deuda que sigue abierta (solo leves y P3 11 a 14 de `impeccable.md`): ver el informe de T029.

**Pasada de seguridad antes del despliegue** (rama `seguridad-antes-despliegue`; plan en
[`seguridad-antes-despliegue/`](seguridad-antes-despliegue/spec.md), sin número de spec; **antes del
primer despliegue**). Corrige los hallazgos 1 a 4 y los pendientes 6, 7 (parcial) y 8 de la auditoría
completa (`.claude/informes/seguridad/auditoria-completa-2026-12-04.md`) y aplica el endurecimiento de
producción: 21 tareas en 5 bloques (T001 a T021; T018 a T020 son `[MANUEL]`). Aplazados: pendiente 5,
tope global de envíos y cadena de suministro (ver `.claude/informes/seguridad-antes-despliegue/decisiones.md`).
Estado: **cerrada con condiciones (2026-12-05)**; código terminado y cuatro bloques en PASS
(ver `.claude/informes/seguridad-antes-despliegue/cierre.md`). Hechas el 2026-12-09: T018 (keystore de
release; APK firmado con la clave propia), T019 (regla de tags `v*` activa en GitHub) y la prueba de Neon
(`statement_timeout` y `TimeZone` fijados con `ALTER DATABASE`, migraciones por el pooler; ver
`deploy/README.md`). Antes del primer despliegue quedan: T020 (IP real y AAAA en el VPS), el correo de
IONOS (`SMTP_*`) y T033 del pulido.

**Pasada de pulido tras la 006** (rama `pulido-tras-006`; plan en
[`pulido-tras-006/tasks.md`](pulido-tras-006/tasks.md), sin número de spec ni plan; corta). Recoge los
hallazgos leves de `.claude/informes/006-widget-y-notificacion/cierre.md` (2×2, token FCM tras cerrar
sesión sin red, arrendamiento `alarms` huérfano, mensaje ante `LeaseTimeoutException`, interbloqueo de
`PUT /me/push-token`) y los leves de los QA de bloque sin resolver: 10 tareas en 4 bloques (bloque 2
`[QA]`). Estado: **hecha y revisada (2026-12-15)**: T001 a T010 con QA en PASS, batería en verde (API 1041, app 1581); ver `.claude/informes/pulido-tras-006/cierre.md`; pendiente de PR. No toca contrato ni esquema; deja fuera lo
de Manuel (T029, T031, T032) y la deuda S2.

**Pendiente apuntado (2026-12-15): activar WAL en la base local** (propuesta de Desarrollo, valorada por QA en `.claude/informes/pulido-tras-006/qa-arrendamiento.md`: merece la pena, como tarea propia). Quita de raíz el `database is locked` inmediato entre motores; el arrendamiento sigue haciendo falta. Requiere: `wal_checkpoint(TRUNCATE)` antes de mover o copiar la base, test de `migrarBaseLocal` con `-wal` y `-shm`, configuración unificada en `database.dart` y medirlo en un móvil real. Sin fecha; Manuel decide cuándo.

**Cambio respecto a §6.1 de la especificación:** la sincronización sube del puesto 004 al
002, junto a los grupos. En un diseño local-first todas las escrituras pasan por la cola
de sincronización; montándola pronto, con la entidad más sencilla, las tareas y las vistas
no tienen que rehacer su capa de datos después.

Los criterios de aceptación del MVP (§6.3) quedan repartidos así:

| Criterio §6.3 | Spec |
| :--- | :--- |
| Tarea solo con título, y otra con fecha, hora, duración, grupo y alarma | 003 |
| Recurrente "lunes y jueves a las 18:00" en el calendario de dos meses | 003 (motor) + 004 (vista) |
| Saltar un lunes y mover un jueves a las 20:00 | 003 |
| Tarea a las 23:00 de 120 min en el cuadrante de ambos días | 004 |
| La alarma suena cada ocurrencia y no si ya está completada | 003 |
| Completar en el PC se ve en el móvil en menos de 30 s | 002 (motor) + 003 (completados) |
| Sin conexión: completar dos, borrar una y reflejarlo al reconectar | 002 + 003 |
| Borrar en el PC con el móvil sin conexión desaparece al reconectar | 002 |
| Cerrar sesión en todos invalida los refresh tokens | 001 |

## Fases siguientes (sin spec todavía)

Por el principio de alcance mínimo, estas specs se escriben con `/speckit-specify` cuando
la fase anterior esté cerrada y en uso, partiendo de su módulo en `docs/especificacion.md`.

| Spec prevista | Fase | Módulos |
| :--- | :--- | :--- |
| [006-widget-y-notificacion](006-widget-y-notificacion/spec.md) (**cerrada con condiciones, 2026-12-15**: PASS de QA; abiertas T029, T031 y T032 de Manuel: Firebase, móvil real con Android 12 a 14 y SC-002 desplegado; Android solo probado en la 16; al desplegar, API antes que la app y `FCM_*` en el VPS; ver `.claude/informes/006-widget-y-notificacion/cierre.md`; el widget no se vacía por aviso remoto tras "cerrar sesión en todos": se suma a la deuda S2; alcance elegido por Manuel: solo widget y notificación. Al escribirlas, 006-gamificacion, 007-social-y-privacidad y 008-asistente pasan a 007, 008 y 009) | 2 | M06 y el atributo de widget de M02. Google, foto de perfil (R2) y "Recomendar Taskillo" de M01 quedan para otra spec |
| [007-gamificacion](007-gamificacion/spec.md) (**cerrada con condiciones, 2026-12-16**: PASS de QA (bloques 1 a 3 y cierre con segunda revisión), documentación (T020) y verificación en Windows y Android (T021); abierta T022 de Manuel (móvil real, widget y SC-004), más TalkBack real y ancho medio en Android; cierre en `.claude/informes/007-gamificacion/cierre.md`; cambia contrato y esquema y al desplegar va la API antes que la app (`deploy/README.md`); ver `.claude/informes/007-gamificacion/decisiones.md`) | 3 | M07 (copas, rachas, gráficos, ranking de mis grupos) |
| [008-social-y-privacidad](008-social-y-privacidad/spec.md) (**cerrada con condiciones, 2026-12-17**: PASS de QA en los bloques 1 a 4 y en la auditoría de privacidad de la Fase 4 (cierre con segunda revisión); abiertas T028 (App Links de Android: dominio de producción y huella del keystore de release; mientras tanto se pega el enlace) y T029 de Manuel (móvil real, escenarios A, E e I, recorrido a mano con dos cuentas, SC-004 y SC-005 en la app, TalkBack); antes de desplegar, `/security-audit` en modo guía; cambia contrato y esquema (0007) y al desplegar va la API antes que la app con `RANKING_LATE_DAYS` y `ANDROID_APP_LINK_SHA256` (`deploy/README.md`); ver `.claude/informes/008-social-y-privacidad/cierre.md`) | 4 | M08 sin timeline ni fotos (amigos, privacidad, cuadrante de un amigo) + rankings entre amigos de M07 |
| [009-timeline-y-fotos](009-timeline-y-fotos/spec.md) (**cerrada con condiciones, 2026-12-22**: todas las tareas hechas salvo la T024 de Manuel; PASS de QA en los bloques 1 a 4 (el 3 y el 4 con segunda revisión) y en el cierre (`qa-cierre.md`, con su medio y sus leves corregidos); verificación de Desarrollo (T023) en `.claude/informes/009-timeline-y-fotos/verificacion.md`; abierta la T024 de Manuel (`r2:check` con R2 real, móvil real, TalkBack y `/security-audit` antes de desplegar); cambia contrato y esquema (0008, 0009 y 0010), añade `R2_*` y al desplegar va la API antes que la app (`deploy/README.md`); dudas en `.claude/informes/009-timeline-y-fotos/decisiones.md`) | 4 | Timeline, publicar completados, me gusta, comentarios y fotos al completar (R2) |
| [010-asistente](010-asistente/spec.md) (**cerrada con condiciones, 2026-12-23** (bloques 1 a 4 y cierre de QA en PASS (`qa-cierre.md`); residuos aceptados: 4 leves de QA y dos títulos cosméticos; despliegue: sin cambios de API, esquema ni contrato, la app Android lleva el permiso `RECORD_AUDIO` nuevo, y el LLM de respaldo y `assistant_llm_opt_in` quedan para una spec futura; abierta la T018 de Manuel: móvil real, dictado en Android 11 y 12 o posterior, Windows + H, 30 frases, TalkBack y SC-003 en un móvil; ver `.claude/informes/010-asistente/verificacion.md`). Antes, planificada 2026-12-22: alcance de Manuel, parser local y voz, sin LLM de respaldo; 18 tareas en 4 bloques, bloques 1 y 3 `[QA]`; sin cambios de API, contrato ni esquema; dudas en `.claude/informes/010-asistente/decisiones.md`) | 5 | M09 sin el LLM de respaldo, y el `+` del widget de M06 |

## Cómo arrancar una spec ya escrita

Las specs 001–004 se escribieron a mano, no con `/speckit-specify`, así que hay que decirle
a Spec-Kit cuál es la spec activa antes de `/speckit-plan`. El Director lo hace solo, pero
a mano es así (desde Git Bash, en la raíz del repositorio):

```bash
git checkout -b 001-cuenta-y-sesiones
echo '{"feature_directory":"specs/001-cuenta-y-sesiones"}' > .specify/feature.json
```

`.specify/feature.json` está en el `.gitignore` de Spec-Kit: es estado local de cada
equipo.
