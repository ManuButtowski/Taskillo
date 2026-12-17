// Páginas sin Bearer de las invitaciones (spec 008, contracts/api.md §5; research R7), fuera de
// /api/v1 y fuera del contrato OpenAPI (no son API de la app):
// - GET /invitacion: página estática. El token va en el fragmento (`#<token>`), que el navegador no
//   envía: la página no sabe quién invita ni lo refleja, no tiene scripts y lleva las cabeceras de
//   las páginas de recuperación (sin Referer, sin caché, CSP sin recursos de terceros).
// - GET /.well-known/assetlinks.json: App Links de Android, solo si se configura
//   ANDROID_APP_LINK_SHA256; sin ella, 404.
import { Hono } from 'hono';
import { PAGE_HEADERS } from './reset-pages.js';

export const ANDROID_PACKAGE = 'dev.devkomp.taskillo';

const PAGE = `<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<meta name="robots" content="noindex">
<title>Taskillo · Invitación</title>
<style>
*{box-sizing:border-box}
body{font-family:-apple-system,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;background:#F4F7FB;margin:0;padding:40px 16px;color:#0F172A;line-height:1.5}
main{max-width:420px;margin:0 auto;background:#fff;padding:24px;border:1px solid #E2E8F0;border-radius:16px}
h1{font-size:22px;font-weight:500;margin:0 0 12px}
p{margin:0 0 12px}
ol{margin:0 0 12px;padding-left:20px}
.sub{color:#475569}
</style>
</head>
<body>
<main>
<h1>Te han invitado a Taskillo</h1>
<p>Para aceptar la invitación, abre la app Taskillo con tu cuenta:</p>
<ol>
<li>Ve a <strong>Social</strong> y pulsa <strong>Añadir amigo</strong>.</li>
<li>Elige <strong>Tengo una invitación</strong> y pega este enlace completo.</li>
</ol>
<p class="sub">Si aún no tienes la app, instálala y crea tu cuenta antes de pegar el enlace.</p>
</main>
</body>
</html>
`;

export function invitePageRoutes(options: { androidAppLinkSha256: string[] }) {
  const r = new Hono();
  r.get('/invitacion', (c) => c.html(PAGE, 200, PAGE_HEADERS));
  r.get('/.well-known/assetlinks.json', (c) => {
    if (options.androidAppLinkSha256.length === 0) return c.notFound();
    return c.json([
      {
        relation: ['delegate_permission/common.handle_all_urls'],
        target: {
          namespace: 'android_app',
          package_name: ANDROID_PACKAGE,
          sha256_cert_fingerprints: options.androidAppLinkSha256,
        },
      },
    ]);
  });
  return r;
}
