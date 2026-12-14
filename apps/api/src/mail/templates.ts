// Plantillas de correo en español (texto y HTML). El logo viaja incrustado (cid), sin recursos remotos.
import { readFileSync } from 'node:fs';
import type { MailAttachment, MailMessage } from './mailer.js';

type Template = Pick<MailMessage, 'subject' | 'text' | 'html'> & { attachments: MailAttachment[] };

export const LOGO_CID = 'taskillo-logo';

let logoCache: MailAttachment | null | undefined;

/**
 * Lee una vez el PNG del logo (ruta válida desde src/ y desde dist/) y lo guarda en memoria.
 * El logo es decorativo: si no se puede leer, se registra un aviso una sola vez (sin datos de
 * cuentas) y devuelve null; el correo sale sin imagen y el flujo no cambia. El fallo también se
 * guarda, así no se reintenta la lectura en cada correo.
 */
function loadLogo(): MailAttachment | null {
  if (logoCache === undefined) {
    try {
      const content = readFileSync(new URL('../../assets/logo-correo.png', import.meta.url));
      logoCache = { filename: 'taskillo-logo.png', content, contentType: 'image/png', cid: LOGO_CID };
    } catch (err) {
      logoCache = null;
      const code = (err as { code?: unknown } | null)?.code;
      console.warn(
        JSON.stringify({ level: 'warn', msg: 'mail_logo_unavailable', code: typeof code === 'string' ? code : undefined }),
      );
    }
  }
  return logoCache;
}

function logoAttachments(): MailAttachment[] {
  const logo = loadLogo();
  return logo ? [logo] : [];
}

export const REGISTER_CODE_TTL_MINUTES = 30;
export const RESET_TOKEN_TTL_MINUTES = 60;

