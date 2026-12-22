// Acceso a otro usuario (spec 008, research R2; data-model.md "Acceso").
// - `resolveAccess` obtiene en UNA sola sentencia SQL todos los hechos (existe, lo social y compartir
//   del destino, amistad de la pareja, bloqueo en cada sentido). "No existe" y "sin permiso" recorren
//   exactamente el mismo camino: la misma consulta indexada, exista o no el destino (SC-002).
// - `decideAccess` (pura) decide con esos hechos. Su tabla de verdad es la batería compartida
//   `packages/contrato/casos/privacidad.json` → `acceso` (test/social/access.test.ts).
// Orden fijo de comprobaciones (las que no revelan nada del otro van primero, R2):
//   1. quien llama tiene lo social apagado → social_disabled (depende solo de él);
//   2. el destino no existe, me ha bloqueado o tiene lo social apagado → not_found;
//   3. soy yo → self (búsqueda, solicitud, invitación) o not_found (lecturas por id, aceptar);
//   4. lo bloqueé yo → blocked_by_you (solicitud, invitación), ok en la búsqueda (relación
//      blocked_by_you) y not_found en el resto;
//   5. relación: aceptar exige su solicitud pendiente hacia mí; cuadrante y desglose, amistad
//      aceptada; el cuadrante, además, que comparta.
// Spec 009 (research R6; data-model.md "Acceso a una publicación"): destino `{ postId }`. La misma
// sentencia une la publicación por post_id (también con un id mal formado, el de un completado o el de una
// tarea, que no casan con nada) y toma a su autor como destino; añade los hechos `post`. Ruta 'post':
//   1. quien llama apagado → social_disabled; 2. no existe, autor apagado o me bloqueó → not_found;
//   3. soy el autor → ok si está viva (aunque su grupo ya no sea visible); 4. lo bloqueé, no somos
//   amigos aceptados, retirada, tarea borrada, grupo no visible u oculta por mí → not_found; 5. ok.
import { sql } from 'drizzle-orm';
import type { DbExecutor } from '../auth/sessions.js';
import type { FriendshipStatus } from '../db/schema.js';

export type AccessRoute = 'lookup' | 'request' | 'invite' | 'accept' | 'schedule' | 'cups' | 'post';
export type AccessResult = 'ok' | 'not_found' | 'social_disabled' | 'self' | 'blocked_by_you';
export type FriendshipFact = 'none' | 'pending_out' | 'pending_in' | 'declined_out' | 'declined_in' | 'accepted';

/** Hechos de una publicación (solo con destino `{ postId }`). */
export interface PostFacts {
  /** Hay un completado con ese post_id. */
  exists: boolean;
  /** Publicado y con el completado vivo. */
  live: boolean;
  taskAlive: boolean;
  /** Grupo vivo y visible para los amigos (sin grupo → false). */
  groupVisible: boolean;
  hiddenByViewer: boolean;
}

export interface AccessFacts {
  viewerSocial: boolean;
  targetExists: boolean;
  isSelf: boolean;
  targetSocial: boolean;
  targetShare: boolean;
  friendship: FriendshipFact;
  blockedByTarget: boolean;
  blockedByViewer: boolean;
  /** Solo con destino `{ postId }`. */
  post?: PostFacts;
}

export function decideAccess(route: AccessRoute, f: AccessFacts): AccessResult {
  if (!f.viewerSocial) return 'social_disabled';
  if (!f.targetExists || f.blockedByTarget || !f.targetSocial) return 'not_found';
  if (route === 'post') return decidePost(f);
  if (f.isSelf) return route === 'lookup' || route === 'request' || route === 'invite' ? 'self' : 'not_found';
  switch (route) {
    case 'lookup':
      return 'ok';
    case 'request':
    case 'invite':
      return f.blockedByViewer ? 'blocked_by_you' : 'ok';
    case 'accept':
      return !f.blockedByViewer && f.friendship === 'pending_in' ? 'ok' : 'not_found';
    case 'cups':
      return !f.blockedByViewer && f.friendship === 'accepted' ? 'ok' : 'not_found';
    case 'schedule':
      return !f.blockedByViewer && f.friendship === 'accepted' && f.targetShare ? 'ok' : 'not_found';
  }
}

