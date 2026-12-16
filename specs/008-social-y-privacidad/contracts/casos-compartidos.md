# Casos compartidos: Social y privacidad (spec 008)

Principio VIII. Un caso nuevo se añade **solo** en el JSON, nunca duplicado en los tests de un
lado. Se describen en `packages/contrato/casos/README.md`.

## `packages/contrato/casos/privacidad.json` (nuevo)

```json
{
  "version": 1,
  "acceso": [ … ],
  "clasificacion": [ … ],
  "cuadrante": [ … ]
}
```

### `acceso` (lo lee la API: `decideAccess`)

Cada caso: `{ "nombre", "ruta": "lookup|request|invite|accept|schedule|cups", "hechos": { …
data-model.md "Acceso" … }, "esperado": "ok|not_found|social_disabled|self|blocked_by_you" }`.

Casos mínimos (para cada ruta en la que tengan sentido):

1. Quien llama con lo social apagado → `social_disabled` (aunque el otro no exista).
2. El otro no existe → `not_found`.
3. El otro existe sin relación y con lo social apagado → `not_found`.
4. El otro me bloqueó (con amistad previa, ya borrada) → `not_found`.
5. Lo bloqueé yo: `lookup` → `ok` (relación `blocked_by_you`); `request` e `invite` →
   `blocked_by_you`; `schedule` y `cups` → `not_found`.
6. Bloqueo mutuo → `not_found` en todas.
7. Yo mismo → `self` en `lookup`, `request`, `invite`; `not_found` en `schedule` y `cups`.
8. Amigo con lo social encendido y compartir apagado: `schedule` → `not_found`; `cups` → `ok`.
9. Amigo con compartir encendido y lo social apagado → `not_found` en `schedule` y `cups`.
10. Amigo con los dos encendidos → `ok` en `schedule` y `cups`.
11. Solicitud pendiente (en cada sentido) o rechazada: `schedule` y `cups` → `not_found`.
12. `accept` con `pending_in` → `ok`; con `pending_out`, `declined_in`, `declined_out`, `none` o
    `accepted` → `not_found`; con el emisor apagado → `not_found`.

Test de forma (API): todas las combinaciones de `hechos` de cada ruta están cubiertas o se derivan
de una regla general documentada en el caso; `esperado` dentro del conjunto.

### `clasificacion` (la leen la API, `classifyTask`, y la app, resumen de Privacidad)

`{ "nombre", "grupo": null | { "vivo": bool, "visible": bool, "modo": "BUSY|HIDDEN" }, "esperado":
"visible|busy|hidden" }`. Casos: sin grupo; grupo borrado (visible o no, cualquier modo); vivo y
visible con cada modo (el modo no importa); vivo no visible `BUSY`; vivo no visible `HIDDEN`.

### `cuadrante` (lo leen los tests de la API)

Cada caso describe los datos de un amigo y lo esperado, salvo los `id`:

```json
{
  "nombre": "grupo visible, uno ocupado, uno oculto y una tarea sin grupo",
  "dia": "2026-12-16",
  "grupos": [ { "clave": "g1", "nombre": "Deporte", "color": "#22C55E", "visible": true, "modo": "BUSY" } ],
  "tareas": [ { "clave": "t1", "grupo": "g1", "titulo": "Pádel", "notas": "SECRETO-NOTA-1",
                "fecha": "2026-12-16", "hora": "18:00", "duracion": 90 } ],
  "excepciones": [],
  "esperado": [ { "masked": false, "title": "Pádel", "date": "2026-12-16", "startTime": "18:00",
                  "durationMinutes": 90, "groupName": "Deporte", "colorHex": "#22C55E" } ],
  "prohibido": [ "SECRETO-NOTA-1" ]
}
```

Casos mínimos: el de la spec (US3, prueba independiente); ocupado sin duración (`durationMinutes:
null`); `HIDDEN` con hora; tarea sin hora (no sale); recurrente diaria con `SKIP` y `MOVE` a otra
hora (sale la movida, no la saltada); `MOVE` desde otro día a D; cruce de medianoche desde el día
anterior; grupo borrado con tareas que aún lo referencian (ocupado); dos ocupados a la misma hora
(dos bloques, ningún dato que los relacione). `prohibido` lista cadenas que el oráculo busca en el
cuerpo en bruto, además de las que reúne de la base (R3).

## `packages/contrato/casos/rachas.json` (existente)

Sin casos nuevos obligatorios. Desde esta spec lo leen también los tests de la racha en
TypeScript (`apps/api/test/cups/streaks.test.ts`, T013), contra `computeStreak`, con **todos** sus
casos. Si al portar aparece un caso que la app y el servidor resuelven distinto, se añade al JSON y
se corrige el lado que falle.
