# Casos compartidos · 007 (principio VIII)

Dos ficheros nuevos en `packages/contrato/casos/`, junto a `ocurrencias.json`. Un caso nuevo se
añade **solo ahí**. `packages/contrato/casos/README.md` los describe.

## `copas.json` (reparto y día de copas, research R1 y R2)

```jsonc
{
  "version": 1,
  "casos": [
    {
      "nombre": "22 en un día: las 20 primeras por hora",
      "categoria": "tope",            // tope | desmarcar | revivir | empate | medianoche | cambio-hora | zona | varios-dias
      "zona": "Europe/Madrid",
      "tope": 20,
      "completados": [
        { "id": "0193…", "completedAt": "2026-12-15T08:00:00.000Z", "deleted": false }
      ],
      "esperado": {
        "0193…": { "cupDate": "2026-12-15", "pointsAwarded": 1 }
      }
    }
  ]
}
```

- `completedAt` en UTC con milisegundos; `id` UUID en minúsculas (desempate por id = orden de
  texto en minúsculas = orden de `uuid` en PostgreSQL).
- `esperado` lleva **todos** los ids del caso.
- Casos mínimos: 22 en un día (20 + 2 sin copa); desmarcar una con copa en el tope (la 21.ª
  pasa a 1); desmarcar dos (19); revivir (una sola copa); dos con el mismo `completedAt` en el
  tope (gana el id menor); 23:59 y 00:01 en Europe/Madrid (días distintos); 00:30 del último
  domingo de marzo y de octubre en Europe/Madrid (día de 23 y 25 h); Asia/Kolkata (+05:30);
  completados de tres días (cada día su tope).

Lo leen:

- API: `apps/api/test/cups/casos.test.ts` (forma del fichero y coherencia: total por día =
  min(vivos, tope)) y `apps/api/test/cups/recompute.test.ts` (inserta en PostgreSQL con la zona
  del usuario, llama a `cups_recompute_day` y compara).
- App: `apps/app/test/domain/cups/cups_test.dart` (contra `localCupDate` y `allocateCups`).

## `rachas.json` (racha actual y máxima, research R3 y R4)

```jsonc
{
  "version": 1,
  "casos": [
    {
      "nombre": "tres días seguidos con meta 1",
      "categoria": "seguidos",      // seguidos | hueco | hoy-en-curso | meta | cambio-meta | desmarcado | futuro | calendario
      "hoy": "2026-12-15",
      "totales": { "2026-12-13": 2, "2026-12-14": 1, "2026-12-15": 1 },
      "metas": [],                  // [{ "effectiveFrom": "…", "goal": 3 }], ascendente
      "esperado": { "current": 3, "longest": 3 }
    }
  ]
}
```

- `totales`: copas por día (ya repartidas); los días ausentes valen 0.
- Casos mínimos: tres seguidos (3/3); hueco ayer (0 o 1, máxima intacta); hoy sin copas con
  racha 3 (sigue 3); hoy alcanza la meta (4); meta 3 con 2 un día (rompe); cambio de meta que rige
  desde el día siguiente (los días anteriores con la meta vieja); un desmarcado que deja un día
  cerrado por debajo (la máxima baja); un día posterior a hoy (no cuenta); cruce de mes, de año
  y 29 de febrero.

Lo leen:

- App: `apps/app/test/domain/cups/streaks_test.dart` (contra `computeStreak`).
- API: solo el test de forma en esta spec (`apps/api/test/cups/casos.test.ts`); la 008 lo usará
  contra su implementación TS.
