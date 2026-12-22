import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { loadConfig } from '../src/config.js';

const base = {
  DATABASE_URL: 'postgres://u:p@localhost:5432/db',
  JWT_SECRET: 'x'.repeat(32),
};

const SSL_URL = 'postgres://u:p@db.ejemplo.es:5432/db?sslmode=require';

describe('loadConfig', () => {
  it('acepta una configuración mínima y aplica valores por defecto', () => {
    const c = loadConfig(base);
    expect(c.PORT).toBe(3000);
    expect(c.TRUST_PROXY).toBe(false);
    expect(c.MAIL_DRIVER).toBe('smtp');
  });

  it('DB_POOL_MAX vale 10 por defecto, es configurable y rechaza valores absurdos', () => {
    expect(loadConfig(base).DB_POOL_MAX).toBe(10);
    expect(loadConfig({ ...base, DB_POOL_MAX: '4' }).DB_POOL_MAX).toBe(4);
    expect(() => loadConfig({ ...base, DB_POOL_MAX: '0' })).toThrow(/DB_POOL_MAX/);
    expect(() => loadConfig({ ...base, DB_POOL_MAX: 'mucho' })).toThrow(/DB_POOL_MAX/);
  });

  it('DAILY_CUP_CAP vale 20 por defecto, admite 1..1000 y rechaza el resto (spec 007)', () => {
    expect(loadConfig(base).DAILY_CUP_CAP).toBe(20);
    expect(loadConfig({ ...base, DAILY_CUP_CAP: '1' }).DAILY_CUP_CAP).toBe(1);
    expect(loadConfig({ ...base, DAILY_CUP_CAP: '1000' }).DAILY_CUP_CAP).toBe(1000);
    for (const v of ['0', '1001', '2.5', 'veinte', '-3']) {
      expect(() => loadConfig({ ...base, DAILY_CUP_CAP: v }), v).toThrow(/DAILY_CUP_CAP/);
    }
  });

  it('RANKING_LATE_DAYS vale 7 por defecto, admite 0..60 y rechaza el resto (spec 008, FR-019)', () => {
    expect(loadConfig(base).RANKING_LATE_DAYS).toBe(7);
    expect(loadConfig({ ...base, RANKING_LATE_DAYS: '0' }).RANKING_LATE_DAYS).toBe(0);
    expect(loadConfig({ ...base, RANKING_LATE_DAYS: '60' }).RANKING_LATE_DAYS).toBe(60);
    for (const v of ['-1', '61', '2.5', 'siete']) {
      expect(() => loadConfig({ ...base, RANKING_LATE_DAYS: v }), v).toThrow(/RANKING_LATE_DAYS/);
    }
  });

  it('ANDROID_APP_LINK_SHA256 es opcional: lista de huellas SHA-256 separadas por comas (spec 008, R7)', () => {
    const fp = Array.from({ length: 32 }, () => 'AB').join(':');
    const fp2 = Array.from({ length: 32 }, () => '01').join(':');
    expect(loadConfig(base).ANDROID_APP_LINK_SHA256).toEqual([]);
    expect(loadConfig({ ...base, ANDROID_APP_LINK_SHA256: fp }).ANDROID_APP_LINK_SHA256).toEqual([fp]);
    expect(loadConfig({ ...base, ANDROID_APP_LINK_SHA256: ` ${fp} , ${fp2.toLowerCase()} ` }).ANDROID_APP_LINK_SHA256).toEqual([fp, fp2]);
    for (const v of ['AB:CD', fp + ':EF', fp.replace(/:/g, ''), `${fp},`]) {
      expect(() => loadConfig({ ...base, ANDROID_APP_LINK_SHA256: v }), v).toThrow(/ANDROID_APP_LINK_SHA256/);
    }
  });

  it('.env.example declara ANDROID_APP_LINK_SHA256 vacía', () => {
    const ejemplo = readFileSync(new URL('../../../.env.example', import.meta.url), 'utf8');
    expect(ejemplo).toMatch(/^ANDROID_APP_LINK_SHA256=$/m);
  });

  it('.env.example declara RANKING_LATE_DAYS=7', () => {
    const ejemplo = readFileSync(new URL('../../../.env.example', import.meta.url), 'utf8');
    expect(ejemplo).toMatch(/^RANKING_LATE_DAYS=7$/m);
  });

  it('.env.example declara DAILY_CUP_CAP=20', () => {
    const ejemplo = readFileSync(new URL('../../../.env.example', import.meta.url), 'utf8');
    expect(ejemplo).toMatch(/^DAILY_CUP_CAP=20$/m);
  });

  it('DB_STATEMENT_TIMEOUT_MS es opcional: sin valor o con 0 queda sin definir', () => {
    expect(loadConfig(base).DB_STATEMENT_TIMEOUT_MS).toBeUndefined();
    expect(loadConfig({ ...base, DB_STATEMENT_TIMEOUT_MS: '0' }).DB_STATEMENT_TIMEOUT_MS).toBeUndefined();
    expect(loadConfig({ ...base, DB_STATEMENT_TIMEOUT_MS: '' }).DB_STATEMENT_TIMEOUT_MS).toBeUndefined();
  });

  it('DB_STATEMENT_TIMEOUT_MS con valor lo respeta y rechaza los no válidos', () => {
    expect(loadConfig({ ...base, DB_STATEMENT_TIMEOUT_MS: '5000' }).DB_STATEMENT_TIMEOUT_MS).toBe(5000);
    expect(() => loadConfig({ ...base, DB_STATEMENT_TIMEOUT_MS: '50' })).toThrow(/DB_STATEMENT_TIMEOUT_MS/);
    expect(() => loadConfig({ ...base, DB_STATEMENT_TIMEOUT_MS: 'mucho' })).toThrow(/DB_STATEMENT_TIMEOUT_MS/);
  });

  it('falla si falta JWT_SECRET', () => {
    expect(() => loadConfig({ DATABASE_URL: base.DATABASE_URL })).toThrow(/JWT_SECRET/);
  });

  it('falla si JWT_SECRET es corto, sin revelar su valor', () => {
    const corto = 'secreto-corto';
    let msg = '';
    try {
      loadConfig({ ...base, JWT_SECRET: corto });
    } catch (e) {
      msg = (e as Error).message;
    }
    expect(msg).toMatch(/JWT_SECRET/);
    expect(msg).not.toContain(corto);
  });

  it('trata una variable vacía como ausente', () => {
    expect(() => loadConfig({ ...base, JWT_SECRET: '' })).toThrow(/JWT_SECRET/);
  });

  it('exige RESEND_API_KEY con MAIL_DRIVER=resend', () => {
    expect(() => loadConfig({ ...base, MAIL_DRIVER: 'resend' })).toThrow(/RESEND_API_KEY/);
    const c = loadConfig({ ...base, MAIL_DRIVER: 'resend', RESEND_API_KEY: 're_x' });
    expect(c.MAIL_DRIVER).toBe('resend');
  });
});

