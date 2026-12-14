import { createTransport, type Transporter } from 'nodemailer';
import type SMTPTransport from 'nodemailer/lib/smtp-transport';
import type { Mailer, MailMessage } from './mailer.js';

export interface SmtpOptions {
  from: string;
  host: string;
  port: number;
  secure: boolean;
  /** Con `secure=false`, exige STARTTLS y no envía en claro si el servidor no lo ofrece. */
  requireTls?: boolean;
  user?: string;
  password?: string;
}

/** Opciones del transporte de nodemailer a partir de las de la aplicación. */
export function smtpTransportOptions(opts: SmtpOptions): SMTPTransport.Options {
  return {
    host: opts.host,
    port: opts.port,
    secure: opts.secure,
    ...(!opts.secure && opts.requireTls ? { requireTLS: true } : {}),
    ...(opts.user ? { auth: { user: opts.user, pass: opts.password ?? '' } } : {}),
  };
}

/** Envío por SMTP (IONOS en producción, Mailpit en local). */
export class SmtpMailer implements Mailer {
  private readonly transport: Transporter;

  constructor(private readonly opts: SmtpOptions) {
    this.transport = createTransport(smtpTransportOptions(opts));
  }

  async send(message: MailMessage): Promise<void> {
    await this.transport.sendMail({
      from: this.opts.from,
      to: message.to,
      subject: message.subject,
      text: message.text,
      html: message.html,
      ...(message.attachments?.length
        ? {
            attachments: message.attachments.map((a) => ({
              filename: a.filename,
              content: a.content,
              contentType: a.contentType,
              cid: a.cid,
              contentDisposition: 'inline' as const,
            })),
          }
        : {}),
    });
  }
}
