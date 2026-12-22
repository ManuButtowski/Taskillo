// Clave de una foto (spec 009, research R5): `p/<22 caracteres base64url de 16 bytes aleatorios>.webp`.
// Sin id de usuario, de completado ni fecha: no se adivina y no dice de quién es.
import { randomBytes } from 'node:crypto';

const PHOTO_KEY = /^p\/[A-Za-z0-9_-]{22}\.webp$/;

export function newPhotoKey(): string {
  return `p/${randomBytes(16).toString('base64url')}.webp`;
}

export function isPhotoKey(value: string): boolean {
  return PHOTO_KEY.test(value);
}