describe('loadConfig en producción', () => {
  const ejemplo = readFileSync(new URL('../../../.env.example', import.meta.url), 'utf8')
    .split('\n')
    .find((l) => l.startsWith('JWT_SECRET='))!
    .slice('JWT_SECRET='.length)
    .trim();

  it('se niega a arrancar con el JWT_SECRET de .env.example, sin revelar su valor', () => {
    expect(ejemplo.length).toBeGreaterThanOrEqual(32);
    let msg = '';
    try {
      loadConfig({ ...base, NODE_ENV: 'production', JWT_SECRET: ejemplo });
    } catch (e) {
      msg = (e as Error).message;
    }
    expect(msg).toMatch(/JWT_SECRET/);
    expect(msg).not.toContain(ejemplo);
  });

  it('se niega con un secreto de ejemplo aunque cambie el final', () => {
    expect(() =>
      loadConfig({ ...base, NODE_ENV: 'production', JWT_SECRET: `${ejemplo}-2` }),
    ).toThrow(/JWT_SECRET/);
  });

  it('acepta un secreto real en producción', () => {
    const c = loadConfig({ ...base, NODE_ENV: 'production', DATABASE_URL: SSL_URL, JWT_SECRET: 'q'.repeat(48), PUBLIC_BASE_URL: 'https://api.ejemplo.es' });
    expect(c.NODE_ENV).toBe('production');
  });

  it('en desarrollo y test el secreto de ejemplo sigue valiendo', () => {
    expect(() => loadConfig({ ...base, NODE_ENV: 'development', JWT_SECRET: ejemplo })).not.toThrow();
    expect(() => loadConfig({ ...base, NODE_ENV: 'test', JWT_SECRET: ejemplo })).not.toThrow();
  });
});

