# Decisiones técnicas · 007-gamificacion

Detalle y alternativas en `specs/007-gamificacion/research.md` (R1-R13).

| Fecha | Decisión | Por qué | Modelo |
| :--- | :--- | :--- | :--- |
| 2026-12-15 | La copa vive en el completado (`points_awarded` 0/1) y el servidor la reparte por día: los `tope` primeros completados vivos por `(completed_at, id)` valen 1 (R1) | Total del día = min(vivos, tope) sin depender del orden ni del dispositivo (FR-002); un desmarcado devuelve la copa a la 21.ª; el cliente no puede fijarla | Opus |
| 2026-12-15 | La regla vive en una función SQL, `cups_recompute_day`, que el `push` llama tras cada alta, revivir o desmarcado, bajo el cerrojo del usuario (R1) | Una sola fuente en el servidor, también para el relleno de datos antiguos; el cerrojo existente evita pasar del tope con dos dispositivos | Opus |
| 2026-12-15 | Las copas recalculadas de otros completados se propagan con su propio `server_seq` (el `UPDATE` pasa por `sync_touch`) y el `pull` normal (R1) | No hace falta mecanismo nuevo; encaja con versiones y "gana el último" | Opus |
| 2026-12-15 | Día de copas fijado en `cup_date` con la zona del perfil al aplicar el cambio en el servidor (R2) | No se reasigna al cambiar de zona; `AT TIME ZONE` resuelve el cambio de hora | Opus |
| 2026-12-15 | Racha derivada (no se guarda) de totales por día, historial de metas y hoy; sin proceso diario (R3) | Se corrige sola tras desmarcados y completados tardíos; funciona sin red; la purga sigue siendo el único trabajo periódico | Opus |
| 2026-12-15 | Meta diaria en tabla `streak_goals` con `effective_from = mañana`; `GET/PUT /me/gamification` (R4) | "Desde el día siguiente sin reevaluar días cerrados" con una racha derivada exige la meta de cada día pasado | Opus |
| 2026-12-15 | Estadísticas calculadas en la app sobre drift; copa provisional = `points_awarded` NULL, estimada con la misma regla (`allocateCups`) (R5) | Sin conexión (FR-015) y sin esperar al servidor (principio I) | Opus |
| 2026-12-15 | Grupo efectivo al leer: tarea viva y grupo vivo, si no "Sin grupo" (R6) | FR-014 y los casos de borrado sin copiar el grupo en el completado | Opus |
| 2026-12-15 | Relleno de completados previos dentro de la migración 0006 con la misma función, idempotente (R7) | Atómico y sin acción del usuario (FR-017); repetible con `cups_recompute_all` | Opus |
| 2026-12-15 | La purga no borra tareas con algún completado (`purgeGuard`) (R8) | La cascada de la FK borraba copas de tareas borradas y podía dejar copas fantasma en dispositivos con el cursor entre medias | Opus |
| 2026-12-15 | Contrato: `TaskCompletionRow` + `pointsAwarded`, `cupDate`; rutas `/me/gamification`; `kSyncSchemaVersion` 3 → 4; base drift v5; `DAILY_CUP_CAP` (R9) | Decisión del Director (principio VIII); API antes que la app | Opus |
| 2026-12-15 | Widget y notificación sin cambios (R10) | Completan por `TasksRepository.complete` y el mismo `push` (FR-006) | Opus |
| 2026-12-15 | Gráficos hechos con widgets, sin paquete (R12) | 0 €, sin dependencias, goldens estables | Opus |

## Supuestos de la spec que conviene corregir (propuestas, sin cambiar la spec)

1. **"El esquema ya prevé el campo de puntos concedidos"** (Contexto de la spec): en la base real
   no existe. `points_awarded` y las columnas de racha de `users` solo están en
   `docs/especificacion.md` §5.2; la 003 las dejó fuera a propósito. Esta spec trae su migración.
   Propuesta: cambiar la frase a "el esquema de la especificación prevé el campo; esta spec crea su
   columna".
2. **§5.2 de la especificación (racha en caché en `users` y proceso diario; `daily_streak_goal`
   en `users`)**: se sustituye por la racha derivada y el historial `streak_goals` (R3, R4).
   Propuesta: actualizar la nota "Racha" de §5.2 y el bloque `-- Fase 3` de `users` cuando Manuel
   lo apruebe.
3. **FR-007 "zona vigente al completar"**: el servidor solo conoce la zona al recibir el
   completado; si se cambia la zona del perfil con completados sin sincronizar, esos usan la zona
   nueva. Propuesta: "la zona del perfil vigente cuando el servidor recibe el completado". La
   alternativa exacta (historial de zonas) se descarta por YAGNI.
4. **Caso límite "completar una ocurrencia de un día pasado no repara una racha rota"**: se cumple
   para completados hechos hoy; pero un completado **hecho** ayer sin red y sincronizado hoy cuenta
   para ayer (otro caso límite de la spec) y sí puede reparar ayer. Además, `completed_at` lo pone
   el reloj del cliente, así que quien manipule el reloj puede llevar copas a días pasados. La
   única regla antiabuso de la especificación es el tope por día, que se mantiene (R13).
   Propuesta: dejarlo así y revisarlo en la 008 si los rankings entre amigos lo hacen relevante.
5. **FR-005 "estadísticas de cumplimiento"**: no existen. Se muestran como "Completadas" junto a
   las copas (tarjeta del Perfil y detalle de cada periodo) **(supuesto)**.

## Dudas para Manuel

- ¿Aceptas la lectura de FR-007 del punto 3?
- ¿"Completadas" como estadística de cumplimiento (punto 5) te vale?
- Semanas de la vista mensual: cada semana suma solo los días del mes (las de los bordes son
  parciales) para que cuadren con el total del mes. ¿Prefieres semanas completas?
- Cambiar la meta exige conexión, como el nombre o la zona. ¿De acuerdo?
- "N copas" en la cabecera de la lista del día son las **ganadas ese día** (por día de completar),
  no las de las tareas de ese día. ¿De acuerdo?
