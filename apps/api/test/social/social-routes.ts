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
}

export type Cover = { kind: 'matrix' } | { kind: 'idempotent' } | { kind: 'exempt'; reason: string };

export interface SocialRoute {
  /** `MÉTODO /ruta` con el formato de Hono (`:param`), con el prefijo `/api/v1`. */
  key: string;
  cover: Cover;
  limit: SocialLimitKind;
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
];

/** ¿La ruta pertenece a la superficie social que vigilan los guardias? */
export const isSocialPath = (path: string) =>
  /^\/api\/v1\/(social|friends|blocks|invites)(\/|$)/.test(path) || /^\/api\/v1\/groups\/:groupId\/privacy$/.test(path);

/**
 * Ficheros de rutas de la superficie social: ninguno puede escribir un 404 a mano (solo
 * `socialNotFound`). Cualquier fichero de `src/routes/` que importe de `../social/` debe estar aquí.
 */
export const SOCIAL_ROUTE_FILES = ['social.ts', 'invites.ts', 'group-privacy.ts'];