export function escapeHtml(value: string): string {
  return value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

/** Muestra el código de 8 caracteres como ABCD-EFGH (ya con guion se devuelve igual). */
export function formatRegistrationCode(code: string): string {
  const clean = code.replaceAll('-', '').toUpperCase();
  return clean.length === 8 ? `${clean.slice(0, 4)}-${clean.slice(4)}` : clean;
}

// Diseño de la lámina 3 (FR-023, research R9 plan B): tablas y estilos en línea, lo
// único fiable en los clientes de correo. La marca es el logo real, un PNG de 64 px
// incrustado como cid:taskillo-logo y mostrado a 32 px, junto a la palabra "Taskillo" en
// texto (si el cliente bloquea imágenes, se lee igual). El único enlace es el de
// recuperación. Colores del tema claro.
const FONT = "-apple-system,'Segoe UI',Roboto,Helvetica,Arial,sans-serif";
const C = {
  page: '#F4F7FB',
  card: '#FFFFFF',
  border: '#E2E8F0',
  text: '#0F172A',
  muted: '#475569',
  primary: '#1565C0',
  primarySoft: '#DCEBFB',
  onPrimarySoft: '#0B3F7A',
};

/** Marca del correo: con logo, la imagen cid junto a la palabra; sin él, solo la palabra. */
function brand(hasLogo: boolean): string {
  return (
    `<table role="presentation" data-marca="taskillo" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 20px">` +
    `<tr>` +
    (hasLogo
      ? `<td style="width:32px;height:32px"><img src="cid:${LOGO_CID}" width="32" height="32" alt="Taskillo" ` +
        `style="display:block;border:0"></td>` +
        `<td style="padding-left:10px;font-family:${FONT};font-size:20px;font-weight:700;color:${C.text}">Taskillo</td>`
      : `<td style="font-family:${FONT};font-size:20px;font-weight:700;color:${C.text}">Taskillo</td>`) +
    `</tr></table>`
  );
}

const P = 'style="margin:0 0 12px"';
const IGNORE = 'Si no has sido tú, puedes ignorar este correo.';

function layout(title: string, bodyHtml: string, footer: string = IGNORE): string {
  const hasLogo = loadLogo() !== null;
  return (
    `<!doctype html><html lang="es"><head><meta charset="utf-8">` +
    `<meta name="viewport" content="width=device-width,initial-scale=1"><title>${escapeHtml(title)}</title></head>` +
    `<body style="margin:0;padding:0;background:${C.page}">` +
    `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:${C.page}">` +
    `<tr><td align="center" style="padding:24px 12px">` +
    `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" ` +
    `style="max-width:480px;background:${C.card};border:1px solid ${C.border};border-radius:12px">` +
    `<tr><td style="padding:28px 24px;font-family:${FONT};font-size:15px;line-height:1.55;color:${C.text}">` +
    brand(hasLogo) +
    `<p ${P}>Hola,</p>` +
    bodyHtml +
    `<p style="margin:24px 0 0;font-size:12px;color:${C.muted}">${escapeHtml(footer)}</p>` +
    `</td></tr></table></td></tr></table></body></html>`
  );
}

export function registrationCodeEmail(code: string): Template {
  const shown = formatRegistrationCode(code);
  return {
    subject: 'Tu código para crear la cuenta de Taskillo',
    text:
      `Hola,\n\nTu código para crear la cuenta de Taskillo es: ${shown}\n\n` +
      `Escríbelo en la app. Caduca en ${REGISTER_CODE_TTL_MINUTES} minutos.\n\n` +
      `Si no has sido tú, puedes ignorar este correo.\n`,
    attachments: logoAttachments(),
    html: layout(
      'Código de registro',
      `<p ${P}>Tu código para crear la cuenta de Taskillo es:</p>` +
        `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:4px 0 16px">` +
        `<tr><td align="center" style="padding:18px 12px;background:${C.primarySoft};border-radius:10px;` +
        `font-family:${FONT};font-size:30px;font-weight:700;letter-spacing:4px;color:${C.onPrimarySoft}">` +
        `${escapeHtml(shown)}</td></tr></table>` +
        `<p ${P}>Escríbelo en la app. Caduca en ${REGISTER_CODE_TTL_MINUTES} minutos.</p>`,
    ),
  };
}

export function alreadyRegisteredEmail(): Template {
  return {
    subject: 'Ya tienes una cuenta en Taskillo',
    text:
      'Hola,\n\nAlguien ha intentado crear una cuenta con este correo, pero ya tienes cuenta en Taskillo.\n\n' +
      'Inicia sesión o, si no recuerdas la contraseña, recupérala desde la pantalla de acceso.\n\n' +
      'Si no has sido tú, puedes ignorar este correo.\n',
    attachments: logoAttachments(),
    html: layout(
      'Ya tienes cuenta',
      `<p ${P}>Alguien ha intentado crear una cuenta con este correo, pero <strong>ya tienes cuenta</strong> en Taskillo.</p>` +
        `<p ${P}>Inicia sesión o, si no recuerdas la contraseña, recupérala desde la pantalla de acceso.</p>`,
    ),
  };
}

export function passwordResetEmail(link: string): Template {
  const href = escapeHtml(link);
  return {
    subject: 'Recupera tu contraseña de Taskillo',
    text:
      `Hola,\n\nHas pedido recuperar tu contraseña. Abre este enlace para elegir una nueva:\n\n${link}\n\n` +
      `El enlace caduca en ${RESET_TOKEN_TTL_MINUTES / 60} hora y solo se puede usar una vez.\n\n` +
      `Si no has sido tú, puedes ignorar este correo: tu contraseña no cambiará.\n`,
    attachments: logoAttachments(),
    html: layout(
      'Recuperar contraseña',
      `<p ${P}>Has pedido recuperar tu contraseña. Pulsa el botón para elegir una nueva:</p>` +
        `<table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:4px 0 12px">` +
        `<tr><td style="background:${C.primary};border-radius:8px">` +
        `<a href="${href}" style="display:inline-block;padding:12px 20px;font-family:${FONT};font-size:15px;` +
        `font-weight:600;color:#FFFFFF;text-decoration:none">Cambiar contraseña</a></td></tr></table>` +
        `<p style="margin:0 0 12px;font-size:12px;color:${C.muted};word-break:break-all">${href}</p>` +
        `<p ${P}>El enlace caduca en ${RESET_TOKEN_TTL_MINUTES / 60} hora y solo se puede usar una vez.</p>`,
      'Si no has sido tú, puedes ignorar este correo: tu contraseña no cambiará.',
    ),
  };
}
