# Revisión de seguridad (modo guía) · 2026-12-02

Revisión del código fuente de la API, de los ficheros de despliegue y del manifiesto de Android,
más una comprobación local mínima contra la API de desarrollo. Se probó con datos ficticios y
nunca contra el VPS. No es la auditoría completa de seis fases de `/security-audit`: esa sigue
recomendada antes del primer despliegue real.

Código revisado (rama `main` en f1af5ed):

- API: `apps/api/src/app.ts`, `index.ts`, `config.ts`, `auth/*`, `sync/*`, `lib/rate-limit.ts`,
  `lib/logger.ts`, `routes/reset-pages.ts`.
- Despliegue: `deploy/Caddyfile`, `deploy/docker-compose.prod.yml`,
  `.github/workflows/deploy.yml`.
- Android: `apps/app/android/app/src/main/AndroidManifest.xml`.

## Hallazgos

### S1 · Sin límite de tamaño del cuerpo de las peticiones (confirmado · media)

**Qué pasa.** Ni la API ni Caddy limitan el tamaño del cuerpo:

- en la API, `app.ts` no usa `bodyLimit`;
- en Caddy, el `Caddyfile` no tiene `request_body { max_size }`.

**Quién y cómo.** Un actor sin autenticar puede enviar a una ruta pública, como
`POST /api/v1/auth/register`, un cuerpo de decenas de MB. Hono lo lee entero en memoria antes de
validar con Zod.

**Prueba local.** Un cuerpo de 50 MB a `/auth/register` se aceptó y respondió 202 en 361 ms. La
validación descartó el contenido, pero el proceso ya había cargado los 50 MB.

**Efecto.** Unas pocas peticiones simultáneas presionan la memoria del VPS pequeño, que se
comparte con otros servicios de DEVKOMP. El límite de peticiones por IP no lo evita: cuenta
peticiones, no bytes.

**Arreglo mínimo:**

- `bodyLimit` de Hono como middleware global, unos 64 KB;
- un límite propio más alto en `POST /api/v1/sync/push`: 200 cambios con título de 200 y notas
  de 2000 caracteres caben en menos de 1 MB, así que 2 MB basta;
- respuesta 413 con el sobre de error habitual;
- el mismo tope en Caddy como defensa en profundidad: `request_body { max_size 2MB }`;
- test de regresión: 413 por encima del límite y 2xx justo por debajo, en las dos rutas.

### S2 · Una sesión revocada sigue sincronizando hasta 15 minutos (observación · diseño aceptado)

**Qué pasa.** `auth/middleware.ts` valida solo la firma y la caducidad del JWT de acceso. No
consulta si la familia de sesión se revocó. Tras "cerrar sesión en todos los dispositivos", un
token de acceso emitido antes sigue sirviendo para `sync/pull` y `sync/push` hasta que caduca, en
15 min como máximo.

**Visto en T035 punto 1.** La app tardó 651 s en enterarse y las alarmas de ese intervalo sonaron.

**Por qué no es un fallo.** Es el compromiso conocido de los JWT de vida corta y está dentro del
plazo diseñado.

**Mejora posible, si se quiere cerrar la ventana:**

- incluir el id de familia en el JWT;
- que `sync/*` y las rutas de cuenta lo comprueben contra `sessions`, con una consulta indexada
  por petición;
- devolver 401, lo que dispararía el flujo de sesión caducada que ya existe.

**Decide el Director:** se valora para una spec futura, no es bloqueante.

### S3 · Informativos (sin acción inmediata)

- **Coste de Argon2id.** Cada registro o inicio de sesión usa ~19 MB (`memoryCost 19456`). El
  límite de peticiones por IP lo acota, pero muchas IP a la vez podrían saturar la CPU y la
  memoria. Si molesta, se puede poner un semáforo de concurrencia para el hash.
- **Mensaje de error en `push`.** "El id pertenece a otra cuenta" revela que ese UUID existe en
  otra cuenta. Los ids son UUID v4 aleatorios, así que no da nada útil a un atacante. Se deja.

## Controles verificados que están bien

- Contraseñas con Argon2id. Códigos de correo con un máximo de 5 intentos.
- Refrescos opacos y rotados, con detección de reutilización que revoca la familia.
- Cierre de sesión en todos los dispositivos (`revokeAllSessions`).
- En `push`, cada fila se filtra por `userId` (`ownRow`): no hay escritura cruzada entre cuentas.
  En `pull`, todas las consultas van acotadas al usuario.
- `config.ts` rechaza en producción los secretos JWT de ejemplo.
- El registrador oculta claves sensibles (`password`, `token`, `code`, etc.).
- Límite de peticiones por ruta. La IP se toma de `X-Forwarded-For` solo con `TRUST_PROXY`, y en
  producción la API no publica su puerto: solo Caddy la alcanza.
- Las páginas de restablecimiento de contraseña llevan CSP estricta y `Referrer-Policy: no-referrer`.
- `MAX_PUSH_CHANGES = 200` y longitudes máximas en los esquemas Zod.
- Android: `allowBackup="false"`; los tokens van en `flutter_secure_storage`.
- El despliegue usa secretos de GitHub Actions y no deja secretos en el repositorio.
