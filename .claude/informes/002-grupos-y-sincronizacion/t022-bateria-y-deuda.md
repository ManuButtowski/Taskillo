# T022 · Batería completa, secretos y deuda técnica · 2026-11-28

## Batería (local, rama `002-grupos-y-sincronizacion`)

| Comprobación | Resultado |
| :--- | :--- |
| `pnpm typecheck` | OK |
| `pnpm test` (API, PostgreSQL 16 real) | 30 ficheros, 429/429 |
| `pnpm build` | OK |
| `pnpm contrato` | sin cambios en `packages/contrato` |
| `dart run swagger_parser` y `dart run build_runner build` | sin cambios en `lib` ni `test` |
| `flutter analyze` | sin incidencias |
| `flutter test` | 288/288 |
| actionlint (en T020) | sin errores |
| CI en GitHub | **pendiente**: la rama no se ha subido; hay que hacer push para verla en verde |

## Secretos

`git log -p main..HEAD` buscando claves privadas, `ghp_`, `github_pat_`, `AKIA`, `sk_live_`,
`re_`, `xox` y contraseñas literales: solo aparecen contraseñas de prueba de los tests de la
API (`una-clave-larga-1`, `nueva-contrasena-segura-5512`, etc.). El único `.env` versionado es
`.env.example`. Las credenciales de las cuentas de prueba de la T021 no están en el
repositorio.

## Deuda técnica para el cierre

Ninguna bloquea. Agrupada por origen; el detalle está en cada informe.

**De la verificación (T021, `verificacion-2026-11-28.md`)**
- A1 · Media · Sesión de Windows no guardada tras un `refresh` con `500` en el arranque y un
  login de otra cuenta; no reproducida. Investigar con un test del controlador de sesión.
- A2 · Leve · `/auth/refresh` responde `500` y no `503` si PostgreSQL no acepta conexiones.
- A3 · Leve · "Tienes 1 cambio sin sincronizar; si cierras sesión se perderán" (singular).
- SC-004 · Decidir si la transición de Material (~350 ms) cuenta dentro de los 100 ms.

**API (QA de los bloques 1 y 2)**
- `runSyncMaintenance` con `batchSize <= 0` entra en bucle (solo configurable en tests).
- Faltan tests: dos usuarios en el mismo lote de purga, `scheduleSyncMaintenance` y que el
  log de la purga no lleva datos de filas.
- Dos usuarios con el mismo `changeId` a la vez: el segundo recibe `validation_error` en vez
  de `id_conflict` (muy improbable, sin fuga).
- `id_conflict` con `baseVersion = null` confirma que un UUID existe en otra cuenta (lo pide
  el contrato; no explotable en la práctica).

**App (QA de los bloques 4 y 5)**
- Un `rejected` borra en silencio un grupo creado en local (o restaura la versión del servidor
  en una edición): falta un aviso a la persona.
- No se respeta `Retry-After` en los `429`; el sondeo reintenta a los 25 s como máximo.
- Si la app arranca sin red, la primera conexión no dispara un ciclo inmediato (espera al
  sondeo).
- El indicador solo escucha al motor desde que se monta la pantalla de inicio.
- `_reordenar` solo captura `ArgumentError`; un `pull` simultáneo puede hacer parpadear el
  orden antiguo.
- `_color` de `group_form.dart` duplica `colorDeGrupo` (código muerto con el neutro antiguo).
- Los grupos guardados con colores antiguos de la paleta conservan su tono (algunos por
  debajo de 3:1) hasta que se editan.
- Diseño P3 (`impeccable-t019.md`): la pulsación larga para reordenar no se descubre; Esc o
  Atrás descartan el formulario sin aviso; el estado vacío no explica qué es un grupo; el
  error de lectura local no ofrece reintento; los iconos del selector no muestran su nombre
  en escritorio; valorar Dynamic Color y un borrado con "Deshacer" cuando la 003 decida qué
  pasa con las tareas.

**Pendiente de la 001** (ya planificado en la pasada de pulido tras la 004, `specs/README.md`)
- S3, S4, S6, S7 y deuda 10.