describe('loadConfig en producción: otros secretos de ejemplo del repositorio', () => {
  const deCi = readFileSync(new URL('../../../.github/workflows/ci.yml', import.meta.url), 'utf8')
    .split('\n')
    .find((l) => l.trim().startsWith('JWT_SECRET:'))!
    .split(':')[1]!
    .trim();

  it.each([
    ['el de ci.yml', deCi],
    ['uno genérico de ejemplo', 'example-secret-example-secret-example-secret'],
    ['uno con "cambialo"', 'cambialo-cambialo-cambialo-cambialo-cambialo'],
  ])('se niega con %s', (_nombre, secreto) => {
    expect(secreto.length).toBeGreaterThanOrEqual(32);
    expect(() => loadConfig({ ...base, NODE_ENV: 'production', JWT_SECRET: secreto })).toThrow(
      /JWT_SECRET/,
    );
  });
});

describe('loadConfig: PUBLIC_BASE_URL en producción (T012)', () => {
  const prod = { ...base, DATABASE_URL: SSL_URL, NODE_ENV: 'production', JWT_SECRET: 'q'.repeat(48) };

  it('es obligatoria en producción', () => {
    expect(() => loadConfig(prod)).toThrow(/PUBLIC_BASE_URL/);
  });

  it('en producción exige https', () => {
    expect(() => loadConfig({ ...prod, PUBLIC_BASE_URL: 'http://api.ejemplo.es' })).toThrow(
      /PUBLIC_BASE_URL.*https/,
    );
  });

  it.each([
    ['con ruta', 'https://api.ejemplo.es/v1'],
    ['con credenciales', 'https://usuario:clave-secreta@api.ejemplo.es'],
    ['con consulta', 'https://api.ejemplo.es?x=1'],
    ['con fragmento', 'https://api.ejemplo.es/#x'],
  ])('en producción rechaza una URL %s, sin imprimir su valor', (_n, url) => {
    let msg = '';
    try {
      loadConfig({ ...prod, PUBLIC_BASE_URL: url });
    } catch (e) {
      msg = (e as Error).message;
    }
    expect(msg).toMatch(/PUBLIC_BASE_URL/);
    expect(msg).not.toContain('clave-secreta');
    expect(msg).not.toContain(url);
  });

  it('en producción acepta https://api.ejemplo.es (con o sin barra final)', () => {
    expect(loadConfig({ ...prod, PUBLIC_BASE_URL: 'https://api.ejemplo.es' }).PUBLIC_BASE_URL).toBe(
      'https://api.ejemplo.es',
    );
    expect(() => loadConfig({ ...prod, PUBLIC_BASE_URL: 'https://api.ejemplo.es/' })).not.toThrow();
  });

  it('en desarrollo y test sigue el defecto local y admite http', () => {
    expect(loadConfig(base).PUBLIC_BASE_URL).toBe('http://localhost:3000');
    expect(loadConfig({ ...base, NODE_ENV: 'test' }).PUBLIC_BASE_URL).toBe('http://localhost:3000');
    expect(loadConfig({ ...base, PUBLIC_BASE_URL: 'http://10.0.2.2:3000' }).PUBLIC_BASE_URL).toBe(
      'http://10.0.2.2:3000',
    );
  });
});

