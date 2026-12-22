import { Hono } from 'hono';
import { describe, expect, it, vi } from 'vitest';
import {
  clientIp,
  emailLimitKey,
  LIMITS,
  MAX_WINDOW_MS,
  normalizeIp,
  rateLimit,
  schedulePrune,
  SlidingWindowLimiter,
  socialRateLimit,
} from '../../src/lib/rate-limit.js';

describe('normalizeIp (IPv6 por /64)', () => {
  it('dos IPv6 del mismo /64 comparten clave y de /64 distintos no', () => {
    expect(normalizeIp('2001:db8:1:2:aaaa:bbbb:cccc:dddd')).toBe(normalizeIp('2001:db8:1:2::1'));
    expect(normalizeIp('2001:db8:1:2::1')).not.toBe(normalizeIp('2001:db8:1:3::1'));
    expect(normalizeIp('2001:DB8:1:2:0:0:0:9')).toBe(normalizeIp('2001:db8:1:2::9'));
  });
  it('expande la compresión :: y quita la zona', () => {
    expect(normalizeIp('::1')).toBe(normalizeIp('0:0:0:0:5:6:7:8'));
    expect(normalizeIp('fe80::1%eth0')).toBe(normalizeIp('fe80:0:0:0::2'));
  });
  it('IPv4 y IPv4 mapeada en IPv6 quedan como IPv4; lo desconocido no cambia', () => {
    expect(normalizeIp('1.2.3.4')).toBe('1.2.3.4');
    expect(normalizeIp('::ffff:1.2.3.4')).toBe('1.2.3.4');
    expect(normalizeIp('unknown')).toBe('unknown');
  });
  it('clientIp agrupa por /64 con X-Forwarded-For', async () => {
    const app = new Hono();
    app.get('/ip', (c) => c.text(clientIp(c, true)));
    const get = async (ip: string) => (await app.request('/ip', { headers: { 'x-forwarded-for': ip } })).text();
    expect(await get('2001:db8:1:2:1:2:3:4')).toBe(await get('2001:db8:1:2:ffff::1'));
    expect(await get('2001:db8:1:2::1')).not.toBe(await get('2001:db8:1:9::1'));
    expect(await get('9.9.9.9')).toBe('9.9.9.9');
  });
});

describe('emailLimitKey', () => {
  it('a+x@d.com y a@d.com comparten clave; los puntos y el dominio se respetan', () => {
    expect(emailLimitKey('a+x@d.com')).toBe(emailLimitKey('a@d.com'));
    expect(emailLimitKey('A+otra+mas@D.com')).toBe(emailLimitKey('a@d.com'));
    expect(emailLimitKey('a.b@d.com')).not.toBe(emailLimitKey('ab@d.com'));
    expect(emailLimitKey('a@d.com')).not.toBe(emailLimitKey('a@e.com'));
  });
  it('un correo que empieza por + no se vacía', () => {
    expect(emailLimitKey('+x@d.com')).toBe('+x@d.com');
  });
});

const limit = { max: 3, windowMs: 60_000 };

describe('SlidingWindowLimiter', () => {
  it('permite hasta el máximo y bloquea el siguiente con retryAfter', () => {
    let t = 1_000_000;
    const l = new SlidingWindowLimiter(() => t);
    for (let i = 0; i < 3; i++) expect(l.hit('k', limit).allowed).toBe(true);
    expect(l.hit('k', limit)).toEqual({ allowed: false, retryAfterSeconds: 60 });
    t += 20_000;
    expect(l.hit('k', limit)).toEqual({ allowed: false, retryAfterSeconds: 40 });
  });

  it('la ventana se desliza: al expirar el primer intento vuelve a permitir', () => {
    let t = 0;
    const l = new SlidingWindowLimiter(() => t);
    l.hit('k', limit);
    t = 30_000;
    l.hit('k', limit);
    l.hit('k', limit);
    expect(l.hit('k', limit).allowed).toBe(false);
    t = 60_001;
    expect(l.hit('k', limit).allowed).toBe(true);
  });

  it('las claves son independientes y prune libera las caducadas', () => {
    let t = 0;
    const l = new SlidingWindowLimiter(() => t);
    for (let i = 0; i < 3; i++) l.hit('a', limit);
    expect(l.hit('b', limit).allowed).toBe(true);
    t = 120_000;
    l.prune(60_000);
    expect(l.hit('a', limit).allowed).toBe(true);
  });
});

