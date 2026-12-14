# QA 005 · logo real en los correos (rama pulido-logo-correos) · 2026-12-14

**Resultado:** FAIL

## Tests ejecutados
- `pnpm typecheck`: OK. `pnpm build`: OK. `pnpm contrato`: sin diferencias (git limpio salvo `.claude/settings.json`, ajeno).
- `pnpm test`: 39 ficheros, 924 tests aprobados, 0 fallidos (Mailpit y PostgreSQL arriba; el test contra Mailpit se ejecutó, no se omitió).
- Guardia del Dockerfile: quitado temporalmente el `COPY` de assets, el test "el Dockerfile copia apps/api/assets" falla; revertido.
- `docker build -f apps/api/Dockerfile .`: OK; `assets/logo-correo.png` (2622 B) está en la imagen y `dist/mail/templates.js` la carga desde `/app`. Imagen de prueba borrada.
- Ruta del logo: carga bien desde `src/` (vitest) y desde `dist/` (node) y desde el contenedor.
- Mensaje real en Mailpit: parte `image/png`, `Content-ID: <taskillo-logo>`, `Content-Disposition: inline`.

## Criterios de aceptación
- [x] Solo cambia el envío: `git diff main..HEAD` toca `apps/api/src/mail/`, `assets/`, `Dockerfile`, su test y documentación. `auth.ts`, `recovery.ts`, `background.ts`, `FakeMailer`, esquema y contrato intactos; asuntos y texto plano sin cambios.
- [x] HTML: un único `<img src="cid:taskillo-logo" alt="Taskillo">`; sin svg, data:, url(, link, style ni URL remota salvo el enlace; escapado intacto; adjunto constante sin datos de cuenta.
- [x] SMTP: inline con cid y `contentDisposition: 'inline'` (Mailpit: Inline=1, Attachments=0). Resend: `content` base64, `content_type`, `content_id` (coincide con la API de Resend); sin adjuntos el cuerpo es idéntico.
- [x] PNG: 64x64 RGBA, 2,6 KB, es el logo real (T con marca de verificación y degradado azul), se ve nítido; el azul medio se lee sobre blanco y sobre el azul suave, y sobre fondo oscuro con contraste aceptable.
- [x] Sin líneas de atribución en `git log main..HEAD`, sin secretos, `.claude/settings.json` fuera de los commits.
- [ ] Degradación si falta el PNG: falla (hallazgo 1).

## Hallazgos
1. **[grave]** Si falta el PNG, el fallo rompe el flujo y filtra si existe la cuenta.
   - `loadLogo()` usa `readFileSync` y las plantillas se evalúan de forma síncrona en el manejador de la ruta, antes de `sendInBackground` (`recovery.ts`: `{ to, ...passwordResetEmail(link) }`; `auth.ts`: `registrationCodeEmail(...)` / `alreadyRegisteredEmail()`), así que la excepción no la recoge el `.catch` del envío en segundo plano.
   - Reproducción: con `apps/api/assets/logo-correo.png` renombrado, `passwordResetEmail('h')` lanza `ENOENT` (comprobado sobre `dist/`).
   - Esperado: degradar (enviar sin imagen) o fallar claro al arrancar. Obtenido: `POST /auth/forgot-password` da 500 solo si la cuenta existe (202 si no existe: distingue cuentas, contra FR-019) y `POST /auth/register` da 500 siempre, con el código ya creado.
   - Probabilidad baja (el COPY está guardado por test y la imagen lo lleva), pero el requisito era degradar sin romper ni filtrar.
   - Guardia propuesto: (a) cargar el logo al arrancar (`loadLogo()` en `createApp`/`index.ts`) para que falle al iniciar, y/o (b) en `loadLogo()` capturar el error, registrarlo y devolver las plantillas sin `attachments` ni `<img>`; añadir test "sin el PNG, las rutas de registro y recuperación responden 202" (mock de `fs`/ruta inexistente). Anotarlo en `reglas-de-errores.md`.
2. **[leve]** T004 pedía dejar una captura del correo en `.claude/informes/005-diseno-interfaz/` y no hay ninguna imagen. No he podido abrir el visor de Mailpit en el navegador; he verificado el MIME por la API de Mailpit.
3. **[leve]** El tiempo de respuesta no cambia de forma apreciable: la primera lectura del PNG es de milisegundos, una sola vez, y el suelo de tiempo (`waitFloor`) la absorbe. Sin hallazgo, solo nota.

## Condiciones abiertas (no bloquean)
- Manuel: revisar el aspecto en Mailpit y, tras desplegar, un correo real a Gmail y Outlook (incluido modo oscuro).
- Re-revisión tras corregir el hallazgo 1: solo `templates.ts`, su test y las rutas de registro/recuperación.
