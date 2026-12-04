# Auditoría de seguridad completa · 2026-12-04

- **Herramienta:** skill `/security-audit` en modo auditoría completa, perfil `standard`, seis fases.
- **Revisión:** `main` en `bb1411a`.
- **Alcance:** `apps/api/`, `apps/app/`, `packages/contrato/`, `deploy/` y `.github/workflows/`.
- **Informe completo:** fuera del repositorio, en `~/security-audit-skill/taskillo/run-1/`:
  - `REPORT.md`
  - `FINDINGS-DETAIL.md`
  - `NEEDS-VALIDATION.md`
  - `findings.json`
  - `coverage-ledger.json`
- **Método:** lectura del código y pruebas en un sandbox Docker local sin salida a Internet, con PostgreSQL efímero, Mailpit y la API compilada desde el código actual en modo producción. Todos los datos eran ficticios. Nada se lanzó contra el VPS, Neon ni IONOS, y no se leyó ningún `.env`.

## Conclusión

**Ningún hallazgo bloquea el despliegue.** No hay hallazgos críticos, altos ni medios. Hay cuatro confirmados de severidad baja, todos de disponibilidad o abuso de recursos. Ninguno permite leer o escribir datos de otra cuenta ni saltarse la autenticación.

Conviene corregir pronto los hallazgos 1 y 4, que son baratos. También conviene revisar las notas de configuración de producción de la sección «Antes del primer despliegue».

Sobre la revisión previa (`.claude/informes/pulido-tras-004/seguridad-2026-12-02.md`):

- **S1 (límite de cuerpo):** comprobado de nuevo y suficiente. Un cuerpo de 70 KB en el login da 413. Un push sin token da 401 antes de leer el cuerpo.
- **S2 y S3:** no se vuelven a reportar.

## Hallazgos confirmados

Cada uno se reprodujo en el sandbox y pasó dos verificaciones independientes.

| # | Hallazgo | Severidad | Arreglo mínimo propuesto |
| :- | :- | :- | :- |
| 1 | **Bloqueo de cuenta ajena con los límites por correo.** `login:email` (5 en 15 min), `forgot:email` (3 por hora) y `register:email` (3 por hora) cuentan todos los intentos antes de comprobar nada. Un anónimo que conozca el correo deja a la víctima sin login nuevo ni recuperación: incluso su contraseña correcta recibe un 429. Las sesiones abiertas siguen funcionando. (`apps/api/src/lib/rate-limit.ts:122`, `routes/auth.ts:151`, `routes/recovery.ts:95`) | Baja | En login, contar solo los fallos de credenciales (patrón `peek` y registrar tras el fallo, como `changePasswordFailures`), indexados por correo e IP o con un umbral mayor. El límite por IP queda como freno principal. En forgot y register, limitar solo el envío del correo y responder siempre 202. Test: 5 fallos desde la IP A no dan 429 a un login correcto desde la IP B. |
| 2 | **Pushes concurrentes acaparan el pool de conexiones.** Cada `POST /sync/push` abre una transacción y espera el cerrojo del usuario con la conexión retenida. El pool es el de postgres-js por defecto (10). Con 10 pushes en vuelo de una cuenta, `GET /me` de otra cuenta pasó de 2–3 ms a 351–486 ms. El límite de 60 por minuto cuenta peticiones, no peticiones en vuelo. (`sync/push.ts:196`, `sync/lock.ts:14`, `db/client.ts:12`) | Baja | Admitir un solo push en vuelo por usuario (semáforo en memoria y 429 si ya hay uno). Fijar `lock_timeout` y `statement_timeout` en la transacción. Configurar `max` del pool de forma explícita. |
| 3 | **Los cambios de contraseña correctos no tienen límite.** El middleware de `/me/password` libera la reserva en toda respuesta que no sea 403. Cada cambio cuesta dos Argon2id (19 MiB). En bucle, el login de otro usuario pasó de 19–22 ms a 281–485 ms con 1 CPU. (`routes/me.ts:107-118`, `auth/password-reset.ts:101-106`) | Baja | Añadir un límite por usuario a los cambios correctos (por ejemplo 10 por hora) con `hit()`, además de la reserva de fallos. Test: el cambio número 11 en una hora da 429. |
| 4 | **`recurrenceDays` no tiene tope de elementos.** Ni `TaskInputBody` ni `TaskInput` tienen `.max()`. Un push de 1,8 MB con 300 000 elementos tarda 517 ms y bloquea el bucle de eventos: `/health` tardó 227 ms frente a 1–2 ms. Zod lo valida dos veces, una de ellas con el cerrojo tomado. La base de datos solo admite de 1 a 7 elementos. (`sync/schemas.ts:112` y `:137`) | Baja | Añadir `.max(7)` (o `.max(31)`) a `recurrenceDays` en los dos esquemas. Después, `pnpm contrato` y `dart run swagger_parser`. Test: 8 elementos WEEKLY se rechazan en el sobre. |

