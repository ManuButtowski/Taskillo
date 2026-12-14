// Corrección de la 005 (logo CID): si falta assets/logo-correo.png el correo sale sin imagen
// y el flujo (registro, recuperación) responde igual. El logo es decorativo.
import { afterAll, beforeAll, beforeEach, afterEach, describe, expect, it, vi } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { setupTestDb, truncateAll } from '../support/db.js';

let db: Database;
beforeAll(async () => {
  db = await setupTestDb();
});
beforeEach(async () => {
  await truncateAll(db.client);
});
afterAll(async () => {
  await db.client.end();
});

/** Carga los módulos de nuevo con la lectura del PNG del logo fallando (ENOENT) o no. */
async function cargar(sinPng: boolean) {
  vi.resetModules();
  vi.doUnmock('node:fs');
  if (sinPng) {
    vi.doMock('node:fs', async (original) => {
      const real = await original<typeof import('node:fs')>();
      return {
        ...real,
        readFileSync: ((p: unknown, ...rest: unknown[]) => {
          if (String(p).includes('logo-correo.png')) {
            throw Object.assign(new Error("ENOENT: no such file, open 'logo-correo.png'"), { code: 'ENOENT' });
          }
          return (real.readFileSync as (...a: unknown[]) => unknown)(p, ...rest);
        }) as typeof real.readFileSync,
      };
    });
  }
  const templates = await import('../../src/mail/templates.js');
  const { buildTestApp } = await import('../support/app.js');
  const http = await import('../support/http.js');
  const accounts = await import('../support/accounts.js');
  return { templates, buildTestApp, http, accounts };
}

afterEach(() => {
  vi.doUnmock('node:fs');
  vi.restoreAllMocks();
});

describe('plantillas sin el PNG del logo', () => {
  it('se generan sin lanzar, sin <img> ni adjunto, con el mismo asunto y texto plano', async () => {
    const con = await cargar(false);
    const conPng = [
      con.templates.registrationCodeEmail('ABCD1234'),
      con.templates.alreadyRegisteredEmail(),
      con.templates.passwordResetEmail('https://x.test/r?token=abc'),
    ];
    const sin = await cargar(true);
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {});
    const sinPng = [
      sin.templates.registrationCodeEmail('ABCD1234'),
      sin.templates.alreadyRegisteredEmail(),
      sin.templates.passwordResetEmail('https://x.test/r?token=abc'),
    ];
    sinPng.forEach((m, i) => {
      expect(m.subject).toBe(conPng[i]!.subject);
      expect(m.text).toBe(conPng[i]!.text);
      expect(m.attachments).toEqual([]);
      expect(m.html).not.toContain('<img');
      expect(m.html).not.toContain('cid:');
      expect(m.html).toContain('data-marca="taskillo"');
      expect(m.html).toContain('>Taskillo<');
      expect(conPng[i]!.attachments).toHaveLength(1);
    });
    // Se registra una sola vez, sin datos de cuenta.
    expect(warn).toHaveBeenCalledTimes(1);
    expect(String(warn.mock.calls[0]!.join(' '))).not.toMatch(/@|ABCD1234|token/);
  });
});

describe('rutas sin el PNG del logo (FakeMailer)', () => {
  const flush = () => new Promise((r) => setTimeout(r, 30));

  async function recorrido(sinPng: boolean) {
    const { buildTestApp, http, accounts } = await cargar(sinPng);
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    const t = buildTestApp({ db });
    const reg = await http.postJson(t.app, '/auth/register', { email: 'nueva@example.com' }, accounts.freshIp());
    await flush();
    const regCorreo = t.mailer.last();
    t.mailer.clear();
    await accounts.registerAccount(t, 'ana@example.com');
    t.mailer.clear();
    const ex = await http.postJson(t.app, '/auth/forgot-password', { email: 'ana@example.com' }, accounts.freshIp());
    await flush();
    const exCorreo = t.mailer.last();
    t.mailer.clear();
    const no = await http.postJson(t.app, '/auth/forgot-password', { email: 'nadie@example.com' }, accounts.freshIp());
    await flush();
    return {
      reg: [reg.status, await reg.text(), regCorreo],
      ex: [ex.status, await ex.text(), exCorreo],
      no: [no.status, await no.text(), t.mailer.last()],
    } as const;
  }

  it('responden igual con y sin PNG y el correo sale sin imagen', async () => {
    const con = await recorrido(false);
    await truncateAll(db.client);
    const sin = await recorrido(true);

    expect(sin.reg[0]).toBe(con.reg[0]);
    expect(sin.reg[1]).toBe(con.reg[1]);
    expect(sin.ex[0]).toBe(202);
    expect(sin.ex[1]).toBe(con.ex[1]);
    expect(sin.no[0]).toBe(202);
    expect(sin.no[1]).toBe(con.no[1]);
    expect(sin.no[2]).toBeUndefined();

    for (const [, , correo] of [sin.reg, sin.ex]) {
      const m = correo as { html: string; attachments?: unknown[] };
      expect(m).toBeDefined();
      expect(m.html).not.toContain('<img');
      expect(m.attachments ?? []).toHaveLength(0);
    }
    expect((con.reg[2] as { attachments: unknown[] }).attachments).toHaveLength(1);
  });
});
