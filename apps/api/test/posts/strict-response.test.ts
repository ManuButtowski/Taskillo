// Guardia de respuesta estricta de las publicaciones (spec 009, T009; research R7 y R12). Un mapeo que
// añade un campo a `TimelinePost` (en el elemento, en `author` o en `photo`) o al sobre produce un 500 sin
// datos, nunca una fuga: los esquemas son `.strict()` en todos los niveles y las rutas pasan por
// `respondStrict`. Si alguien cambia un esquema a `z.object` (que descarta en silencio) o a
// `.passthrough()`, este test falla.
import { Hono } from 'hono';
import type { z } from 'zod';
import { describe, expect, it } from 'vitest';
import { createLogger } from '../../src/lib/logger.js';
import { CommentResponse, CommentsResponse, LikeState, PostResponse, TimelineResponse } from '../../src/posts/schemas.js';
import { respondStrict } from '../../src/social/not-found.js';

const post = {
  postId: '0193a1b2-0000-7000-8000-000000000001',
  author: { userId: '0193a1b2-0000-7000-8000-000000000002', username: 'ana', displayName: 'Ana' },
  taskTitle: 'Correr',
  groupName: 'Deporte',
  colorHex: '#22C55E',
  completedAt: '2026-12-17T07:42:10.123Z',
  completedOn: '2026-12-17',
  publishedAt: '2026-12-17T07:42:12.000Z',
  comment: 'Con lluvia',
  photo: { url: 'https://example.test/p/x.webp?sig=1', expiresAt: '2026-12-17T07:47:12.000Z' },
  likeCount: 3,
  likedByMe: false,
  commentCount: 1,
  isMine: false,
};

async function send(schema: z.ZodType, body: unknown) {
  const logs: string[] = [];
  const a = new Hono();
  a.get('/x', (c) => respondStrict(c, createLogger({ write: (l) => void logs.push(l) }), schema, body));
  const res = await a.request('/x');
  return { status: res.status, text: await res.text(), logs: logs.join('\n') };
}

describe('respuesta estricta del timeline y del detalle', () => {
  it('los cuerpos correctos salen con 200', async () => {
    expect((await send(TimelineResponse, { items: [post, { ...post, photo: null }], nextCursor: null })).status).toBe(200);
    expect((await send(PostResponse, { post })).status).toBe(200);
  });

  const fugas: [string, z.ZodType, unknown][] = [
    ['id del completado en el elemento', TimelineResponse, { items: [{ ...post, completionId: 'SECRETO-ID' }], nextCursor: null }],
    ['notas en el elemento', TimelineResponse, { items: [{ ...post, notes: 'SECRETO-NOTA' }], nextCursor: null }],
    ['correo en author', TimelineResponse, { items: [{ ...post, author: { ...post.author, email: 'SECRETO@x' } }], nextCursor: null }],
    ['zona en author', PostResponse, { post: { ...post, author: { ...post.author, timezone: 'SECRETO-ZONA' } } }],
    ['clave en photo', TimelineResponse, { items: [{ ...post, photo: { ...post.photo, key: 'p/SECRETO.webp' } }], nextCursor: null }],
    ['copa en el detalle', PostResponse, { post: { ...post, pointsAwarded: 1, x: 'SECRETO' } }],
    ['campo en el sobre', TimelineResponse, { items: [], nextCursor: null, debug: 'SECRETO' }],
    ['campo junto a post', PostResponse, { post, taskId: 'SECRETO' }],
  ];
  for (const [nombre, schema, body] of fugas) {
    it(`${nombre}: 500 sin datos y el log sin el valor`, async () => {
      const r = await send(schema, body);
      expect(r.status).toBe(500);
      expect(r.text).toBe('{"error":{"code":"internal_error","message":"Error interno del servidor."}}');
      expect(r.logs).toContain('strict_response_violation');
      expect(r.logs).not.toContain('SECRETO');
    });
  }
});

describe('respuesta estricta de me gusta y comentarios', () => {
  const comment = {
    commentId: '0193a1b2-0000-7000-8000-000000000003',
    author: { username: 'beto', displayName: 'Beto', isMe: false },
    body: '¡Bien!',
    createdAt: '2026-12-17T07:50:00.000Z',
    canDelete: false,
  };
  it('los cuerpos correctos salen con 200', async () => {
    expect((await send(LikeState, { liked: true, likeCount: 2 })).status).toBe(200);
    expect((await send(CommentsResponse, { items: [comment], nextCursor: null })).status).toBe(200);
    expect((await send(CommentResponse, { comment })).status).toBe(200);
  });
  const fugas: [string, z.ZodType, unknown][] = [
    ['quién dio me gusta', LikeState, { liked: true, likeCount: 2, likedBy: ['SECRETO'] }],
    ['id del autor del comentario', CommentsResponse, { items: [{ ...comment, author: { ...comment.author, userId: 'SECRETO' } }], nextCursor: null }],
    ['id de la publicación en el comentario', CommentResponse, { comment: { ...comment, postId: 'SECRETO' } }],
    ['campo en el sobre de comentarios', CommentsResponse, { items: [], nextCursor: null, total: 'SECRETO' }],
  ];
  for (const [nombre, schema, body] of fugas) {
    it(`${nombre}: 500 sin datos y el log sin el valor`, async () => {
      const r = await send(schema, body);
      expect(r.status).toBe(500);
      expect(r.logs).not.toContain('SECRETO');
    });
  }
});
