# T025 · Batería completa, secretos y deuda · 2026-11-29

Rama `003-tareas-recurrencias-alarmas` en `b602c06`, subida a `origin`.

## Batería local

| Comprobación | Resultado |
| :--- | :--- |
| `pnpm typecheck` | Limpio (`packages/contrato` y `apps/api`) |
| `pnpm test` (PostgreSQL 16 en Docker) | 35 ficheros, **817 / 817** |
| `pnpm build` | OK |
| `pnpm contrato` | `openapi.json` sin cambios (al día) |
| `dart run swagger_parser` | `lib/data/generated/` sin cambios (al día) |
| `dart run build_runner build` | `*.g.dart` sin cambios (al día) |
| `flutter analyze` | Sin incidencias |
| `flutter test` | **625 / 625** |
| `flutter build windows --release` y `flutter build apk --debug` | Compilan (T024) |
| **CI de GitHub** | **Pendiente.** `ci.yml` solo corre en `push` a `main` y en PR; la rama está subida pero no hay PR. Riesgos a vigilar en la primera ejecución: `compileSdk = 37` (¿lo instala la imagen de `ubuntu-latest`?), el aviso de KGP de `workmanager_android`, la ruta a `packages/contrato/casos/ocurrencias.json` en Linux |

## Secretos

`git log -p main..HEAD` revisado en busca de contraseñas, claves y tokens con valor literal y
de patrones de claves conocidas (claves privadas PEM, AWS, GitHub, `sk-`). Solo aparece
`una-clave-larga-1`, contraseña ficticia de un test de la 002
(`apps/app/test/features/auth/auth_repository_test.dart`), ya anotada como tal en el
informe T022 de la 002. Ningún `.env` ni fichero de credenciales en el diff. Sin variables
de entorno nuevas en la 003 (`.env.example` sin cambios, T023). Las credenciales de la cuenta
de prueba de T024 no están en el repositorio.

## Deuda técnica para el cierre del Director

### Decisiones que confirmar o cambiar

1. **Límite de fechas en Zod (QA bloques 2 y 3).** El motor TS se rompe antes de 1970 y
   `Date.UTC` trata mal los años 0–99. Proponen acotar fechas, por ejemplo 2000–2100. Cambia
   el contrato.
2. Compactación del outbox limitada a las entidades `revive` (excepciones y completados).
3. Una `HH:MM` mal formada que llegue del servidor hace fallar el ciclo de sincronización
   (no se descarta la fila).
4. Orden de comprobaciones en el `push`: `validation_error` antes que `task_gone`.
5. Variantes de edición de "esta y las siguientes" (se quitó "No se repite").
6. `upcomingProvider` usa el modo `touches`.
7. MOVE sobre una tarea con `alarmTime` conserva la hora fija del aviso.
8. Texto del cuerpo de la notificación ("A las HH:MM").
9. `undated()` ordena por `taskId` (no por fecha de creación).
10. **SC-004 (de la 002) y SC-001:** las medidas de T024 incluyen la latencia de `adb`;
    confirmar que se aceptan como cotas superiores.

### Privacidad

11. **Con la sesión caducada, Android no cancela las alarmas ya programadas** en el sistema:
    pueden sonar con títulos de la cuenta caducada hasta que entre alguien (en Windows sí se
    para el temporizador, T022). Decidir si basta o hay que cancelarlas.
12. `_activar` vacía la lista de rechazos en cada inicio de sesión.

### Compatibilidad y proceso

13. Incompatibilidad aceptada: un cliente de la 002 falla al hacer `pull` de una API de la
    003 (desplegar API y app a la vez; anotado en `deploy/README.md`).
14. Algunas tareas no siguieron estrictamente "tests primero": T002, T012, T016 y T019.

### Hallazgos de T024 aún abiertos

15. **H3 (baja-media):** la zona del dispositivo solo se lee al arrancar
    (`deviceTimeZoneProvider` no se invalida al volver a primer plano).
16. **Alarmas perdidas sin reprogramar (baja):** tras retirar el permiso de alarmas exactas o
    "Forzar detención", Android cancela las alarmas y `scheduled_alarms` no lo sabe; no se
    vuelven a programar hasta que cambie una tarea. Propuesta: reprogramar todas las filas
    futuras al arrancar el servicio.
17. H4 (alta rápida coge el foco al volver del formulario), H5 (texto "a las 01:00"),
    H6 (días de la semana en accesibilidad, confirmar con TalkBack), H7 (icono por defecto
    en la notificación).
18. **Windows sin verificar a mano en la 003:** SC-001 en Windows y escenario 9 (alarmas con
    la app abierta, minimizada, cerrada y con la sesión caducada).

### Diseño (T022, prioridad baja; la 004 sustituye la pantalla)

19. (a) "Nueva tarea con detalles" en la barra y no como botón flotante; (b) lista a todo
    el ancho en Windows; (c) texto en plural con una sola tarea al borrar grupo; (d) ayuda
    repetida en campos desactivados de "Solo esta"; (e) salir del formulario con cambios no
    pregunta; (f) el diálogo de rechazos solo ofrece "Entendido"; (g) sin Dynamic Color.
