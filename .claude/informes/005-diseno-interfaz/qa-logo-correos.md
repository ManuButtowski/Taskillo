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

---

# Segunda revisión · 2026-12-14 (commit a5d996d, T005)

**Resultado:** PASS

## Tests ejecutados
- `pnpm typecheck`: OK. `pnpm build`: OK. `pnpm contrato`: sin diferencias.
- `pnpm test` (una sola pasada, PostgreSQL y Mailpit arriba): 40 ficheros, 926 tests aprobados, 0 fallidos, 247 s. Es la pasada completa limpia con `logo-ausente.test.ts` incluido que faltaba.
- Prueba sobre el código real compilado (`apps/api/dist`, script de Node, sin vitest): con el PNG, las tres plantillas llevan 1 adjunto, `<img>` y `cid:`. Con `apps/api/assets/logo-correo.png` renombrado temporalmente (revertido; `git status` limpio): no lanzan, `attachments` vacío, sin `<img` ni `cid:`, con la palabra «Taskillo» en texto, y asunto y texto plano idénticos byte a byte (636 caracteres de texto en ambos casos). Una sola línea en stderr con 6 plantillas generadas.
- Test nuevo sin el arreglo (`templates.ts` de `a5d996d~1` puesto temporalmente, revertido): falla en sus 2 tests con `ENOENT`. Con el arreglo, `logo-ausente.test.ts` + `mail.test.ts` juntos: 30 aprobados.

## Criterios de aceptación
- [x] Degradación si falta el PNG: las plantillas no lanzan; `register` y `forgot-password` (cuenta existente e inexistente) responden con el mismo estado y cuerpo que con el PNG (202 en ambas de recuperación, sin correo para la inexistente); el correo sale sin imagen. Comprobado por el test nuevo (que falla sin el arreglo) y por la prueba sobre `dist/`. Se cierra la fuga de existencia de cuenta (FR-019).
- [x] Con el PNG presente todo igual que en la primera revisión: HTML con `cid:taskillo-logo`, 1 adjunto; el test contra Mailpit se ejecuta (no se omite) y pasa.
- [x] El aviso `{"level":"warn","msg":"mail_logo_unavailable","code":"ENOENT"}` no lleva correo, código ni token (solo el código de error del sistema) y sale una sola vez por proceso (el test lo exige: `toHaveBeenCalledTimes(1)` y sin `@`, código ni `token`).
- [x] El test no renombra ficheros reales: simula `readFileSync` con `vi.doMock('node:fs')` solo para `logo-correo.png`; `afterEach` hace `doUnmock` y `restoreAllMocks`; el resto de ficheros de la batería pasa después sin interferencia. Reinicia módulos con `vi.resetModules()` para vaciar la caché del logo.
- [x] Resend, documentación oficial (`resend.com/docs/api-reference/emails/send-email`): el adjunto admite `filename`, `content` (buffer o cadena Base64), `content_type` y `content_id` (se referencia como `cid:<content_id>` en el HTML), todos en snake_case en la API REST. `ResendMailer` envía `filename`, `content` en base64, `content_type` y `content_id` con exactamente esos nombres; la duda de la primera revisión queda resuelta. (Solo falta una prueba real contra Resend tras desplegar.)
- [x] `git diff main..HEAD --stat`: no toca contrato, esquema, migraciones ni rutas (`auth.ts`, `recovery.ts`); solo `apps/api/src/mail/`, `assets/`, `Dockerfile`, tests, informes, `research.md` y `tasks.md`. `git log main..HEAD` sin líneas `Co-Authored-By` ni de atribución. `.claude/settings.json` no está en ningún commit (sigue modificado sin añadir).
- [x] Regla anotada en `reglas-de-errores.md` (guardia: `logo-ausente.test.ts`), párrafo «Sin el PNG» en `research.md` R9 y T005 en `tasks.md`.

## Hallazgos
1. **[leve]** El fallo de lectura se cachea para siempre (hasta reiniciar). Para un `ENOENT` es correcto (el fichero no aparecerá solo y evita reintentar en cada correo). Para un fallo transitorio (`EMFILE`, `EBUSY`, `EACCES` pasajero) el logo desaparecería de los correos hasta el siguiente reinicio, con un solo aviso en el log. Aceptable para un adorno; mejora opcional: no cachear el `null` si el código no es `ENOENT`, o reintentar cada N minutos.
2. **[leve]** Sigue pendiente de la primera revisión: no hay captura del correo en Mailpit en el informe (T004); el MIME se verificó por la API de Mailpit.
3. **[leve]** La degradación no tiene guardia al arrancar: si el PNG falta en producción, solo lo delata un aviso en el log y los correos van sin logo. Es el comportamiento pedido; conviene mirar el log tras el primer despliegue.
4. Nota de método: durante mi simulación con el PNG renombrado (unos segundos) estaba arrancando la batería completa; la batería pasó entera, así que no hubo efecto, pero la comprobación de `dist/` y la batería no deben solaparse en una próxima revisión.

## Condiciones abiertas (no bloquean)
- Manuel: revisar el aspecto en Mailpit y, tras desplegar, un correo real con Resend (o SMTP de IONOS) a Gmail y Outlook, incluido el modo oscuro.
- Tras el primer despliegue, comprobar que el log no contiene `mail_logo_unavailable`.
