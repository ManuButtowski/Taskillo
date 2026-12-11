// Páginas HTML de la recuperación de contraseña (lámina 4, FR-024, research R10). Sin
// recursos externos: estilos en el <style> en línea y el logo y los iconos como <svg> en
// línea (no se descargan; la CSP no cambia).
import { escapeHtml } from '../mail/templates.js';

/** Cabeceras de toda página que maneja un token: sin referer, sin caché y sin recursos de terceros. */
export const PAGE_HEADERS = {
  'Referrer-Policy': 'no-referrer',
  'Cache-Control': 'no-store',
  'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'",
  'X-Content-Type-Options': 'nosniff',
} as const;

const FORM_ACTION = '/api/v1/auth/reset-password';

// Trazados de `specs/005-diseno-interfaz/marca/logo.svg`, sin `xmlns` (en HTML no hace
// falta) y con identificadores propios para el degradado y la máscara.
const CHECK_PATH =
  'M 34.021 61.519 L 45.324 70.201 L 76.482 42.408 A 2.200 2.200 0 0 1 79.518 45.592 L 48.054 77.677 ' +
  'A 3.700 3.700 0 0 1 43.163 77.868 L 29.979 66.481 A 3.200 3.200 0 0 1 34.021 61.519 Z';
const LOGO =
  `<svg class="logo" viewBox="13.25 16.5 72 72" width="36" height="36" aria-hidden="true" focusable="false">` +
  `<defs><linearGradient id="tk-g" gradientUnits="userSpaceOnUse" x1="85.25" y1="16.5" x2="13.25" y2="88.5">` +
  `<stop offset="0" stop-color="#5BB8F0"/><stop offset="1" stop-color="#2C82DC"/></linearGradient>` +
  `<mask id="tk-m" maskUnits="userSpaceOnUse" x="0" y="0" width="100" height="100">` +
  `<rect x="0" y="0" width="100" height="100" fill="#fff"/>` +
  `<path d="${CHECK_PATH}" fill="#000" stroke="#000" stroke-width="8.5" stroke-linejoin="round"/></mask></defs>` +
  `<path d="M 41.75 70 L 41.75 39.5 L 22 39.5 L 28.5 30 L 72 30 L 65.5 39.5 L 52.25 39.5 L 52.25 70" ` +
  `mask="url(#tk-m)" fill="none" stroke="url(#tk-g)" stroke-width="4.5" stroke-linejoin="round" stroke-linecap="butt"/>` +
  `<path d="${CHECK_PATH}" fill="url(#tk-g)"/></svg>`;

// Iconos de 24 × 24 (trazados de Material Icons, Apache 2.0).
function icon(path: string, size = 24): string {
  return `<svg viewBox="0 0 24 24" width="${size}" height="${size}" aria-hidden="true" focusable="false"><path fill="currentColor" d="${path}"/></svg>`;
}
const ICON_DONE = icon('M9 16.17 4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z');
const ICON_LINK_OFF = icon(
  'M17 7h-4v1.9h4c1.71 0 3.1 1.39 3.1 3.1 0 1.43-.98 2.63-2.31 2.98l1.46 1.46C20.88 15.61 22 13.95 22 12c0-2.76-2.24-5-5-5zm-1 4h-2.19l2 2H16zM2 4.27l3.11 3.11C3.29 8.12 2 9.91 2 12c0 2.76 2.24 5 5 5h4v-1.9H7c-1.71 0-3.1-1.39-3.1-3.1 0-1.59 1.21-2.9 2.76-3.07L8.73 11H8v2h2.73L13 15.27V17h1.73l4.01 4L20 19.74 3.27 3 2 4.27z',
);
const ICON_ERROR = icon(
  'M11 15h2v2h-2zm0-8h2v6h-2zm.99-5C6.47 2 2 6.48 2 12s4.47 10 9.99 10C17.52 22 22 17.52 22 12S17.52 2 11.99 2zM12 20c-4.42 0-8-3.58-8-8s3.58-8 8-8 8 3.58 8 8-3.58 8-8 8z',
  20,
);

