# Cierre · 007-gamificacion · 2026-12-16

## Veredicto

**CERRADA CON CONDICIONES (PASS).** Informes de QA en PASS: bloques 1, 2 y 3 (con sus segundas
revisiones), `qa-cierre.md` y `qa-cierre-segunda-revision.md` (HEAD `8ec4a1d`, sin hallazgos medios ni
graves). `tasks.md` tiene T001 a T021 marcadas; T022 (de Manuel) queda abierta y no bloquea. Verificación
en Windows y emulador Android en `verificacion.md` (T021). Rama `007-gamificacion`, sin push ni PR (lo
decide Manuel). Batería del último QA: `flutter analyze` limpio, 1821 tests de app en verde, 50 goldens de
estadísticas coinciden, SC-004 en PC 97 ms (presupuesto 300 ms).

## Qué se entregó

- Copa por completado (`points_awarded` 0/1) repartida por el servidor por día con tope (`DAILY_CUP_CAP`,
  20 por defecto) mediante la función SQL `cups_recompute_day`; día de copas fijado en `cup_date` con la
  zona del perfil; relleno de datos antiguos en la migración 0006 (repetible con `cups_recompute_all`).
- Racha derivada (sin proceso diario) con meta diaria e historial `streak_goals`; `GET/PUT /me/gamification`.
- Estadísticas en la app sobre drift (sin red): tarjeta "Tus copas" en el Perfil, pantalla
  `/perfil/estadisticas` con gráficos de widgets (día, semana, mes, año), filtro por grupo y ranking de
  mis grupos; copa provisional con marca "pendiente" sin conexión.
- Contrato: `TaskCompletionRow` con `pointsAwarded` y `cupDate`; `kSyncSchemaVersion` 3 a 4; base drift v5.
- La purga no borra tareas con completados (`purgeGuard`). Widget y notificación de la 006 sin cambios.
- Documentación: `CLAUDE.md`, `deploy/README.md`, `docs/especificacion.md` §5.2, goldens y guardias en
  `reglas-de-errores.md`.

## Decisiones finales

Ver `decisiones.md` y `specs/007-gamificacion/research.md` (R1 a R13). Resumen: copa en el completado y
regla única en el servidor; racha derivada y no guardada; estadísticas calculadas en local con la misma
regla (`allocateCups`) para la estimación; grupo efectivo al leer; gráficos sin paquete (0 €); API antes
que la app al desplegar. Supuestos de la spec corregidos solo como propuestas (no se cambió la spec).

## Abierto (con dueño)

| Qué | Dueño |
| :--- | :--- |
| T022: escenario C en el móvil real (incluido el widget) y SC-004 en el dispositivo (< 1 s con tres años de datos); resultado en `verificacion-manual.md` | Manuel |
| TalkBack real en Perfil y Estadísticas | Manuel |
| Ancho medio en Android y letra al 130 % en escritorio, en dispositivo | Manuel |
| T031 de la 006 (notificación en Android 12 a 14) | Manuel |
| Al desplegar: comprobar `DAILY_CUP_CAP` del VPS (si no es 20, ejecutar `SELECT cups_recompute_all(<tope>)`) | Manuel / Director |
| Al desplegar: la API antes que la app (`deploy/README.md`) | Manuel |

## Deuda técnica (leve, no bloquea)

1. Rendimiento del peor caso en PC con filas sin `cup_date` ni copa (base anterior a la v5, transitorio):
   419 ms frente a 300 ms de presupuesto del banco (el caso normal va a 97 ms). Guardia opcional: caso
   propio en `stats_rendimiento_test` con presupuesto propio. El presupuesto real se mide en T022.
2. El tope local sale de la copia de `GET /me/gamification` (20 por defecto): si el VPS usa otro tope y la
   app aún no la ha bajado, un día confirmado puede verse pendiente hasta bajarla.
3. "Dispositivos" mantiene "No hay conexión" tras reconectar hasta pulsar "Reintentar" (anterior, spec 001).

## Riesgo aceptado

`completed_at` lo pone el reloj del dispositivo: quien lo manipule puede llevar copas a días pasados. La
única regla antiabuso es el tope por día (R13). Revisar en la 008 si los rankings entre amigos lo hacen
relevante.
