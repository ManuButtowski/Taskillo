# Rendimiento del ranking entre amigos (spec 008, T016) · 2026-12-16

**Resultado:** dentro del presupuesto (500 ms en el servidor para el anual, research R4 / SC-005).

## Cómo se mide

- Banco: `apps/api/scripts/bench-ranking.ts`, `pnpm --filter api bench:ranking` (fuera de la CI).
  Usa solo la base de tests (`TEST_DATABASE_URL`) y la deja de cero.
- Datos: yo y 200 amigos aceptados, cada uno con un año de completados hasta hoy a 5 por día
  (366 825 filas en `task_completions`; 1 de cada 50 registrada con 10 días de retraso). Todas las
  rachas son de 365 días, el peor caso de la ventana de racha.
- Medida: `friendRanking` en el servidor (sin HTTP ni red), 3 consultas de calentamiento y 20
  medidas por periodo; mediana y p95.
- Entorno: PC de desarrollo con Windows 11, PostgreSQL 16.16 en Docker (puerto 5433), Node 24.16.

## Resultado

| Periodo | Mediana | p95 | Presupuesto |
| :--- | ---: | ---: | ---: |
| Semana | 238 ms | 259 ms | 500 ms |
| Mes | 239 ms | 254 ms | 500 ms |
| Año | 307 ms | 334 ms | 500 ms |

```
BENCH|ranking|seed|members=201|rows=366825|ms=10536
BENCH|ranking|week|median_ms=238.1|p95_ms=258.8|entries=201|streak=365|budget_ms=500|OK
BENCH|ranking|month|median_ms=238.5|p95_ms=254.4|entries=201|streak=365|budget_ms=500|OK
BENCH|ranking|year|median_ms=306.6|p95_ms=333.5|entries=201|streak=365|budget_ms=500|OK
```

## Cambio hecho durante la medida

La primera versión ampliaba la ventana de la racha duplicándola (64, 128, 256 y 512 días): con
rachas de un año eran cuatro consultas solapadas sobre los 201 miembros, y el anual daba una mediana
de 490 ms y un p95 de 531 ms, en el límite. Ahora se leen los últimos 64 días de todos y, solo para
quien llega al borde, sus días anteriores en una única consulta: cada fila se lee como mucho una vez
y el resultado es el mismo (lo vigila el test de la racha de 100 días de `ranking.test.ts`). No
hizo falta el plan B de R4 (índice con `INCLUDE` o tabla de agregados).

## Guardia

`apps/api/test/social/ranking-plan.test.ts`: con 73 000 filas y `ANALYZE`, el `EXPLAIN` del total
del periodo (`periodCupsQuery`, la misma sentencia que ejecuta el ranking) va por
`idx_task_completions_cup_day` y no hace `Seq Scan` sobre `task_completions` en semana, mes ni año.

## Notas

- La mayor parte del tiempo es la racha (la semana, que suma pocas filas, ya cuesta 238 ms). Si un
  día hiciera falta bajar más, lo primero sería calcular las rachas en SQL o guardar los totales
  diarios (plan B de R4, decisión del Director).
- El tiempo de red y de pintado en la app no está incluido: el presupuesto de 500 ms deja margen
  para los 2 s de SC-005.