function errorNotice(message: string): string {
  return `<div class="aviso error" role="alert">${ICON_ERROR}<p>${escapeHtml(message)}</p></div>`;
}

function layout(body: string): string {
  return `<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>Taskillo · Nueva contraseña</title>
<style>
*{box-sizing:border-box}
body{font-family:-apple-system,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;background:#F4F7FB;margin:0;padding:40px 16px;color:#0F172A;line-height:1.5}
header{display:flex;align-items:center;justify-content:center;gap:10px;margin:0 0 24px}
header span{font-size:22px;font-weight:700}
main{max-width:420px;margin:0 auto;background:#fff;padding:24px;border:1px solid #E2E8F0;border-radius:16px}
h1{font-size:22px;font-weight:500;margin:0 0 6px}
p{margin:0 0 12px}
.sub{color:#475569;margin-bottom:20px}
label{display:block;margin:0 0 6px;font-size:14px;color:#1565C0;font-weight:500}
input[type=password]{width:100%;padding:12px 14px;font-size:16px;color:#0F172A;border:1px solid #737E8F;border-radius:8px;background:#fff}
input[type=password]:focus{outline:none;border:2px solid #1565C0;padding:11px 13px}
small{display:block;margin:6px 14px 0;font-size:12px;color:#475569}
button{width:100%;margin-top:24px;background:#1565C0;color:#fff;border:0;padding:12px 16px;font-size:15px;font-weight:600;border-radius:24px;cursor:pointer}
button:hover{background:#0F4F99}
button:focus-visible{outline:3px solid #90C2F9;outline-offset:2px}
.icono{display:flex;align-items:center;justify-content:center;width:44px;height:44px;border-radius:50%;margin:0 0 16px}
.icono.ok{background:#E3F4E8;color:#1B7F3B}
.icono.mal{background:#FDECEC;color:#C62828}
.aviso{display:flex;gap:10px;align-items:flex-start;padding:12px 14px;border-radius:12px;margin:0 0 16px}
.aviso p{margin:0}
.aviso svg{flex:none;margin-top:1px}
.aviso.error{background:#FDECEC;color:#8A1C1C}
.aviso.error svg{color:#C62828}
</style>
</head>
<body>
<header>${LOGO}<span>Taskillo</span></header>
<main>
${body}
</main>
</body>
</html>
`;
}

export function resetFormPage(token: string, error?: string): string {
  return layout(
    `<h1>Nueva contraseña</h1>
<p class="sub">Al cambiarla se cerrará la sesión en todos tus dispositivos.</p>
${error ? errorNotice(error) : ''}
<form method="post" action="${FORM_ACTION}">
<input type="hidden" name="token" value="${escapeHtml(token)}">
<label for="newPassword">Elige tu nueva contraseña</label>
<input id="newPassword" name="newPassword" type="password" autocomplete="new-password" minlength="10" maxlength="128" required aria-describedby="ayuda">
<small id="ayuda">Al menos 10 caracteres.</small>
<button type="submit">Cambiar contraseña</button>
</form>`,
  );
}

export function resetDonePage(): string {
  return layout(
    `<div class="icono ok">${ICON_DONE}</div>
<h1>Contraseña cambiada</h1>
<p class="sub">Tu contraseña se ha cambiado y se ha cerrado la sesión en todos tus dispositivos. Ya puedes volver a Taskillo e iniciar sesión con la contraseña nueva.</p>`,
  );
}

export function resetInvalidPage(): string {
  return layout(
    `<div class="icono mal">${ICON_LINK_OFF}</div>
<h1>Enlace no válido</h1>
${errorNotice('Este enlace no es válido o ha caducado. Puede que ya lo hayas usado.')}
<p>Vuelve a Taskillo y pide un enlace nuevo desde «He olvidado mi contraseña».</p>`,
  );
}