describe('SlidingWindowLimiter.reserve', () => {
  it('comprueba y registra a la vez: la reserva N+1 se rechaza con retryAfter', () => {
    const t = 1_000_000;
    const l = new SlidingWindowLimiter(() => t);
    for (let i = 0; i < 3; i++) expect(l.reserve('k', limit).allowed).toBe(true);
    expect(l.reserve('k', limit)).toEqual({ allowed: false, retryAfterSeconds: 60 });
  });

  it('release devuelve esa reserva y libera un hueco; es idempotente', () => {
    const l = new SlidingWindowLimiter(() => 1_000_000);
    const reservas = [1, 2, 3].map(() => l.reserve('k', limit));
    const first = reservas[0]!;
    if (!first.allowed) throw new Error('debía permitir');
    first.release();
    first.release();
    expect(l.reserve('k', limit).allowed).toBe(true);
    expect(l.reserve('k', limit).allowed).toBe(false);
  });

  it('release solo quita su propia reserva, no las de otras claves', () => {
    const l = new SlidingWindowLimiter(() => 1_000_000);
    const a = l.reserve('a', limit);
    for (let i = 0; i < 3; i++) l.reserve('b', limit);
    if (!a.allowed) throw new Error('debía permitir');
    a.release();
    expect(l.reserve('b', limit).allowed).toBe(false);
  });
});

describe('rateLimit (middleware)', () => {
  function build(trustProxy: boolean) {
    const limiter = new SlidingWindowLimiter();
    const app = new Hono();
    app.use(
      '/x',
      rateLimit(limiter, [{ name: 'ip', limit: { max: 2, windowMs: 60_000 }, key: (c) => clientIp(c, trustProxy) }]),
    );
    app.post('/x', (c) => c.json({ ok: true }));
    return app;
  }
  const post = (app: Hono, ip: string) => app.request('/x', { method: 'POST', headers: { 'x-forwarded-for': ip } });

  it('devuelve 429 con Retry-After y formato de error al superar el límite', async () => {
    const app = build(true);
    expect((await post(app, '1.1.1.1')).status).toBe(200);
    expect((await post(app, '1.1.1.1')).status).toBe(200);
    const res = await post(app, '1.1.1.1');
    expect(res.status).toBe(429);
    expect(Number(res.headers.get('retry-after'))).toBeGreaterThan(0);
    expect(((await res.json()) as { error: { code: string } }).error.code).toBe('rate_limited');
  });

  it('con TRUST_PROXY=true cada IP de X-Forwarded-For tiene su contador', async () => {
    const app = build(true);
    await post(app, '1.1.1.1');
    await post(app, '1.1.1.1');
    expect((await post(app, '2.2.2.2')).status).toBe(200);
  });

  it('con TRUST_PROXY=false ignora X-Forwarded-For (falsearla no evita el límite)', async () => {
    const app = build(false);
    await post(app, '1.1.1.1');
    await post(app, '2.2.2.2');
    expect((await post(app, '3.3.3.3')).status).toBe(429);
  });

  it('una regla con clave null no limita', async () => {
    const limiter = new SlidingWindowLimiter();
    const app = new Hono();
    app.use('*', rateLimit(limiter, [{ name: 'e', limit: { max: 1, windowMs: 1000 }, key: () => null }]));
    app.get('/', (c) => c.text('ok'));
    for (let i = 0; i < 3; i++) expect((await app.request('/')).status).toBe(200);
  });
});

describe('schedulePrune', () => {
  it('purga el limitador cada intervalo y su timer no impide cerrar el proceso', () => {
    vi.useFakeTimers();
    try {
      const l = new SlidingWindowLimiter();
      const prune = vi.spyOn(l, 'prune');
      const timer = schedulePrune(l, { intervalMs: 1000, maxWindowMs: 5000 });
      expect(timer.hasRef()).toBe(false);
      vi.advanceTimersByTime(3500);
      expect(prune).toHaveBeenCalledTimes(3);
      expect(prune).toHaveBeenCalledWith(5000);
      clearInterval(timer);
      vi.advanceTimersByTime(5000);
      expect(prune).toHaveBeenCalledTimes(3);
    } finally {
      vi.useRealTimers();
    }
  });

  it('por defecto usa la ventana mayor de la política (24 h desde postCommentDay, spec 009)', () => {
    // La purga no puede tirar intentos que aún cuentan para alguna regla: con el límite diario de
    // comentarios, la ventana mayor es un día.
    expect(MAX_WINDOW_MS).toBe(Math.max(...Object.values(LIMITS).map((l) => l.windowMs)));
    expect(MAX_WINDOW_MS).toBe(LIMITS.postCommentDay.windowMs);
    expect(MAX_WINDOW_MS).toBe(24 * 60 * 60_000);
  });
});

