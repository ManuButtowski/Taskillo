# Tasks: Logo real en los correos (corrección de la 005, diferencia 54 / T028)

**Input**: `specs/005-diseno-interfaz/research.md` (R9, actualización 2026-12-14) y
`.claude/informes/005-diseno-interfaz/decisiones.md`. Rama `pulido-logo-correos`.

**Formato**: `- [ ] Txxx Descripción con ruta`. Una tarea, sus tests y un commit. Todas con Sonnet
(ninguna es `[OPUS]`: no toca sincronización, privacidad, esquema ni motor de ocurrencias).
Un solo bloque; sin `[QA]` propio: lo revisa QA una vez al acabar, por tocar el envío de correo.

**No se toca**: contrato OpenAPI (`pnpm contrato` no debe dar diferencias), esquema y migraciones,
`.claude/settings.json`, asuntos, texto plano ni respuestas de las rutas (`auth.ts` y `recovery.ts`
no cambian: ya hacen `{ to, ...plantilla }`).

## Bloque único — Logo CID (orden obligatorio)

- [x] T001 Recurso y transporte. (a) Generar `apps/api/assets/logo-correo.png` desde
  `specs/005-diseno-interfaz/marca/logo.svg` (no se redibuja) a 64 x 64 px, transparente, pocos KB
  (herramienta a elección: Docker con ImageMagick/rsvg, o un script puntual; anotar el comando en
  `specs/005-diseno-interfaz/marca/README.md`). (b) `MailMessage.attachments?: MailAttachment[]`
  (`filename`, `content: Buffer`, `contentType`, `cid`) en `apps/api/src/mail/mailer.ts`. (c)
  `SmtpMailer` pasa `attachments` a nodemailer (`cid` + `contentDisposition: 'inline'`);
  `ResendMailer` los envía como `attachments` con `content` en base64, `content_type` y
  `content_id` (comprobar el nombre de los campos en la documentación de Resend). Sin adjuntos el
  cuerpo enviado es idéntico al actual. (d) `apps/api/Dockerfile`: `COPY --from=build
  /repo/apps/api/assets ./assets` en la imagen final. Tests en `apps/api/test/mail/mail.test.ts`:
  `SmtpMailer` con `jsonTransport`/transporte simulado y `ResendMailer` con `fetch` simulado
  incluyen el adjunto con cid e `image/png`; sin adjunto, mismo cuerpo que antes.
- [x] T002 Plantillas. `apps/api/src/mail/templates.ts`: `loadLogo()` lee el PNG una vez (caché),
  ruta con `import.meta.url` + `../../assets/logo-correo.png` (vale en `src/` y `dist/`); la
  celda de la marca pasa de cuadro de texto a `<img src="cid:taskillo-logo" width="32" height="32"
  alt="Taskillo" style="display:block;border:0">` junto a la palabra "Taskillo" (texto, se conserva
  `data-marca="taskillo"`); las tres plantillas devuelven `attachments` con ese cid. Asuntos y
  texto plano no cambian. Actualizar el comentario de cabecera (ya no es "plan A").
- [x] T003 Tests y guardias. En `mail.test.ts`: (1) cada HTML contiene exactamente un `<img` con
  `src="cid:taskillo-logo"` y `alt="Taskillo"`; sigue sin `<svg`, `data:`, `url(`, `<link`,
  `<style` ni más `http(s):` que el enlace de recuperación (se retoca el test "sin imágenes"
  de T028: ahora admite solo esa `<img>`); (2) cada plantilla trae un adjunto con ese `cid`,
  `contentType: 'image/png'` y cabecera PNG real (`89 50 4E 47`), de menos de 10 KB; (3)
  asuntos y texto plano idénticos (los tests de T028 ya los fijan, no se tocan); (4) guardia
  del despliegue (principio IX): un test lee `apps/api/Dockerfile` y exige el `COPY` de
  `assets`, para que el PNG no falte en la imagen; (5) integración con Mailpit (el
  `describe.skipIf(!mailpitUp)` que ya existe): el mensaje llega con un adjunto inline
  `image/png` y `Content-ID`; se omite si Mailpit no está. Anotar en
  `.claude/informes/reglas-de-errores.md` el guardia del Dockerfile. Actualizar la diferencia
  54 (`.claude/informes/005-diseno-interfaz/diferencias.md`: resuelta con plan B) y una fila en
  `decisiones.md` de la 005.
- [x] T004 (cierre) `pnpm typecheck`, `pnpm test`, `pnpm build`, `pnpm contrato` (sin cambios en
  `packages/contrato/`) y, si Docker está disponible, `docker build -f apps/api/Dockerfile .` y
  `docker run --rm --entrypoint ls <imagen> assets` para ver el PNG. Enviar un correo real contra
  Mailpit local y dejar una captura en `.claude/informes/005-diseno-interfaz/`.
- [x] T005 Corrección del informe de QA (`qa-logo-correos.md`): `loadLogo()` degrada a `null` si falta el
  PNG (aviso único, fallo cacheado); plantillas sin `<img>` ni adjunto; tests en
  `apps/api/test/mail/logo-ausente.test.ts` (plantillas y rutas `register`/`forgot-password`).

## Cómo se prueba

Tests de la API (Vitest) con Mailpit levantado (`docker compose up -d mailpit`); build de la
imagen; `pnpm contrato` sin diferencias. Orden: T001 -> T002 -> T003 -> T004.

## Condición abierta (no bloquea el cierre ni el PR)

Revisión manual de Manuel: (1) en Mailpit local, el logo se ve igual que el de la app en los tres
correos (registro, ya tienes cuenta, recuperación); (2) tras desplegar, un correo real a Gmail y a
Outlook (web y app): logo visible, sin aparecer como adjunto descargable, y con imágenes bloqueadas
se lee "Taskillo". Si falla en un cliente, se abre una corrección aparte.
