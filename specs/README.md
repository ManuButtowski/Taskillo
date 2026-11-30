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
| 005-widget-y-notificacion | 2 | M06 + Google, foto de perfil (R2) y "Recomendar Taskillo" de M01 |
| 006-gamificacion | 3 | M07 (copas, rachas, gráficos, ranking de mis grupos) |
| 007-social-y-privacidad | 4 | M08 + rankings entre amigos de M07 |
| 008-asistente | 5 | M09 |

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