describe('SlidingWindowLimiter.peek y límites de T019a', () => {
  it('peek consulta sin registrar: no gasta intentos', () => {
    const l = new SlidingWindowLimiter(() => 0);
    for (let i = 0; i < 10; i++) expect(l.peek('k', limit)).toEqual({ allowed: true });
    for (let i = 0; i < 3; i++) l.hit('k', limit);
    expect(l.peek('k', limit)).toEqual({ allowed: false, retryAfterSeconds: 60 });
  });

  it('LIMITS fija 5 fallos/15 min para /me/password y 20/15 min por IP para reset-password', () => {
    expect(LIMITS.changePasswordFailures).toEqual({ max: 5, windowMs: 15 * 60_000 });
    expect(LIMITS.resetPasswordIp).toEqual({ max: 20, windowMs: 15 * 60_000 });
  });

  it('MAX_WINDOW_MS cubre todas las ventanas', () => {
    for (const l of Object.values(LIMITS)) expect(MAX_WINDOW_MS).toBeGreaterThanOrEqual(l.windowMs);
  });
});

describe('límites sociales por user_id (spec 008, research R10)', () => {
  it('LIMITS: socialLookup 10/min y 60/h, socialWrite 30/min, socialRead 60/min', () => {
    expect(LIMITS.socialLookup).toEqual({ max: 10, windowMs: 60_000 });
    expect(LIMITS.socialLookupHour).toEqual({ max: 60, windowMs: 60 * 60_000 });
    expect(LIMITS.socialWrite).toEqual({ max: 30, windowMs: 60_000 });
    expect(LIMITS.socialRead).toEqual({ max: 60, windowMs: 60_000 });
  });

  /** Dos rutas que comparten el mismo tipo de límite y una tercera de otro tipo. */
  function socialApp(now: () => number) {
    const limiter = new SlidingWindowLimiter(now);
    const app = new Hono<{ Variables: { userId: string } }>();
    app.use('*', async (c, next) => {
      c.set('userId', c.req.header('x-user') ?? 'u1');
      await next();
    });
    let reached = 0;
    const ok = (c: { text: (s: string) => Response }) => {
      reached++;
      return c.text('ok');
    };
    app.post('/lookup', socialRateLimit(limiter, 'lookup'), ok);
    app.post('/request', socialRateLimit(limiter, 'lookup'), ok);
    app.post('/write', socialRateLimit(limiter, 'write'), ok);
    app.get('/read', socialRateLimit(limiter, 'read'), ok);
    return { app, reached: () => reached };
  }

  it('búsqueda y solicitud comparten el límite: la undécima en un minuto da 429 con Retry-After sin llegar a la ruta', async () => {
    let t = 0;
    const { app, reached } = socialApp(() => t);
    for (let i = 0; i < 10; i++) {
      expect((await app.request(i % 2 ? '/lookup' : '/request', { method: 'POST' })).status).toBe(200);
    }
    const res = await app.request('/lookup', { method: 'POST' });
    expect(res.status).toBe(429);
    expect(res.headers.get('retry-after')).toBe('60');
    expect(await res.json()).toEqual({
      error: { code: 'rate_limited', message: 'Demasiados intentos. Inténtalo de nuevo más tarde.' },
    });
    expect(reached()).toBe(10);
    // Otro usuario y otro tipo de límite no se ven afectados.
    expect((await app.request('/lookup', { method: 'POST', headers: { 'x-user': 'u2' } })).status).toBe(200);
    expect((await app.request('/write', { method: 'POST' })).status).toBe(200);
    // Tras el minuto vuelve a dejar.
    t += 60_001;
    expect((await app.request('/lookup', { method: 'POST' })).status).toBe(200);
  });

  it('búsqueda: como mucho 60 por hora aunque se repartan en minutos', async () => {
    let t = 0;
    const { app } = socialApp(() => t);
    for (let i = 0; i < 60; i++) {
      if (i % 10 === 0) t += 61_000;
      expect((await app.request('/lookup', { method: 'POST' })).status, `intento ${i}`).toBe(200);
    }
    t += 61_000;
    expect((await app.request('/lookup', { method: 'POST' })).status).toBe(429);
  });

  it('escritura 30/min y lectura 60/min', async () => {
    const { app } = socialApp(() => 0);
    for (let i = 0; i < 30; i++) expect((await app.request('/write', { method: 'POST' })).status).toBe(200);
    expect((await app.request('/write', { method: 'POST' })).status).toBe(429);
    for (let i = 0; i < 60; i++) expect((await app.request('/read')).status).toBe(200);
    expect((await app.request('/read')).status).toBe(429);
  });
});
