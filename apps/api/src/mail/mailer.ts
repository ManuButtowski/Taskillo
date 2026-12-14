// Interfaz de correo: la API solo conoce esto; el proveedor (SMTP, Resend) se elige con MAIL_DRIVER.
/** Imagen u otro adjunto; con `cid` se incrusta en el HTML como cid:<cid>. */
export interface MailAttachment {
  filename: string;
  content: Buffer;
  contentType: string;
  cid: string;
}

export interface MailMessage {
  to: string;
  subject: string;
  text: string;
  html: string;
  attachments?: MailAttachment[];
}

export interface Mailer {
  send(message: MailMessage): Promise<void>;
}
