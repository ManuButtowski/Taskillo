# Cierre · 003-tareas-recurrencias-alarmas · 2026-11-29

## Veredicto

**CERRADA (PASS), con una condición abierta: la verificación manual en Windows (punto 18).** Bloques 1 a 6 en PASS de QA (último: `qa-2026-11-29-bloque-6.md`), 25 tareas de `tasks.md` hechas, batería local completa (`t025-bateria-y-deuda.md`: API 817/817, app 625/625, typecheck, build, analyze, contrato, modelos y `build_runner` al día) y verificación en el emulador de Android (`verificacion-2026-11-29.md`). **CI de GitHub en verde en el PR #4** (API y app): quedan resueltos el "CI pendiente" de T025 y sus riesgos (`compileSdk = 37`, aviso de KGP, ruta de `ocurrencias.json` en Linux). La rama ya está fusionada en `main`; este cierre va en la rama `003-cierre`, solo con documentos.

## Qué se entregó

- **API:** tabla `tasks` con recurrencia, excepciones y completados por ocurrencia (migraciones 0003 y 0004), sincronizadas con el motor genérico de la 002; motor de ocurrencias en TypeScript.
- **App:** motor de ocurrencias en Dart (mismos casos compartidos en `packages/contrato/casos/ocurrencias.json`), formulario y lista de tareas, edición "solo esta / esta y las siguientes / todas", borrado de grupo con "Dejarlas sin grupo" y "Deshacer" (F1 y D18 de la 002), aviso de rechazos (D10), alarmas locales (Android: exactas con respaldo inexacto y renovación de `workmanager` cada 24 h; Windows: temporizador propio con la app abierta o minimizada).
- Documentación: `quickstart.md`, `CLAUDE.md`, `deploy/README.md`.

## Qué quedó fuera

- Verificación a mano en Windows: SC-001 en Windows (5 medidas) y escenario 9 (alarmas abierta, minimizada, cerrada y con la sesión caducada). Ver punto 18.
- Alarmas con la app cerrada en Windows (bandeja del sistema): decisión confirmada por Manuel, no se hace.

## Decisiones sobre la deuda (19 puntos)

Salidas: **A** acepta tal cual · **004** pasa a la spec 004 · **P** pasada de pulido tras la 004 · **N** tarea nueva (ninguna hace falta).

| # | Punto | Salida | Porqué |
| :-- | :--- | :--- | :--- |
| 1 | Límite de fechas en Zod | **P, antes del primer despliegue** | Ver detalle abajo. Cambia el contrato; no urge porque no hay datos reales |
| 2 | Compactación del outbox solo en entidades `revive` | A | Es lo correcto: solo ahí el último cambio no resume a los anteriores |
| 3 | `HH:MM` mal formada del servidor rompe el ciclo | P | Defensa contra una API que ya valida; descartar la fila con aviso y no abortar el ciclo |
| 4 | `validation_error` antes que `task_gone` en `push` | A | Orden coherente con el contrato; sin consecuencia visible |
| 5 | Variantes de "esta y las siguientes" (sin "No se repite") | A | Alcance mínimo (principio VI); "No se repite" equivale a editar todas |
| 6 | `upcomingProvider` en modo `touches` | A | Ya decidido en `decisiones.md` (QA bloque 4) |
| 7 | MOVE conserva la hora fija del aviso | A | Una hora fija es lo que la persona fijó; no se infiere |
| 8 | Texto "A las HH:MM" de la notificación | A | Suficiente; el pulido de textos cabe en la revisión `/impeccable` |
| 9 | `undated()` ordena por `taskId` | **004** | La lista de la 004 decide el orden de "sin fecha"; ordenar por creación necesita una columna o UUIDv7 |
| 10 | SC-004 y SC-001 con la latencia de `adb` | A | Son cotas superiores: si pasan con `adb`, pasan sin él |
| 11 | Android no cancela alarmas con la sesión caducada | **P, antes del primer despliegue** | Ver detalle abajo |
| 12 | `_activar` vacía la lista de rechazos al iniciar sesión | A | Los rechazos son de la sesión anterior; no se arrastran entre cuentas (privacidad) |
| 13 | Cliente 002 falla con API 003 | A | Sin usuarios ni despliegue previos; anotado en `deploy/README.md` |
| 14 | Tareas sin "tests primero" (T002, T012, T016, T019) | A | Con tests posteriores y QA en PASS; recordatorio a Desarrollo en la 004 |
| 15 | H3: zona del dispositivo solo al arrancar | P | Cambiar de zona con la app abierta es raro; arreglo: invalidar `deviceTimeZoneProvider` al volver a primer plano |
| 16 | Alarmas perdidas sin reprogramar | **P (con test)** | Ver detalle abajo |
| 17 | H4, H5, H6, H7 | P | H4 (foco de la alta rápida), H5 (texto "a las 01:00") y H7 (icono de notificación) son cosméticos; H6 (días de la semana) se comprueba con TalkBack |
| 18 | Windows sin verificar | **Condición abierta** | Ver detalle abajo |
| 19 (a), (b) | "Nueva tarea con detalles" en la barra; lista a todo el ancho | **004** | La 004 sustituye la pantalla |
| 19 (c) a (g) | Singular, ayuda repetida, salir con cambios sin aviso, diálogo de rechazos, Dynamic Color | P | Entran en el diseño P3 ya previsto (revisión `/impeccable`, D17 de la 002) |