describe('loadConfig: SMTP_REQUIRE_TLS (T014)', () => {
  const prod = {
    ...base,
    DATABASE_URL: SSL_URL,
    NODE_ENV: 'production',
    JWT_SECRET: 'q'.repeat(48),
    PUBLIC_BASE_URL: 'https://api.ejemplo.es',
  };

  it('por defecto es true en producción y false en el resto', () => {
    expect(loadConfig(prod).SMTP_REQUIRE_TLS).toBe(true);
    expect(loadConfig(base).SMTP_REQUIRE_TLS).toBe(false);
    expect(loadConfig({ ...base, NODE_ENV: 'test' }).SMTP_REQUIRE_TLS).toBe(false);
  });

  it('el valor explícito manda en ambos sentidos', () => {
    expect(loadConfig({ ...prod, SMTP_REQUIRE_TLS: 'false' }).SMTP_REQUIRE_TLS).toBe(false);
    expect(loadConfig({ ...base, SMTP_REQUIRE_TLS: 'true' }).SMTP_REQUIRE_TLS).toBe(true);
    expect(() => loadConfig({ ...base, SMTP_REQUIRE_TLS: 'quizá' })).toThrow(/SMTP_REQUIRE_TLS/);
  });
});

describe('loadConfig: FCM (spec 006, T004)', () => {
  // Valores falsos: basta con que sean distinguibles en el mensaje de error.
  const fcm = {
    FCM_PROJECT_ID: 'proyecto-de-test',
    FCM_CLIENT_EMAIL: 'avisos@proyecto-de-test.iam.gserviceaccount.com',
    FCM_PRIVATE_KEY: '-----BEGIN PRIVATE KEY-----\\nAAAA\\n-----END PRIVATE KEY-----\\n',
  };
  const names = Object.keys(fcm) as (keyof typeof fcm)[];

  it('sin ninguna (o vacías) quedan sin definir', () => {
    for (const env of [base, { ...base, FCM_PROJECT_ID: '', FCM_CLIENT_EMAIL: '', FCM_PRIVATE_KEY: '' }]) {
      const c = loadConfig(env);
      for (const name of names) expect(c[name]).toBeUndefined();
    }
  });

  it('con las tres, los \\n escapados de la clave pasan a saltos de línea reales', () => {
    const c = loadConfig({ ...base, ...fcm });
    expect(c.FCM_PROJECT_ID).toBe(fcm.FCM_PROJECT_ID);
    expect(c.FCM_CLIENT_EMAIL).toBe(fcm.FCM_CLIENT_EMAIL);
    expect(c.FCM_PRIVATE_KEY).toBe('-----BEGIN PRIVATE KEY-----\nAAAA\n-----END PRIVATE KEY-----\n');
  });

  it('una clave con saltos reales (ya interpretados por el .env) no cambia', () => {
    const real = '-----BEGIN PRIVATE KEY-----\nAAAA\n-----END PRIVATE KEY-----\n';
    expect(loadConfig({ ...base, ...fcm, FCM_PRIVATE_KEY: real }).FCM_PRIVATE_KEY).toBe(real);
  });

  it.each([
    ['solo el proyecto', ['FCM_PROJECT_ID']],
    ['solo el correo', ['FCM_CLIENT_EMAIL']],
    ['solo la clave', ['FCM_PRIVATE_KEY']],
    ['falta la clave', ['FCM_PROJECT_ID', 'FCM_CLIENT_EMAIL']],
  ] as const)('con %s falla nombrando las que faltan, sin imprimir valores', (_n, set) => {
    const env = { ...base, ...Object.fromEntries(set.map((name) => [name, fcm[name]])) };
    let msg = '';
    try {
      loadConfig(env);
    } catch (e) {
      msg = (e as Error).message;
    }
    for (const name of names.filter((n) => !(set as readonly string[]).includes(n))) {
      expect(msg).toContain(`${name}: `);
    }
    for (const value of Object.values(fcm)) expect(msg).not.toContain(value);
  });
});

