// Plantillas de correo en español (texto y HTML). Sin recursos externos.
import type { MailMessage } from './mailer.js';

type Template = Pick<MailMessage, 'subject' | 'text' | 'html'>;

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

// Diseño de la lámina 3 (FR-023, research R9 plan A): tablas y estilos en línea, lo
// único fiable en los clientes de correo, sin imágenes ni nada que se descargue. La
// marca se dibuja en HTML (un cuadro con el degradado del logo, la "T" y la marca de
// verificación) y el único enlace es el de recuperación. Colores del tema claro.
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
  brandLight: '#5BB8F0',
  brandDark: '#2C82DC',
};

const BRAND =
  `<table role="presentation" data-marca="taskillo" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 20px">` +
  `<tr><td style="width:28px;height:28px;background:${C.brandDark};` +
  `background-image:linear-gradient(135deg,${C.brandLight},${C.brandDark});border-radius:7px;color:#FFFFFF;` +
  `font-family:${FONT};font-size:16px;font-weight:700;line-height:28px;text-align:center">` +
  `T<span style="font-size:10px;vertical-align:top">&#10003;</span></td>` +
  `<td style="padding-left:10px;font-family:${FONT};font-size:20px;font-weight:700;color:${C.text}">Taskillo</td>` +
  `</tr></table>`;

const P = 'style="margin:0 0 12px"';
const IGNORE = 'Si no has sido tú, puedes ignorar este correo.';

function layout(title: string, bodyHtml: string, footer: string = IGNORE): string {
  return (
    `<!doctype html><html lang="es"><head><meta charset="utf-8">` +
    `<meta name="viewport" content="width=device-width,initial-scale=1"><title>${escapeHtml(title)}</title></head>` +
    `<body style="margin:0;padding:0;background:${C.page}">` +
    `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:${C.page}">` +
    `<tr><td align="center" style="padding:24px 12px">` +
    `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" ` +
    `style="max-width:480px;background:${C.card};border:1px solid ${C.border};border-radius:12px">` +
    `<tr><td style="padding:28px 24px;font-family:${FONT};font-size:15px;line-height:1.55;color:${C.text}">` +
    BRAND +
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
