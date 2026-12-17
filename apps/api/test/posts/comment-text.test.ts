// Texto de los comentarios (spec 009, T028; QA bloque 3, hallazgo 3; contracts/casos-compartidos.md
// "textos.json"). Test-primero: cada caso de packages/contrato/casos/textos.json en la regla pura
// (`hasVisibleChar`, `BIDI_CONTROL`), en `normalizeCommentBody` (comentario de una publicación), en
// `CompletionComment` (comentario del completado) y en `POST /posts/{postId}/comments` con el cuerpo en
// bruto del 422. Los dos ejemplos del informe de QA (U+200B solo y U+202E) dan 422.
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Database } from '../../src/db/client.js';
import { BIDI_CONTROL, hasVisibleChar } from '../../src/lib/text.js';
import { SlidingWindowLimiter } from '../../src/lib/rate-limit.js';
import { normalizeCommentBody } from '../../src/posts/comments.js';
import { CompletionComment } from '../../src/sync/schemas.js';
import type { Account } from '../support/accounts.js';
import { buildTestApp, type TestApp } from '../support/app.js';
import { setupTestDb, truncateAll } from '../support/db.js';
import { bearer } from '../support/http.js';
import { makeFriends, socialAccount } from '../social/seed-friend.js';
import { insertPost, type SeededPost } from './post-support.js';
import { textos } from './textos.js';

const INVALID_BODY = '{"error":{"code":"validation_error","message":"El comentario debe tener entre 1 y 500 caracteres."}}';

describe('textos.json: forma', () => {
  it('cubre los dos ejemplos del QA, los rellenos invisibles, los controles bidireccionales y los válidos', () => {
    const entradas = textos.map((c) => c.entrada);
    for (const e of ['\u200b', 'abc\u202edef', '\u202e', '\u2800', ' \u200b\u2060 ', '\u3164', '\ufeff', '\u2066x\u2069', 'a\u200fb', '👍\ufe0f', ' hola ', ' ']) {
      expect(entradas, JSON.stringify(e)).toContain(e);
    }
    expect(textos.filter((c) => c.publicacion === 'valido').length).toBeGreaterThan(4);
    // Coherencia: lo que no vale como comentario de publicación no se guarda como comentario del completado
    // salvo cuando es vacío (null).
    for (const c of textos) {
      if (c.publicacion === 'valido') expect(c.completado, c.nombre).toBe(c.entrada.trim());
      else expect([null, 'invalido'], c.nombre).toContain(c.completado);
    }
  });
});

describe('regla pura (src/lib/text.ts)', () => {
  it('hasVisibleChar y BIDI_CONTROL', () => {
    expect(hasVisibleChar('\u200b\u2060\u3164\uffa0\ufeff\u00ad\u200e\u200f\ufe0f \n')).toBe(false);
    expect(hasVisibleChar('ho\u200bla')).toBe(true);
    expect(hasVisibleChar('👨\u200d👩\u200d👧')).toBe(true);
    for (const cp of [0x202a, 0x202b, 0x202c, 0x202d, 0x202e, 0x2066, 0x2067, 0x2068, 0x2069]) {
      expect(BIDI_CONTROL.test(`a${String.fromCodePoint(cp)}b`), cp.toString(16)).toBe(true);
    }
    for (const cp of [0x200e, 0x200f, 0x200d, 0x2060]) expect(BIDI_CONTROL.test(`a${String.fromCodePoint(cp)}b`), cp.toString(16)).toBe(false);
  });
});

describe('cada caso de textos.json', () => {
  for (const c of textos) {
    it(`${c.nombre}: publicación ${c.publicacion}, completado ${JSON.stringify(c.completado)}`, () => {
      const pub = normalizeCommentBody(c.entrada);
      if (c.publicacion === 'valido') expect(pub).toBe(c.entrada.trim());
      else expect(pub).toBeNull();
      const done = CompletionComment.safeParse(c.entrada);
      if (c.completado === 'invalido') expect(done.success).toBe(false);
      else expect(done.success && done.data).toBe(c.completado);
    });
  }
});

describe('POST /posts/{postId}/comments con cada caso (cuerpo en bruto)', () => {
  let db: Database;
  let sql: Database['client'];
  let t: TestApp;
  let ana: Account;
  let post: SeededPost;

  beforeAll(async () => {
    db = await setupTestDb();
    sql = db.client;
  });
  beforeEach(async () => {
    await truncateAll(sql);
    let now = 0;
    t = buildTestApp({ db, photoStorage: null, photoCollector: null, limiter: new SlidingWindowLimiter(() => (now += 600_000)) });
    ana = await socialAccount(t, 'ana_textos');
    const beto = await socialAccount(t, 'beto_textos');
    await makeFriends(sql, ana.userId, beto.userId);
    post = await insertPost(sql, beto.userId);
  });
  afterAll(async () => {
    await sql?.end();
  });

  it('válidos → 201 con el texto recortado tal cual; inválidos → 422 con el cuerpo exacto y nada guardado', async () => {
    for (const c of textos) {
      const res = await t.app.request(`/api/v1/posts/${post.postId}/comments`, {
        method: 'POST',
        headers: { ...bearer(ana.accessToken), 'content-type': 'application/json' },
        body: JSON.stringify({ clientId: uuidv7(), body: c.entrada }),
      });
      const text = await res.text();
      if (c.publicacion === 'valido') {
        expect(res.status, c.nombre).toBe(201);
        expect((JSON.parse(text) as { comment: { body: string } }).comment.body, c.nombre).toBe(c.entrada.trim());
      } else {
        expect(res.status, c.nombre).toBe(422);
        expect(text, c.nombre).toBe(INVALID_BODY);
      }
    }
    const [row] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM post_comments`;
    expect(row!.n).toBe(textos.filter((c) => c.publicacion === 'valido').length);
  });
});