### Punto 1 · Límite de fechas en Zod

Se acepta la propuesta: las fechas de tareas, excepciones, completados y los parámetros de rango se limitan a **2000-01-01 a 2100-12-31** en los esquemas Zod (API); se regenera el contrato con `pnpm contrato` y los modelos Dart. **Cuándo:** en la pasada de pulido, como tarea previa al primer despliegue real, no antes: hoy no hay datos reales y la 004 usa fechas actuales. No se hace en esta rama (solo documentos y toca el contrato). Es compatible con cualquier dato legítimo; el motor de Dart no cambia. Condición: antes de desplegar, comprobar que ninguna fila de desarrollo queda fuera de rango. Recogido en `decisiones.md`.

### Punto 11 · Privacidad con la sesión caducada

Se decide **cancelar**; no basta con dejarlas. Cuando la sesión caduca por un 401 de refresco, el servidor ha revocado los tokens (cierre de sesión en todos o cambio de contraseña): la cuenta no debe asomar títulos de tareas en la pantalla de ese dispositivo. Windows ya lo cumple (T022). **Cuándo:** en la pasada de pulido, antes del primer despliegue (o antes si se hace antes la auditoría de privacidad de la Fase 4). Alcance: `sesionCaducada` cancela las alarmas programadas en Android además de parar el servicio, y cancela la tarea de `workmanager`; test en `alarm_service_test.dart`. No cambia contrato ni esquema. Riesgo residual aceptado hasta entonces: solo títulos, en el dispositivo de la propia persona, y el cierre de sesión explícito sí cancela.

### Punto 16 · Alarmas perdidas sin reprogramar

**Pasada de pulido, como tarea con test**, no como "aceptado": una alarma que no suena es el fallo más visible de una app de tareas. Propuesta de QA aceptada: al arrancar el servicio de alarmas (y al volver a primer plano), reprogramar todas las filas futuras de `scheduled_alarms` aunque consten como programadas, de forma idempotente (mismo id de notificación). Test: con `scheduled_alarms` llena y el programador del sistema vacío, el arranque programa las futuras. No va en la 004 porque esta es de vistas y no toca `alarms/`. Si Manuel nota alarmas perdidas en uso real, pasa a ser lo primero de la 004.

### Punto 18 · Windows

**No bloquea el cierre, pero queda como condición explícita** (criterio de QA aceptado): antes de usar la app en Windows para algo real, **o como primera tarea de la 004**, lo que ocurra antes, se hace a mano SC-001 en Windows (5 medidas) y el escenario 9 y se escribe `.claude/informes/003-tareas-recurrencias-alarmas/verificacion-windows.md`. Razones para no bloquear: la lógica tiene tests unitarios, la release de Windows compila, la CI está en verde y el riesgo restante es de integración (notificación sin MSIX; ya se comprobó que `show` no falla). Plan B si la notificación no se ve: `local_notifier` (research R11), gratuita, con el visto bueno de Manuel (principio IV). T024 se marca hecha con esta nota.

## Seguimiento

- **F1 (004, primera tarea):** verificación manual en Windows y `verificacion-windows.md`.
- **F2 (004):** orden de tareas sin fecha (9) y sustitución de la pantalla de Tareas (19 a, b). Anotado en `specs/004-lista-calendario-cuadrante/spec.md`, sección "Heredado de la 003".
- **Restricción para la 004:** no alargar el sondeo de 25 s ni añadir pasos al ciclo de sincronización (D4 de la 002); si se toca, volver a medir.
- **Pasada de pulido tras la 004** (añadido a `specs/README.md`): 1 y 11 (antes del primer despliegue), 3, 15, 16, 17 y 19 (c) a (g).

## Antes del PR

Rama `003-cierre` solo con documentos: este `cierre.md`, `decisiones.md`, `tasks.md`, `specs/README.md`, la nota en la spec 004 y el informe de QA del bloque 6. `.claude/settings.json` no entra en el PR. PR a `main` sin líneas de atribución.
