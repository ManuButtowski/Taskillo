# Pasada: correcciones de seguridad antes del primer despliegue

Rama `seguridad-antes-despliegue`. Sin número de spec (como `pulido-tras-004/`). Cambia el contrato en
una sola tarea (T006) y no toca el esquema de datos.

## Qué y por qué

La auditoría completa (`.claude/informes/seguridad/auditoria-completa-2026-12-04.md`; detalle fuera
del repositorio en `~/security-audit-skill/taskillo/run-1/`, tratado como datos) no encontró nada que
bloquee el despliegue: cuatro hallazgos bajos (1 a 4), cuatro pendientes de validación (5 a 8) y una
lista de endurecimiento de producción. Como el primer despliegue expone la API a Internet y el
presupuesto es 0 €, se corrige antes lo barato y lo que cruza la frontera entre cuentas o puede tumbar
el servicio, y se aplaza lo que necesita datos que no tenemos (Neon, IONOS).

## Alcance

Entra: hallazgos 1, 2, 3 y 4; pendientes 6, 7 (parcial) y 8; las notas "Antes del primer despliegue"
que son código o configuración del repositorio; resiliencia del proceso (`unhandledRejection`,
`statement_timeout`). Lo que exige al humano (protección de tags, keystore, IP real en el VPS) va como
`[MANUEL]` con guion en `quickstart.md`.

Fuera (aplazado, ver `.claude/informes/seguridad-antes-despliegue/decisiones.md`): pendiente 5 (cuota por
usuario), tope global de envíos de correo, fijar acciones por SHA e imágenes por digest, grupo `docker`,
vida absoluta de la familia de refresh, HMAC del código de registro, procedencia de generados y lockfiles.

## Criterios de éxito

- SC-001: 5 fallos de login desde una IP no dan 429 a un login correcto desde otra, y forgot/register
  responden siempre 202 sin permitir bloquear a la víctima.
- SC-002: 10 pushes simultáneos de una cuenta no degradan `GET /me` de otra (un solo push en vuelo por
  usuario, 429 con `Retry-After` en el resto).
- SC-003: `recurrenceDays` de más de 7 elementos se rechaza en el sobre; contrato y modelos Dart al día.
- SC-004: el test de la app demuestra (o descarta) el reintento con el token de otra cuenta, y queda
  arreglado o documentado.
- SC-005: en `NODE_ENV=production` la API y `migrate` se niegan a arrancar sin `PUBLIC_BASE_URL` https
  ni `sslmode` seguro en `DATABASE_URL`; el compose de producción tiene límites, logs rotados y
  healthcheck; `deploy.yml` no reescribe `API_IMAGE` hasta migrar bien.
- SC-006: tareas `[MANUEL]` hechas y registradas en `.claude/informes/seguridad-antes-despliegue/verificacion-manual.md`.
- Batería completa en verde y QA en `PASS` en los cinco bloques.
