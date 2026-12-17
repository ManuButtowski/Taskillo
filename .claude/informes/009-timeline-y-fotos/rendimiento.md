# Rendimiento del timeline (spec 009, T012) · 2026-12-17

**Resultado:** dentro del presupuesto (300 ms en el servidor por página, research R7 / SC-005), con mucho
margen: la peor mediana es 16,8 ms. No hace falta el plan B de R7.

## Cómo se mide

- Banco: `apps/api/scripts/bench-timeline.ts`, `pnpm --filter api bench:timeline` (fuera de la CI).
  Usa solo la base de tests (`TEST_DATABASE_URL`) y la deja de cero.
- Datos: yo y 200 amigos aceptados; 1000 publicaciones (5 por amigo, en las últimas horas y días) con 5 me
  gusta y 3 comentarios cada una; 50 000 completados sin publicar (51 000 filas en `task_completions`);
  1 de cada 10 amigos con su grupo no visible y 10 bloqueos entre amigos que filtrar en los conteos.
- Medida: `readTimeline` en el servidor (sin HTTP ni red; la transacción `REPEATABLE READ READ ONLY`
  completa), primera página y las tres siguientes con el cursor de la anterior, 20 elementos por página;
  3 lecturas de calentamiento y 20 medidas por página; mediana y p95.
- Entorno: PC de desarrollo con Windows 11, PostgreSQL 16.16 en Docker (puerto 5433), Node 24.16.

## Resultado

| Página | Mediana | p95 | Presupuesto |
| :--- | ---: | ---: | ---: |
| 1 | 16,8 ms | 22,1 ms | 300 ms |
| 2 | 12,1 ms | 13,0 ms | 300 ms |
| 3 | 14,7 ms | 16,6 ms | 300 ms |
| 4 | 12,3 ms | 12,9 ms | 300 ms |

```
BENCH|timeline|seed|friends=200|completions=51000|posts=1000|likes=5000|comments=3000|ms=4885
BENCH|timeline|page1|median_ms=16.8|p95_ms=22.1|items=20|budget_ms=300|OK
BENCH|timeline|page2|median_ms=12.1|p95_ms=13.0|items=20|budget_ms=300|OK
BENCH|timeline|page3|median_ms=14.7|p95_ms=16.6|items=20|budget_ms=300|OK
BENCH|timeline|page4|median_ms=12.3|p95_ms=12.9|items=20|budget_ms=300|OK
BENCH|timeline|total|peor_mediana_ms=16.8|budget_ms=300|OK
```

## Guardia del plan

`apps/api/test/posts/timeline-plan.test.ts` (en la CI): con 80 cuentas (60 amigas), 15 publicadas y 600 sin
publicar cada una y `ANALYZE`, el `EXPLAIN` de `timelineQuery` (la sentencia de la ruta) recorre
`task_completions` solo por `idx_task_completions_published` y sin `Seq Scan`, en la primera página y con
cursor. Comprobado por mutación: con la condición `post_id IS NOT NULL` en lugar de `published_at IS NOT
NULL` el planificador usa `task_completions_post_id_key` y los dos casos fallan.

## Tiempos del 404 uniforme (T011, `timing:404` ampliado)

`pnpm --filter api timing:404` con 200 peticiones por caso: en las seis rutas con `{postId}` (ocho casos:
no existe, id del completado, retirada, oculta por mí, no es mi amigo, me ha bloqueado, grupo no visible y
mal formado) la mayor diferencia entre medianas o p90 es 0,6 % (objetivo ±10 %), igual que en las rutas de
la 008.