describe('loadConfig: R2 (spec 009, T004)', () => {
  // Valores de mentira con la forma de los de R2 (nunca los reales).
  const r2 = {
    R2_ACCOUNT_ID: '0123456789abcdef0123456789abcdef',
    R2_ACCESS_KEY_ID: 'fedcba9876543210fedcba9876543210',
    R2_SECRET_ACCESS_KEY: 'a1'.repeat(32),
    R2_BUCKET: 'taskillo-assets',
  };
  const names = Object.keys(r2) as (keyof typeof r2)[];

  it('ninguna (o todas vacías): fotos desactivadas, la configuración carga', () => {
    for (const env of [base, { ...base, R2_ACCOUNT_ID: '', R2_ACCESS_KEY_ID: '', R2_SECRET_ACCESS_KEY: '', R2_BUCKET: '' }]) {
      const c = loadConfig(env);
      for (const n of names) expect(c[n]).toBeUndefined();
    }
  });

  it('las cuatro: se cargan tal cual', () => {
    const c = loadConfig({ ...base, ...r2 });
    for (const n of names) expect(c[n]).toBe(r2[n]);
  });

  it('de una a tres: error que nombra las que faltan, sin ningún valor', () => {
    for (let mask = 1; mask < 15; mask++) {
      const present = names.filter((_, i) => mask & (1 << i));
      const missing = names.filter((n) => !present.includes(n));
      const env = { ...base, ...Object.fromEntries(present.map((n) => [n, r2[n]])) };
      let msg = '';
      try {
        loadConfig(env);
      } catch (e) {
        msg = (e as Error).message;
      }
      expect(msg, present.join(',')).toMatch(/las cuatro variables R2_\*/);
      for (const n of missing) expect(msg).toContain(`${n}: `);
      for (const n of present) expect(msg).not.toContain(`${n}: `);
      for (const v of Object.values(r2)) expect(msg).not.toContain(v);
    }
  });

  it('formatos: id de cuenta de 32 hexadecimales, claves sin espacios, nombre de bucket de S3; sin valores en el error', () => {
    const bad: Array<[keyof typeof r2, string]> = [
      ['R2_ACCOUNT_ID', 'abc'],
      ['R2_ACCOUNT_ID', 'g'.repeat(32)],
      ['R2_ACCOUNT_ID', 'https://cuenta.r2.cloudflarestorage.com'],
      ['R2_ACCESS_KEY_ID', 'con espacio dentro de la clave'],
      ['R2_ACCESS_KEY_ID', 'corta'],
      ['R2_SECRET_ACCESS_KEY', 'con espacio dentro del secreto 0123456789'],
      ['R2_SECRET_ACCESS_KEY', 'corto'],
      ['R2_BUCKET', 'Mayusculas'],
      ['R2_BUCKET', 'ab'],
      ['R2_BUCKET', 'con_guion_bajo'],
      ['R2_BUCKET', 'con/barra'],
      ['R2_BUCKET', '-empieza-con-guion'],
    ];
    for (const [name, value] of bad) {
      let msg = '';
      try {
        loadConfig({ ...base, ...r2, [name]: value });
      } catch (e) {
        msg = (e as Error).message;
      }
      expect(msg, `${name}=${value}`).toContain(`${name}: `);
      expect(msg).not.toContain(value);
      for (const v of Object.values(r2)) expect(msg).not.toContain(v);
    }
  });

  it('.env.example declara las cuatro vacías', () => {
    const ejemplo = readFileSync(new URL('../../../.env.example', import.meta.url), 'utf8');
    for (const n of names) expect(ejemplo).toMatch(new RegExp(`^${n}=$`, 'm'));
  });
});
