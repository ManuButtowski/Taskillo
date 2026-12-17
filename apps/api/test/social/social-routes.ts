// Registro de las rutas sociales de la API (spec 008, contracts/api.md §2 a §6). Fuente única para
// los guardias de `route-guards.test.ts` y para la matriz de `uniform-404.test.ts` (T010; QA del
// bloque 2, hallazgos 1 a 3): toda ruta registrada bajo /social, /friends, /blocks, /invites o
// /groups/{id}/privacy tiene que estar aquí, con
// - `cover`: `matrix` (la matriz de 404 uniforme la recorre con los casos de privacidad.json),
//   `idempotent` (204 en todos los casos, también en la matriz) o `exempt` con su motivo;
// - `limit`: la clase de límite de R10 que debe aplicar (`lookup`, `write` o `read`);
// - `send`: una petición de ejemplo (la usan los guardias de sesión viva y de límite).
// Una ruta nueva que no se añade aquí rompe `route-guards.test.ts`.
import type { SocialLimitKind } from '../../src/lib/rate-limit.js';
import type { TestApp } from '../support/app.js';
import { bearer, del, getJson, patchJson, postJson } from '../support/http.js';

export interface SampleIds {
  userId: string;
  username: string;
  token: string;
  inviteId: string;
  groupId: string;
  date: string;
  /** Spec 009: un completado (de quien recibe la petición o ajeno, según el guardia). */
  completionId: string;
  /** Spec 009: una publicación y un comentario (de otra persona, según el guardia). */
  postId: string;
  commentId: string;
}

export type Cover = { kind: 'matrix' } | { kind: 'idempotent' } | { kind: 'exempt'; reason: string };

/** Spec 009: las rutas de mi completado tienen sus propios límites (research R10). */
export type RouteLimitKind = SocialLimitKind | 'completionSocial' | 'photoUpload' | 'timelineRead' | 'postLike' | 'postComment';

export interface SocialRoute {
  /** `MÉTODO /ruta` con el formato de Hono (`:param`), con el prefijo `/api/v1`. */
  key: string;
  cover: Cover;
  limit: RouteLimitKind;
  send: (t: TestApp, accessToken: string, ids: SampleIds) => Response | Promise<Response>;
}

const M = { kind: 'matrix' } as const;
const I = { kind: 'idempotent' } as const;
const exempt = (reason: string): Cover => ({ kind: 'exempt', reason });