/** Pasos 3 a 5 de la ruta 'post' (1 y 2 ya los hizo `decideAccess`). Sin hechos de publicación, nunca ok. */
function decidePost(f: AccessFacts): AccessResult {
  const p = f.post;
  if (!p || !p.exists) return 'not_found';
  if (f.isSelf) return p.live ? 'ok' : 'not_found';
  if (f.blockedByViewer || f.friendship !== 'accepted') return 'not_found';
  if (!p.live || !p.taskAlive || !p.groupVisible || p.hiddenByViewer) return 'not_found';
  return 'ok';
}

/**
 * Destino por id (rutas `/{userId}`), por nombre exacto (búsqueda y solicitud) o por el hash del token
 * de una invitación ACTIVA (sin usar, sin revocar, sin caducar): el destino es quien la creó.
 */
export type AccessTarget = { userId: string } | { username: string } | { inviteTokenHash: string } | { postId: string };

export interface AccessTargetRow {
  id: string;
  username: string;
  displayName: string;
  socialEnabled: boolean;
  shareSchedule: boolean;
}

export interface AccessFriendshipRow {
  id: string;
  requesterId: string;
  status: FriendshipStatus;
  createdAt: Date;
}

export interface ResolvedAccess {
  facts: AccessFacts;
  /** Datos del destino: solo para construir respuestas cuando la decisión es `ok`. */
  target: AccessTargetRow | null;
  friendship: AccessFriendshipRow | null;
  /** Id de la invitación activa (solo con destino por token). */
  inviteId: string | null;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

interface Row {
  viewer_social: boolean;
  target_id: string | null;
  target_username: string | null;
  target_display_name: string | null;
  target_social: boolean | null;
  target_share: boolean | null;
  f_id: string | null;
  f_requester: string | null;
  f_status: FriendshipStatus | null;
  f_created: Date | string | null;
  blocked_by_target: boolean;
  blocked_by_viewer: boolean;
  invite_id: string | null;
  p_exists: boolean;
  p_live: boolean;
  p_task_alive: boolean;
  p_group_visible: boolean;
  p_hidden: boolean;
}

function friendshipFact(viewerId: string, requester: string | null, status: FriendshipStatus | null): FriendshipFact {
  if (!status) return 'none';
  if (status === 'accepted') return 'accepted';
  const mine = requester === viewerId;
  if (status === 'pending') return mine ? 'pending_out' : 'pending_in';
  return mine ? 'declined_out' : 'declined_in';
}

/**
 * Hechos de acceso de `viewerId` sobre el destino, en una sola sentencia. Un id mal formado no corta
 * el camino: se consulta igual con un destino nulo (misma sentencia que un id que no existe).
 * Vale dentro de una transacción (`ex`), p. ej. la `REPEATABLE READ` del cuadrante.
 */
export async function resolveAccess(ex: DbExecutor, viewerId: string, target: AccessTarget): Promise<ResolvedAccess> {
  // La misma sentencia para los tres tipos de destino (la invitación se une siempre; sin token, con
  // un hash nulo que no casa con nada).
  // La publicación también se une siempre (sin destino `{ postId }`, con un id nulo que no casa).
  const tokenHash = 'inviteTokenHash' in target ? target.inviteTokenHash : null;
  const isPost = 'postId' in target;
  const postId = 'postId' in target && UUID.test(target.postId) ? target.postId : null;
  const targetCond =
    'userId' in target
      ? sql`t.id = ${UUID.test(target.userId) ? target.userId : null}::uuid`
      : 'username' in target
        ? sql`t.username = ${target.username}::citext`
        : isPost
          ? sql`t.id = pc.user_id`
          : sql`t.id = inv.inviter_id`;
  const result = await ex.execute(sql`
    SELECT v.social_enabled AS viewer_social,
           t.id AS target_id, t.username::text AS target_username, t.display_name AS target_display_name,
           t.social_enabled AS target_social, t.share_schedule AS target_share,
           f.id AS f_id, f.requester_id AS f_requester, f.status AS f_status, f.created_at AS f_created,
           (bt.blocker_id IS NOT NULL) AS blocked_by_target,
           (bv.blocker_id IS NOT NULL) AS blocked_by_viewer,
           inv.id AS invite_id,
           (pc.id IS NOT NULL) AS p_exists,
           (pc.id IS NOT NULL AND pc.published_at IS NOT NULL AND pc.deleted_at IS NULL) AS p_live,
           (pt.id IS NOT NULL AND pt.deleted_at IS NULL) AS p_task_alive,
           (pg.id IS NOT NULL AND pg.deleted_at IS NULL AND pg.is_visible_to_friends) AS p_group_visible,
           (ph.user_id IS NOT NULL) AS p_hidden
    FROM users v
    LEFT JOIN friend_invites inv
      ON inv.token_hash = ${tokenHash}::text
     AND inv.revoked_at IS NULL AND inv.used_at IS NULL AND inv.expires_at > now()
    LEFT JOIN task_completions pc ON pc.post_id = ${postId}::uuid
    LEFT JOIN tasks pt ON pt.id = pc.task_id AND pt.user_id = pc.user_id
    LEFT JOIN task_groups pg ON pg.id = pt.group_id AND pg.user_id = pt.user_id
    LEFT JOIN hidden_posts ph ON ph.post_id = pc.post_id AND ph.user_id = v.id
    LEFT JOIN users t ON ${targetCond}
    LEFT JOIN friendships f
      ON LEAST(f.requester_id, f.addressee_id) = LEAST(v.id, t.id)
     AND GREATEST(f.requester_id, f.addressee_id) = GREATEST(v.id, t.id)
     AND t.id <> v.id
    LEFT JOIN user_blocks bt ON bt.blocker_id = t.id AND bt.blocked_id = v.id
    LEFT JOIN user_blocks bv ON bv.blocker_id = v.id AND bv.blocked_id = t.id
    WHERE v.id = ${viewerId}::uuid`);
  const row = (result as unknown as Row[])[0];
  // Sin fila de quien llama (no debería pasar con sesión viva): no puede usar nada social.
  if (!row) {
    return {
      facts: {
        viewerSocial: false,
        targetExists: false,
        isSelf: false,
        targetSocial: false,
        targetShare: false,
        friendship: 'none',
        blockedByTarget: false,
        blockedByViewer: false,
        ...(isPost ? { post: { exists: false, live: false, taskAlive: false, groupVisible: false, hiddenByViewer: false } } : {}),
      },
      target: null,
      friendship: null,
      inviteId: null,
    };
  }
  const exists = row.target_id !== null;
  const post: PostFacts | undefined = isPost
    ? {
        exists: row.p_exists && exists,
        live: row.p_live && exists,
        taskAlive: row.p_task_alive && exists,
        groupVisible: row.p_group_visible && exists,
        hiddenByViewer: row.p_hidden && exists,
      }
    : undefined;
  return {
    facts: {
      viewerSocial: row.viewer_social,
      targetExists: exists,
      isSelf: exists && row.target_id === viewerId,
      targetSocial: row.target_social ?? false,
      targetShare: row.target_share ?? false,
      friendship: friendshipFact(viewerId, row.f_requester, row.f_status),
      blockedByTarget: row.blocked_by_target,
      blockedByViewer: row.blocked_by_viewer,
      ...(post ? { post } : {}),
    },
    target: exists
      ? {
          id: row.target_id!,
          username: row.target_username!,
          displayName: row.target_display_name!,
          socialEnabled: row.target_social!,
          shareSchedule: row.target_share!,
        }
      : null,
    friendship:
      row.f_id !== null
        ? {
            id: row.f_id,
            requesterId: row.f_requester!,
            status: row.f_status!,
            createdAt: row.f_created instanceof Date ? row.f_created : new Date(row.f_created!),
          }
        : null,
    inviteId: row.invite_id,
  };
}
