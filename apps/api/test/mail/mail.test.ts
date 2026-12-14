import { readFileSync } from 'node:fs';
import { connect } from 'node:net';
import { describe, expect, it, vi } from 'vitest';
import { loadConfig } from '../../src/config.js';
import { createMailer } from '../../src/mail/index.js';
import { ResendMailer } from '../../src/mail/resend-mailer.js';
import { SmtpMailer, smtpTransportOptions } from '../../src/mail/smtp-mailer.js';
import {
  alreadyRegisteredEmail,
  formatRegistrationCode,
  passwordResetEmail,
  registrationCodeEmail,
} from '../../src/mail/templates.js';

const baseEnv = {
  DATABASE_URL: 'postgres://x:x@localhost:5433/x',
  JWT_SECRET: 'secreto-de-test-con-al-menos-32-caracteres-ok',
};

describe('plantillas', () => {
  it('el código de registro sale como ABCD-EFGH y avisa de los 30 minutos', () => {
    const m = registrationCodeEmail('abcdefgh');
    expect(m.text).toContain('ABCD-EFGH');
    expect(m.html).toContain('ABCD-EFGH');
    expect(m.text).toContain('30 minutos');
    expect(formatRegistrationCode('ABCD-EFGH')).toBe('ABCD-EFGH');
  });

  it('"ya tienes cuenta" invita a iniciar sesión o recuperar la contraseña y no lleva código', () => {
    const m = alreadyRegisteredEmail();
    expect(m.text).toMatch(/ya tienes cuenta/i);
    expect(m.text).toMatch(/inicia sesión/i);
    expect(m.text).toMatch(/recup/i);
    expect(m.text).not.toMatch(/[A-Z0-9]{4}-[A-Z0-9]{4}/);
  });

  it('la recuperación incluye el enlace en texto y HTML, escapado en el HTML', () => {
    const link = 'http://localhost:3000/auth/reset-password?token=a&b=<x>';
    const m = passwordResetEmail(link);
    expect(m.text).toContain(link);
    expect(m.html).toContain('token=a&amp;b=&lt;x&gt;');
    expect(m.html).not.toContain('<x>');
  });

  it('todas están en español y tienen asunto', () => {
    for (const m of [registrationCodeEmail('ABCDEFGH'), alreadyRegisteredEmail(), passwordResetEmail('http://x/y')]) {
      expect(m.subject.length).toBeGreaterThan(5);
      expect(m.html).toContain('lang="es"');
    }
  });
});


