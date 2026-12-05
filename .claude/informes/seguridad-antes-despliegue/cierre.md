# Cierre · pasada de seguridad antes del despliegue · 2026-12-05

**Estado: cerrada con condiciones.** El código está terminado y los cuatro bloques están en PASS. Las condiciones son las tareas `[MANUEL]` (T018 a T020) y dos comprobaciones contra servicios reales; no bloquean el cierre del código pero sí el primer despliegue.

## Batería (T021)
La batería completa está en `qa-2026-12-05-bloque4-y-cierre.md` (API, app, `pnpm contrato` y modelos Dart al día, actionlint, compose, APK debug y release sin `key.properties`). No hay `bateria.md` aparte. Tras ese informe se añadió T012c (commit e19e764), con test; los tests de db/config y `pnpm typecheck` pasan.

## Qué se corrigió frente a la auditoría (`auditoria-completa-2026-12-04.md`)
- **H1:** login cuenta solo fallos; forgot y register limitan solo el envío y responden siempre 202.
- **H2:** semáforo de un push por usuario (429 con `Retry-After`), `lock_timeout`, `statement_timeout` y `DB_POOL_MAX` (con control de valor vacío o 0, T012b).
- **H3:** endurecimiento de producción: `PUBLIC_BASE_URL` https obligatoria, `sslmode` seguro único en API y migrate (T013 y T012c), `SMTP_REQUIRE_TLS`, límites de recursos, healthcheck y rotación de logs en el compose, firma del APK de release por `key.properties`.
- **H4:** `.max(7)` en `recurrenceDays` (único cambio de contrato; contrato y modelos Dart regenerados).
- **P6:** limitador en `/auth/refresh` y purga de sesiones rotadas de más de 24 h.
- **P7 (parcial):** IPv6 por `/64` y normalización de `+tag` en la clave de límite.
- **P8:** carrera del 401 del push entre cuentas reproducida con test (T009) y corregida (T010); guardián de dueño con test (T012a).
- **Resiliencia:** `unhandledRejection`, cierre con gracia y `statement_timeout` global (T008).
- **Despliegue:** `API_IMAGE` solo se reescribe tras migrar bien; el tag `v*` exige commit en `main` (T016).

## Deuda leve acumulada (de los QA)
- `normalizeIp` no reconoce la IPv4 mapeada en hexadecimal (Node y Caddy emiten la forma con puntos).
- Sin test de tiempo constante en forgot/register (lo garantiza `waitFloor`).
- Refresh con token purgado da 401 sin revocar la familia, y fuerza bruta distribuida por cuenta sin tope global (ambas aceptadas).
- `PushGate` en memoria: válido con un único proceso. `lock_timeout` (5 s) y `statement_timeout` de sync (20 s) fijos.
- Sin test explícito de máximo 7 `recurrenceDays` en los motores.
- `save()` de sesión no cancela el CancelToken anterior (sin fallo observable); `Future.delayed(Duration.zero)` en tests de `api_client`.
- Healthcheck del compose no probado con la imagen real de producción.
- Si `up --wait` falla tras migrar, el rollback es manual (runbook; imagen anterior en `.deploy-previous-image`).
- El mensaje de error de `PUBLIC_BASE_URL` es fijo, sin test de que no filtra el valor.

## Aplazado (ver `decisiones.md`)
- P5: cuota de filas y bytes por usuario (revisar antes de abrir el registro al público).
- Tope global de envíos de correo (necesita el límite real de IONOS).
- Cadena de suministro: procedencia de generados y lockfiles, acciones por SHA, imágenes por digest, grupo `docker`.
- Vida absoluta de la familia de refresh, HMAC del código de registro, S2 de la pasada anterior.

## Pendiente para Manuel antes del primer despliegue
1. **T018** Keystore de release: generarlo, guardarlo fuera del repositorio con copia, crear `key.properties` y compilar el APK de release (`quickstart.md`, parte A).
2. **T019** Proteger los tags `v*` en GitHub (`quickstart.md`, parte B).
3. **T020** En el VPS, comprobar la IP real que ve la API detrás de Caddy y Docker (docker-proxy, IPv6), ajustar `clientIp`/Caddy si es la del puente, y anotar si el dominio tiene registro AAAA (parte C).
4. **Prueba de `statement_timeout` contra Neon:** confirmar que la conexión con las opciones de arranque (también con el pooler de Neon) funciona y aplica el tiempo.
5. **T033 del pulido** (pendiente de la pasada anterior).
6. `/security-audit` o revisión final antes de abrir el registro al público, y revisar P5.