## Pendientes de validación

Estos candidatos no tienen severidad. Dependen de datos que no están en el repositorio o que no se pudieron observar en el sandbox.

| # | Candidato | Qué falta para decidir | Arreglo probable |
| :- | :- | :- | :- |
| 5 | **No hay cuota de filas ni de bytes por usuario en la sincronización.** Hasta unas 12 000 filas por minuto por cuenta, y `sync_changes` se conserva 90 días. | El límite de almacenamiento del plan de Neon y si tiene alertas o topes. | Cuota de filas por entidad y de bytes por usuario (rechazo `quota` en `applyUpsert`) y un tope de dispositivos. |
| 6 | **`/auth/refresh` sin limitador y filas rotadas de `sessions` que no se purgan** mientras el dispositivo siga vivo. | La cuota de Neon y la tasa que aguanta el VPS. | Limitador por IP y por familia en `/auth/refresh`, y purgar en el mantenimiento diario las filas rotadas de más de unas horas. |
| 7 | **Los límites de correo se multiplican con IPv6 y alias `+tag`.** La clave es la IP literal y el correo exacto, y no hay tope global de envíos. | Si el dominio de la API tiene registro AAAA y cuál es el límite de envíos de IONOS. | Agrupar IPv6 por `/64` en `clientIp`, normalizar `+tag` para el límite y poner un tope global de envíos por hora. |
| 8 | **La app puede reenviar un push de la cuenta A con el token de la cuenta B.** Si A cierra sesión y B entra en el mismo dispositivo mientras un push de A sigue en vuelo, y llega un 401, `_AuthInterceptor` reintenta con el token vigente (el de B). (`apps/app/lib/core/api_client.dart:88-117`) | Observar la carrera con un Dio real. La ventana es de 15 s o menos y exige un 401. | Guardar en `options.extra` el access usado y no reintentar si el `TokenStore` ya es de otra sesión. Cancelar el ciclo de sync con un `CancelToken` en `cerrarSesion`, `cerrarSesionEnTodos` y `sesionCaducada`. Se valida con un test de Dart con adaptador simulado. |

El número 8 es el único que cruzaría la frontera entre cuentas. Conviene comprobarlo primero con el test de Dart propuesto, que es barato.

## Antes del primer despliegue

Estas notas de endurecimiento no son hallazgos.

- Exigir `PUBLIC_BASE_URL` explícita y con https cuando `NODE_ENV=production`. Hoy su valor por defecto es `http://localhost:3000`, y de ella salen los enlaces de los correos.
- Exigir `sslmode=require` o `verify-full` en `DATABASE_URL` en producción, y validar también `dist/migrate.js`.
- Activar `requireTLS` en el transporte SMTP cuando `SMTP_SECURE=false`.
- Poner límites de memoria, CPU y pids, rotación de logs (`logging: max-size`) y un healthcheck en `deploy/docker-compose.prod.yml`.
- En `deploy.yml`, mover la reescritura de `API_IMAGE` después de que la migración termine bien. Proteger los tags `v*` en GitHub, porque hoy cualquier tag `v*` sobre cualquier commit despliega.
- Comprobar en el VPS qué IP ve la API detrás de Caddy y Docker. Con docker-proxy e IPv6 podría ser la del puente, y entonces todos los clientes compartirían el contador por IP.
- Firmar el APK de release con un keystore propio. Hoy usa la clave de depuración.

La lista completa está en `REPORT.md` del run. Entre otras cosas incluye:

- fijar acciones por SHA e imágenes por digest;
- el grupo `docker` del usuario de despliegue;
- la vida absoluta de la familia de refresh;
- un HMAC para el código de registro;
- el comentario de `token_store.dart`: en Windows `flutter_secure_storage` 11.2.0 usa un fichero DPAPI, no Credential Locker.

## Cobertura y límites del run

- Hay 24 unidades de cobertura: 16 cubiertas, 6 con hallazgo y 2 diferidas por presupuesto. Las diferidas no se revisaron:
  - la procedencia del código generado y de los lockfiles;
  - la resiliencia del proceso y de la base de datos: sin `statement_timeout`, sin manejo de `unhandledRejection` y logs de Docker sin rotación.
- El crítico de cobertura final pidió más trabajo, así que **no se afirma cobertura completa**.
- El coordinador subió el tope de agentes de 26 a 34; no lo pidió el usuario. Se gastaron 33.
- La app Flutter no se ejecutó. Su revisión fue solo de código.