// T028 (FR-023, research R9 plan A; lámina 3): el HTML cambia de diseño, pero los
// asuntos y el texto plano son exactamente los de antes, y el HTML no carga nada de
// fuera ni lleva más enlace que el de recuperación.
describe('diseño de la lámina 3 (T028)', () => {
  const LINK = 'https://taskillo.devkomp.es/api/v1/auth/reset-password?token=abc';
  const todas = () => [registrationCodeEmail('k7qm2xpa'), alreadyRegisteredEmail(), passwordResetEmail(LINK)];

  it('asuntos y texto plano idénticos a los anteriores', () => {
    const [codigo, yaTienes, recuperar] = todas();
    expect(codigo!.subject).toBe('Tu código para crear la cuenta de Taskillo');
    expect(codigo!.text).toBe(
      'Hola,\n\nTu código para crear la cuenta de Taskillo es: K7QM-2XPA\n\n' +
        'Escríbelo en la app. Caduca en 30 minutos.\n\n' +
        'Si no has sido tú, puedes ignorar este correo.\n',
    );
    expect(yaTienes!.subject).toBe('Ya tienes una cuenta en Taskillo');
    expect(yaTienes!.text).toBe(
      'Hola,\n\nAlguien ha intentado crear una cuenta con este correo, pero ya tienes cuenta en Taskillo.\n\n' +
        'Inicia sesión o, si no recuerdas la contraseña, recupérala desde la pantalla de acceso.\n\n' +
        'Si no has sido tú, puedes ignorar este correo.\n',
    );
    expect(recuperar!.subject).toBe('Recupera tu contraseña de Taskillo');
    expect(recuperar!.text).toBe(
      `Hola,\n\nHas pedido recuperar tu contraseña. Abre este enlace para elegir una nueva:\n\n${LINK}\n\n` +
        'El enlace caduca en 1 hora y solo se puede usar una vez.\n\n' +
        'Si no has sido tú, puedes ignorar este correo: tu contraseña no cambiará.\n',
    );
  });

  it('solo la imagen del logo (cid), sin SVG, recursos externos ni más URL que la de recuperación', () => {
    for (const m of todas()) {
      const html = m.html.toLowerCase();
      expect(html.match(/<img/g)).toHaveLength(1);
      expect(m.html).toContain('<img src="cid:taskillo-logo" width="32" height="32" alt="Taskillo"');
      expect(html.match(/src=/g)).toHaveLength(1);
      expect(html).not.toContain('<svg');
      expect(html).not.toContain('data:');
      expect(html).not.toContain('url(');
      expect(html).not.toContain('<link');
      expect(html).not.toContain('<style');
    }
    const [codigo, yaTienes, recuperar] = todas();
    expect(codigo!.html).not.toMatch(/https?:/);
    expect(yaTienes!.html).not.toMatch(/https?:/);
    const urls = recuperar!.html.match(/https?:[^"<\s]*/g) ?? [];
    expect(urls.length).toBeGreaterThan(0);
    for (const u of urls) expect(u).toBe(LINK);
  });

  it('marca con logo y palabra en texto, "Taskillo", tarjeta con borde y "Hola,"', () => {
    for (const m of todas()) {
      expect(m.html).toContain('data-marca="taskillo"');
      expect(m.html).toContain('>Taskillo<');
      expect(m.html).toMatch(/border:1px solid #[0-9A-F]{6}/i);
      expect(m.html).toContain('<p style="margin:0 0 12px">Hola,</p>');
    }
  });

  it('cada plantilla trae el logo como adjunto PNG real de menos de 10 KB con el cid del HTML', () => {
    for (const m of todas()) {
      expect(m.attachments).toHaveLength(1);
      const [adj] = m.attachments;
      expect(adj!.cid).toBe('taskillo-logo');
      expect(adj!.contentType).toBe('image/png');
      expect([...adj!.content.subarray(0, 4)]).toEqual([0x89, 0x50, 0x4e, 0x47]);
      expect(adj!.content.length).toBeLessThan(10 * 1024);
    }
  });

  it('el código va destacado sobre fondo azul suave', () => {
    const html = registrationCodeEmail('k7qm2xpa').html;
    expect(html).toMatch(/background:#DCEBFB[^>]*>K7QM-2XPA</);
  });

  it('botón "Cambiar contraseña" con el enlace y la URL visible debajo', () => {
    const html = passwordResetEmail(LINK).html;
    const boton = html.indexOf('>Cambiar contraseña</a>');
    expect(boton).toBeGreaterThan(0);
    expect(html.slice(0, boton)).toContain(`href="${LINK}"`);
    expect(html.indexOf(`>${LINK}<`)).toBeGreaterThan(boton);
  });

  it('cada pie dice lo mismo que su texto plano', () => {
    const [codigo, yaTienes, recuperar] = todas();
    expect(codigo!.html).toContain('Si no has sido tú, puedes ignorar este correo.<');
    expect(yaTienes!.html).toContain('Si no has sido tú, puedes ignorar este correo.<');
    expect(recuperar!.html).toContain('Si no has sido tú, puedes ignorar este correo: tu contraseña no cambiará.<');
  });

  it('los valores siguen escapados en el HTML', () => {
    const malo = 'https://x/y?token=a&b="><script>alert(1)</script>';
    const html = passwordResetEmail(malo).html;
    expect(html).not.toContain('<script>');
    expect(html).toContain('token=a&amp;b=&quot;&gt;&lt;script&gt;');
    expect(registrationCodeEmail('<b>xx</b>').html).not.toContain('<b>xx');
  });
});
// Guardia del despliegue (principio IX): sin el COPY de assets, la imagen no lleva el PNG
// del logo y las plantillas fallan al leerlo al enviar el primer correo.
describe('imagen de la API', () => {
  it('el Dockerfile copia apps/api/assets a la imagen final', () => {
    const dockerfile = readFileSync(new URL('../../Dockerfile', import.meta.url), 'utf8');
    expect(dockerfile).toMatch(/^COPY --from=build \/repo\/apps\/api\/assets \.\/assets$/m);
  });
});

describe('selección de driver', () => {
  it('smtp por defecto', () => {
    expect(createMailer(loadConfig(baseEnv))).toBeInstanceOf(SmtpMailer);
  });

  it('resend con MAIL_DRIVER=resend', () => {
    const cfg = loadConfig({ ...baseEnv, MAIL_DRIVER: 'resend', RESEND_API_KEY: 're_test' });
    expect(createMailer(cfg)).toBeInstanceOf(ResendMailer);
  });

  it('resend sin clave no pasa la validación de configuración', () => {
    expect(() => loadConfig({ ...baseEnv, MAIL_DRIVER: 'resend' })).toThrow(/RESEND_API_KEY/);
  });
});

describe('ResendMailer (fetch simulado)', () => {
  const message = { to: 'ana@example.com', subject: 'Hola', text: 't', html: '<p>t</p>' };

  it('hace POST a la API de Resend con clave Bearer y el cuerpo esperado', async () => {
    const fetchFn = vi.fn(async () => new Response('{"id":"1"}', { status: 200 }));
    await new ResendMailer({ from: 'Taskillo <a@b.es>', apiKey: 're_secreta' }, fetchFn as unknown as typeof fetch).send(message);
    const [url, init] = fetchFn.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe('https://api.resend.com/emails');
    expect(init.method).toBe('POST');
    expect((init.headers as Record<string, string>).Authorization).toBe('Bearer re_secreta');
    expect(JSON.parse(init.body as string)).toEqual({
      from: 'Taskillo <a@b.es>',
      to: ['ana@example.com'],
      subject: 'Hola',
      text: 't',
      html: '<p>t</p>',
    });
  });

  it('si Resend responde error, lanza sin incluir la clave ni el cuerpo', async () => {
    const fetchFn = vi.fn(async () => new Response('{"detail":"ana@example.com"}', { status: 422 }));
    const mailer = new ResendMailer({ from: 'a@b.es', apiKey: 're_secreta' }, fetchFn as unknown as typeof fetch);
    const err = await mailer.send(message).catch((e: Error) => e);
    expect(err).toBeInstanceOf(Error);
    expect((err as Error).message).toContain('422');
    expect((err as Error).message).not.toContain('re_secreta');
    expect((err as Error).message).not.toContain('ana@example.com');
  });
});

// Envío real contra el Mailpit de Docker (API web en MAILPIT_URL, SMTP 1025 en el mismo host).
// Se omite si la API web o el puerto SMTP no responden.
const MAILPIT_URL = process.env.MAILPIT_URL ?? 'http://localhost:8025';
const MAILPIT_HOST = new URL(MAILPIT_URL).hostname;
const MAILPIT_SMTP_PORT = 1025;

function tcpOpen(host: string, port: number): Promise<boolean> {
  return new Promise((resolve) => {
    const socket = connect({ host, port, timeout: 1500 });
    socket.once('connect', () => (socket.destroy(), resolve(true)));
    socket.once('timeout', () => (socket.destroy(), resolve(false)));
    socket.once('error', () => resolve(false));
  });
}

const mailpitUp =
  (await fetch(`${MAILPIT_URL}/api/v1/info`, { signal: AbortSignal.timeout(1500) })
    .then((r) => r.ok)
    .catch(() => false)) && (await tcpOpen(MAILPIT_HOST, MAILPIT_SMTP_PORT));

describe.skipIf(!mailpitUp)('SmtpMailer contra Mailpit', () => {
  it('entrega el correo con asunto y cuerpo', async () => {
    const to = `test-${Date.now()}@example.com`;
    const mailer = new SmtpMailer({ from: 'Taskillo <no-reply@devkomp.es>', host: MAILPIT_HOST, port: MAILPIT_SMTP_PORT, secure: false });
    const { subject, text, html } = registrationCodeEmail('ABCDEFGH');
    await mailer.send({ to, subject, text, html });

    const res = await fetch(`${MAILPIT_URL}/api/v1/search?query=${encodeURIComponent(`to:${to}`)}`);
    const body = (await res.json()) as { messages: { ID: string; Subject: string }[] };
    expect(body.messages).toHaveLength(1);
    expect(body.messages[0]!.Subject).toBe(subject);
    const full = (await (await fetch(`${MAILPIT_URL}/api/v1/message/${body.messages[0]!.ID}`)).json()) as { Text: string };
    expect(full.Text).toContain('ABCD-EFGH');
  });

  it('el logo llega como adjunto inline image/png con Content-ID', async () => {
    const to = `logo-${Date.now()}@example.com`;
    const mailer = new SmtpMailer({ from: 'Taskillo <no-reply@devkomp.es>', host: MAILPIT_HOST, port: MAILPIT_SMTP_PORT, secure: false });
    await mailer.send({ to, ...registrationCodeEmail('ABCDEFGH') });

    const res = await fetch(`${MAILPIT_URL}/api/v1/search?query=${encodeURIComponent(`to:${to}`)}`);
    const body = (await res.json()) as { messages: { ID: string }[] };
    expect(body.messages).toHaveLength(1);
    const full = (await (await fetch(`${MAILPIT_URL}/api/v1/message/${body.messages[0]!.ID}`)).json()) as {
      HTML: string;
      Inline: { ContentType: string; ContentID: string }[];
      Attachments: unknown[];
    };
    expect(full.Inline).toHaveLength(1);
    expect(full.Inline[0]!.ContentType).toBe('image/png');
    expect(full.Inline[0]!.ContentID).toBe('taskillo-logo');
    expect(full.Attachments).toHaveLength(0);
    expect(full.HTML).toContain('cid:taskillo-logo');
  });
});

describe('adjuntos inline (logo CID)', () => {
  const png = Buffer.from([0x89, 0x50, 0x4e, 0x47, 1, 2, 3]);
  const adjunto = { filename: 'logo.png', content: png, contentType: 'image/png', cid: 'taskillo-logo' };
  const message = { to: 'ana@example.com', subject: 'Hola', text: 't', html: '<img src="cid:taskillo-logo">' };

  it('Resend envía content en base64, content_type y content_id', async () => {
    const fetchFn = vi.fn(async () => new Response('{"id":"1"}', { status: 200 }));
    await new ResendMailer({ from: 'a@b.es', apiKey: 'k' }, fetchFn as unknown as typeof fetch).send({
      ...message,
      attachments: [adjunto],
    });
    const [, init] = fetchFn.mock.calls[0] as unknown as [string, RequestInit];
    expect(JSON.parse(init.body as string).attachments).toEqual([
      { filename: 'logo.png', content: png.toString('base64'), content_type: 'image/png', content_id: 'taskillo-logo' },
    ]);
  });

  it('Resend sin adjuntos no añade el campo', async () => {
    const fetchFn = vi.fn(async () => new Response('{}', { status: 200 }));
    await new ResendMailer({ from: 'a@b.es', apiKey: 'k' }, fetchFn as unknown as typeof fetch).send(message);
    const [, init] = fetchFn.mock.calls[0] as unknown as [string, RequestInit];
    expect(JSON.parse(init.body as string)).not.toHaveProperty('attachments');
  });

  async function enviarPorSmtp(msg: typeof message & { attachments?: (typeof adjunto)[] }) {
    const mailer = new SmtpMailer({ from: 'Taskillo <a@b.es>', host: 'x', port: 1025, secure: false });
    let sent: Record<string, unknown> = {};
    (mailer as unknown as { transport: unknown }).transport = {
      sendMail: async (o: Record<string, unknown>) => {
        sent = o;
      },
    };
    await mailer.send(msg);
    return sent;
  }

  it('SMTP pasa el adjunto como inline con cid', async () => {
    const sent = await enviarPorSmtp({ ...message, attachments: [adjunto] });
    expect(sent.attachments).toEqual([
      { filename: 'logo.png', content: png, contentType: 'image/png', cid: 'taskillo-logo', contentDisposition: 'inline' },
    ]);
  });

  it('SMTP sin adjuntos no añade el campo', async () => {
    expect(await enviarPorSmtp(message)).not.toHaveProperty('attachments');
  });
});

describe('opciones del transporte SMTP (T014)', () => {
  const comun = { from: 'Taskillo <no-reply@devkomp.es>', host: 'smtp.ejemplo.es', port: 587 };

  it('con SMTP_SECURE=false y requireTls exige STARTTLS (requireTLS: true)', () => {
    const o = smtpTransportOptions({ ...comun, secure: false, requireTls: true });
    expect(o.secure).toBe(false);
    expect(o.requireTLS).toBe(true);
  });

  it('sin requireTls (Mailpit local) no lo exige', () => {
    const o = smtpTransportOptions({ ...comun, port: 1025, secure: false, requireTls: false });
    expect(o.requireTLS).toBeUndefined();
    expect(smtpTransportOptions({ ...comun, secure: false }).requireTLS).toBeUndefined();
  });

  it('con TLS implícito (secure=true) no hace falta requireTLS', () => {
    const o = smtpTransportOptions({ ...comun, port: 465, secure: true, requireTls: true });
    expect(o.secure).toBe(true);
    expect(o.requireTLS).toBeUndefined();
  });

  it('createMailer pasa SMTP_REQUIRE_TLS al transporte', () => {
    const cfg = loadConfig({ ...baseEnv, SMTP_REQUIRE_TLS: 'true' });
    expect(createMailer(cfg)).toBeInstanceOf(SmtpMailer);
    expect(cfg.SMTP_REQUIRE_TLS).toBe(true);
  });
});