export const SOCIAL_ROUTES: SocialRoute[] = [
  {
    key: 'POST /api/v1/social/lookup',
    cover: M,
    limit: 'lookup',
    send: (t, a, x) => postJson(t.app, '/social/lookup', { username: x.username }, bearer(a)),
  },
  {
    key: 'GET /api/v1/friends',
    cover: exempt('sin destino: solo devuelve mis propias listas'),
    limit: 'read',
    send: (t, a) => getJson(t.app, '/friends', bearer(a)),
  },
  {
    key: 'POST /api/v1/friends/requests',
    cover: M,
    limit: 'lookup',
    send: (t, a, x) => postJson(t.app, '/friends/requests', { username: x.username }, bearer(a)),
  },
  {
    key: 'POST /api/v1/friends/requests/:userId/accept',
    cover: M,
    limit: 'write',
    send: (t, a, x) => postJson(t.app, `/friends/requests/${x.userId}/accept`, undefined, bearer(a)),
  },
  {
    key: 'POST /api/v1/friends/requests/:userId/decline',
    cover: I,
    limit: 'write',
    send: (t, a, x) => postJson(t.app, `/friends/requests/${x.userId}/decline`, undefined, bearer(a)),
  },
  {
    key: 'DELETE /api/v1/friends/:userId',
    cover: I,
    limit: 'write',
    send: (t, a, x) => del(t.app, `/friends/${x.userId}`, bearer(a)),
  },
  {
    key: 'GET /api/v1/friends/:userId/schedule',
    cover: M,
    limit: 'read',
    send: (t, a, x) => getJson(t.app, `/friends/${x.userId}/schedule?date=${x.date}`, bearer(a)),
  },
  {
    key: 'GET /api/v1/friends/ranking',
    cover: exempt('sin destino: yo y mis amigos aceptados (los demás no entran)'),
    limit: 'read',
    send: (t, a, x) => getJson(t.app, `/friends/ranking?period=week&date=${x.date}`, bearer(a)),
  },
  {
    key: 'GET /api/v1/friends/:userId/cups',
    cover: M,
    limit: 'read',
    send: (t, a, x) => getJson(t.app, `/friends/${x.userId}/cups?period=month&date=${x.date}`, bearer(a)),
  },
  {
    key: 'GET /api/v1/blocks',
    cover: exempt('sin destino: solo mis bloqueos'),
    limit: 'read',
    send: (t, a) => getJson(t.app, '/blocks', bearer(a)),
  },
  {
    key: 'POST /api/v1/blocks',
    cover: I,
    limit: 'write',
    send: (t, a, x) => postJson(t.app, '/blocks', { userId: x.userId }, bearer(a)),
  },
  {
    key: 'DELETE /api/v1/blocks/:userId',
    cover: I,
    limit: 'write',
    send: (t, a, x) => del(t.app, `/blocks/${x.userId}`, bearer(a)),
  },
  {
    key: 'POST /api/v1/invites',
    cover: exempt('sin destino: crea una invitación propia'),
    limit: 'write',
    send: (t, a) => postJson(t.app, '/invites', undefined, bearer(a)),
  },
  {
    key: 'GET /api/v1/invites',
    cover: exempt('sin destino: solo mis invitaciones activas'),
    limit: 'read',
    send: (t, a) => getJson(t.app, '/invites', bearer(a)),
  },
  {
    key: 'DELETE /api/v1/invites/:inviteId',
    cover: I,
    limit: 'write',
    send: (t, a, x) => del(t.app, `/invites/${x.inviteId}`, bearer(a)),
  },
  {
    key: 'POST /api/v1/invites/preview',
    cover: M,
    limit: 'lookup',
    send: (t, a, x) => postJson(t.app, '/invites/preview', { token: x.token }, bearer(a)),
  },
  {
    key: 'POST /api/v1/invites/accept',
    cover: M,
    limit: 'lookup',
    send: (t, a, x) => postJson(t.app, '/invites/accept', { token: x.token }, bearer(a)),
  },
  {
    key: 'PATCH /api/v1/groups/:groupId/privacy',
    cover: M,
    limit: 'write',
    send: (t, a, x) => patchJson(t.app, `/groups/${x.groupId}/privacy`, { isVisibleToFriends: true }, bearer(a)),
  },
  // Spec 009 (contracts/api.md §2): mi completado. Su 404 uniforme (completado ajeno, desmarcado,
  // inexistente o id mal formado) lo prueban test/posts/publication.test.ts y test/photos/upload.test.ts;
  // la matriz de privacidad.json no aplica (no hay otra persona).
  ...(
    [
      ['PUT', 'publication', 'completionSocial'],
      ['DELETE', 'publication', 'completionSocial'],
      ['PUT', 'comment', 'completionSocial'],
      ['PUT', 'photo', 'photoUpload'],
      ['DELETE', 'photo', 'completionSocial'],
      ['GET', 'photo', 'completionSocial'],
    ] as const
  ).map(
    ([method, leaf, limit]): SocialRoute => ({
      key: `${method} /api/v1/me/completions/:completionId/${leaf}`,
      cover: exempt('solo mi completado: 404 uniforme en publication.test.ts y upload.test.ts'),
      limit,
      send: (t, a, x) =>
        t.app.request(`/api/v1/me/completions/${x.completionId}/${leaf}`, {
          method,
          headers: {
            ...bearer(a),
            ...(leaf === 'comment' ? { 'content-type': 'application/json' } : leaf === 'photo' && method === 'PUT' ? { 'content-type': 'image/webp' } : {}),
          },
          ...(leaf === 'comment' && method === 'PUT'
            ? { body: JSON.stringify({ comment: 'Hecho' }) }
            : leaf === 'photo' && method === 'PUT'
              ? { body: new Uint8Array([0x52, 0x49, 0x46, 0x46]) }
              : {}),
        }),
    }),
  ),
  // Spec 009 (contracts/api.md §3): timeline y detalle.
  {
    key: 'GET /api/v1/timeline',
    cover: exempt('sin destino: publicaciones de mis amigos, con el filtro en SQL (timeline-privacy.test.ts)'),
    limit: 'timelineRead',
    send: (t, a) => getJson(t.app, '/timeline', bearer(a)),
  },
  {
    key: 'GET /api/v1/posts/:postId',
    cover: exempt('matriz de publicaciones de privacidad.json (ruta post): T011'),
    limit: 'timelineRead',
    send: (t, a, x) => getJson(t.app, `/posts/${x.postId}`, bearer(a)),
  },
  // Spec 009 (contracts/api.md §4): me gusta, comentarios y ocultar.
  {
    key: 'PUT /api/v1/posts/:postId/like',
    cover: exempt('matriz de publicaciones de privacidad.json (ruta post): T011'),
    limit: 'postLike',
    send: (t, a, x) => t.app.request(`/api/v1/posts/${x.postId}/like`, { method: 'PUT', headers: bearer(a) }),
  },
  {
    key: 'DELETE /api/v1/posts/:postId/like',
    cover: exempt('matriz de publicaciones de privacidad.json (ruta post): T011'),
    limit: 'postLike',
    send: (t, a, x) => del(t.app, `/posts/${x.postId}/like`, bearer(a)),
  },
  {
    key: 'GET /api/v1/posts/:postId/comments',
    cover: exempt('matriz de publicaciones de privacidad.json (ruta post): T011'),
    limit: 'timelineRead',
    send: (t, a, x) => getJson(t.app, `/posts/${x.postId}/comments`, bearer(a)),
  },
  {
    key: 'POST /api/v1/posts/:postId/comments',
    cover: exempt('matriz de publicaciones de privacidad.json (ruta post): T011'),
    limit: 'postComment',
    send: (t, a, x) => postJson(t.app, `/posts/${x.postId}/comments`, { commentId: x.commentId, body: 'Hola' }, bearer(a)),
  },
  {
    key: 'DELETE /api/v1/posts/:postId/comments/:commentId',
    cover: exempt('matriz de publicaciones de privacidad.json (ruta post): T011'),
    limit: 'write',
    send: (t, a, x) => del(t.app, `/posts/${x.postId}/comments/${x.commentId}`, bearer(a)),
  },
  {
    key: 'POST /api/v1/posts/:postId/hide',
    cover: exempt('matriz de publicaciones de privacidad.json (ruta post): T011'),
    limit: 'write',
    send: (t, a, x) => postJson(t.app, `/posts/${x.postId}/hide`, undefined, bearer(a)),
  },
];

/** ¿La ruta pertenece a la superficie social que vigilan los guardias? */
export const isSocialPath = (path: string) =>
  /^\/api\/v1\/(social|friends|blocks|invites)(\/|$)/.test(path) ||
  /^\/api\/v1\/groups\/:groupId\/privacy$/.test(path) ||
  /^\/api\/v1\/me\/completions\//.test(path) ||
  /^\/api\/v1\/(timeline|posts)(\/|$)/.test(path);

/**
 * Ficheros de rutas de la superficie social: ninguno puede escribir un 404 a mano (solo
 * `socialNotFound`). Cualquier fichero de `src/routes/` que importe de `../social/` debe estar aquí.
 */
export const SOCIAL_ROUTE_FILES = ['social.ts', 'invites.ts', 'group-privacy.ts', 'completions.ts', 'posts.ts'];
