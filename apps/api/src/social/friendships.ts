// Búsqueda y amistades (spec 008, contracts/api.md §3; research R1 y R2).
// Máquina de estados de R1 (una fila por pareja en `friendships`). Toda transición va bajo
// `pg_advisory_xact_lock(2008, hashtext(pareja))`: el índice único no basta, porque la decisión
// depende de quién pidió primero (leer, decidir y escribir). Con el cerrojo, dos solicitudes
// cruzadas simultáneas acaban en una sola fila `accepted` (FR-004). El espacio 2008 no choca con el
// 2002 de la sincronización ni con el 2006 del token push.
// El acceso se decide con `resolveAccess` + `decideAccess` (una sola sentencia, el mismo camino para
// "no existe" y "sin permiso"); con acceso, se toma el cerrojo y se vuelve a resolver bajo él.
// Las salidas se construyen campo a campo (nunca `...` sobre una fila).
import { sql } from 'drizzle-orm';
import { v7 as uuidv7 } from 'uuid';
import type { DbExecutor } from '../auth/sessions.js';
import type { Database } from '../db/client.js';
import type { FriendshipStatus } from '../db/schema.js';
import {
  decideAccess,
  resolveAccess,
  type AccessResult,
  type AccessRoute,
  type AccessTarget,
  type ResolvedAccess,
} from './access.js';
import type { FriendOut, FriendsOut, OutgoingOut, SocialRelation } from './schemas.js';

type Db = Database['db'];

/** Acceso denegado: la ruta lo traduce (403, 404 uniforme, 422 self, 409 blocked_by_you). */
export type Denied = { denied: Exclude<AccessResult, 'ok'> };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const isUuid = (v: string) => UUID.test(v);

/** Cerrojo de la pareja, sin importar el orden (`hashtext` de los dos ids ordenados). */
export async function lockPair(tx: DbExecutor, a: string, b: string): Promise<void> {
  await tx.execute(sql`
    SELECT pg_advisory_xact_lock(2008, hashtext(LEAST(${a}::uuid, ${b}::uuid)::text || GREATEST(${a}::uuid, ${b}::uuid)::text))`);
}

function friendOf(r: ResolvedAccess): FriendOut {
  const t = r.target!;
  return {
    userId: t.id,
    username: t.username,
    displayName: t.displayName,
    sharesSchedule: t.socialEnabled && t.shareSchedule,
  };
}

function outgoingOf(r: ResolvedAccess): OutgoingOut {
  return { userId: r.target!.id, username: r.target!.username, sentAt: r.friendship!.createdAt.toISOString() };
}

function relationOf(r: ResolvedAccess): SocialRelation {
  if (r.facts.blockedByViewer) return 'blocked_by_you';
  switch (r.facts.friendship) {
    case 'accepted':
      return 'friend';
    case 'pending_out':
    case 'declined_out':
      return 'outgoing';
    case 'pending_in':
      return 'incoming';
    // Una solicitud suya que rechacé ya no está en mis recibidas; si le solicito, pasa a amistad (R1).
    case 'declined_in':
    case 'none':
      return 'none';
  }
}

/**
 * Resuelve y decide; con acceso, toma el cerrojo de la pareja y vuelve a resolver bajo él (lo que
 * cambió entre medias, p. ej. una solicitud cruzada ya confirmada, se ve aquí).
 */
async function resolveLocked(
  tx: DbExecutor,
  viewerId: string,
  target: AccessTarget,
  route: AccessRoute,
): Promise<Denied | { access: ResolvedAccess }> {
  const first = await resolveAccess(tx, viewerId, target);
  const d1 = decideAccess(route, first.facts);
  if (d1 !== 'ok') return { denied: d1 };
  await lockPair(tx, viewerId, first.target!.id);
  const again = await resolveAccess(tx, viewerId, { userId: first.target!.id });
  const d2 = decideAccess(route, again.facts);
  if (d2 !== 'ok') return { denied: d2 };
  return { access: again };
}

/** POST /social/lookup: nombre exacto ya normalizado. */
export async function lookupUser(
  db: Db,
  viewerId: string,
  username: string,
): Promise<Denied | { user: { username: string; displayName: string; relation: SocialRelation } }> {
  const r = await resolveAccess(db, viewerId, { username });
  const d = decideAccess('lookup', r.facts);
  if (d !== 'ok') return { denied: d };
  return { user: { username: r.target!.username, displayName: r.target!.displayName, relation: relationOf(r) } };
}

export type SendResult =
  | Denied
  | { alreadyFriends: true }
  | { result: 'sent'; outgoing: OutgoingOut }
  | { result: 'accepted'; friend: FriendOut };

/** POST /friends/requests (R1, fila "Solicitar"). */
export async function sendRequest(db: Db, viewerId: string, username: string): Promise<SendResult> {
  return db.transaction(async (tx) => {
    const res = await resolveLocked(tx, viewerId, { username }, 'request');
    if ('denied' in res) return res;
    const r = res.access;
    const targetId = r.target!.id;
    switch (r.facts.friendship) {
      case 'accepted':
        return { alreadyFriends: true } as const;
      case 'pending_out':
      case 'declined_out':
        // Sin cambios: el emisor ve "sin respuesta" con el mismo JSON (no revela el rechazo).
        return { result: 'sent', outgoing: outgoingOf(r) } as const;
      case 'pending_in':
      case 'declined_in':
        // Cruzadas, o quien rechazó cambia de idea: amistad.
        await tx.execute(sql`
          UPDATE friendships SET status = 'accepted', accepted_at = now(), updated_at = now()
          WHERE id = ${r.friendship!.id}::uuid`);
        return { result: 'accepted', friend: friendOf(r) } as const;
      case 'none': {
        const rows = (await tx.execute(sql`
          INSERT INTO friendships (id, requester_id, addressee_id, status)
          VALUES (${uuidv7()}::uuid, ${viewerId}::uuid, ${targetId}::uuid, 'pending')
          RETURNING created_at`)) as unknown as { created_at: Date | string }[];
        const created = rows[0]!.created_at;
        return {
          result: 'sent',
          outgoing: {
            userId: targetId,
            username: r.target!.username,
            sentAt: (created instanceof Date ? created : new Date(created)).toISOString(),
          },
        } as const;
      }
    }
  });
}

/** POST /friends/requests/{userId}/accept: solo su solicitud pendiente hacia mí. */
export async function acceptRequest(db: Db, viewerId: string, userId: string): Promise<Denied | { friend: FriendOut }> {
  return db.transaction(async (tx) => {
    const res = await resolveLocked(tx, viewerId, { userId }, 'accept');
    if ('denied' in res) return res;
    await tx.execute(sql`
      UPDATE friendships SET status = 'accepted', accepted_at = now(), updated_at = now()
      WHERE id = ${res.access.friendship!.id}::uuid AND status = 'pending' AND addressee_id = ${viewerId}::uuid`);
    return { friend: friendOf(res.access) };
  });
}

/** POST /friends/requests/{userId}/decline: idempotente (204 siempre); su pendiente pasa a declined. */
export async function declineRequest(db: Db, viewerId: string, userId: string): Promise<void> {
  if (!isUuid(userId) || userId.toLowerCase() === viewerId.toLowerCase()) return;
  await db.transaction(async (tx) => {
    await lockPair(tx, viewerId, userId);
    await tx.execute(sql`
      UPDATE friendships SET status = 'declined', updated_at = now()
      WHERE requester_id = ${userId}::uuid AND addressee_id = ${viewerId}::uuid AND status = 'pending'`);
  });
}

/** DELETE /friends/{userId}: borra la amistad o mi solicitud enviada (pendiente o rechazada). 204 siempre. */
export async function removeFriend(db: Db, viewerId: string, userId: string): Promise<void> {
  if (!isUuid(userId) || userId.toLowerCase() === viewerId.toLowerCase()) return;
  await db.transaction(async (tx) => {
    await lockPair(tx, viewerId, userId);
    await tx.execute(sql`
      DELETE FROM friendships
      WHERE LEAST(requester_id, addressee_id) = LEAST(${viewerId}::uuid, ${userId}::uuid)
        AND GREATEST(requester_id, addressee_id) = GREATEST(${viewerId}::uuid, ${userId}::uuid)
        AND (status = 'accepted' OR requester_id = ${viewerId}::uuid)`);
  });
}

interface ListRow {
  other_id: string;
  username: string;
  display_name: string;
  social_enabled: boolean;
  share_schedule: boolean;
  status: FriendshipStatus;
  mine: boolean;
  created_at: Date | string;
  blocked: boolean;
}

const iso = (v: Date | string) => (v instanceof Date ? v : new Date(v)).toISOString();

/**
 * GET /friends: mi información, también con lo social apagado.
 * - friends: amistades aceptadas con el otro con lo social encendido (y sin bloqueos);
 * - incoming: solicitudes pendientes hacia mí de alguien con lo social encendido (y sin bloqueos);
 * - outgoing: mis solicitudes pendientes o rechazadas, indistinguibles (FR-003).
 */
export async function listFriends(db: Db, viewerId: string): Promise<FriendsOut> {
  const rows = (await db.execute(sql`
    SELECT u.id AS other_id, u.username::text AS username, u.display_name, u.social_enabled, u.share_schedule,
           f.status, (f.requester_id = ${viewerId}::uuid) AS mine, f.created_at,
           EXISTS (SELECT 1 FROM user_blocks b
                   WHERE (b.blocker_id = u.id AND b.blocked_id = ${viewerId}::uuid)
                      OR (b.blocker_id = ${viewerId}::uuid AND b.blocked_id = u.id)) AS blocked
    FROM friendships f
    JOIN users u ON u.id = CASE WHEN f.requester_id = ${viewerId}::uuid THEN f.addressee_id ELSE f.requester_id END
    WHERE f.requester_id = ${viewerId}::uuid OR f.addressee_id = ${viewerId}::uuid
    ORDER BY u.username, u.id`)) as unknown as ListRow[];
  const out: FriendsOut = { friends: [], incoming: [], outgoing: [] };
  for (const r of rows) {
    if (r.status === 'accepted') {
      if (r.social_enabled && !r.blocked) {
        out.friends.push({
          userId: r.other_id,
          username: r.username,
          displayName: r.display_name,
          sharesSchedule: r.social_enabled && r.share_schedule,
        });
      }
    } else if (r.mine) {
      out.outgoing.push({ userId: r.other_id, username: r.username, sentAt: iso(r.created_at) });
    } else if (r.status === 'pending' && r.social_enabled && !r.blocked) {
      out.incoming.push({
        userId: r.other_id,
        username: r.username,
        displayName: r.display_name,
        sentAt: iso(r.created_at),
      });
    }
  }
  return out;
}

// ---------------------------------------------------------------------------------------------
// Bloqueos (contracts/api.md §4; research R1, filas "Bloquear"). Unilaterales y silenciosos: para el
// bloqueado, el bloqueador deja de existir (búsqueda, solicitud, invitación, cuadrante, desglose y
// ranking, vía `decideAccess`). Solo se puede bloquear a quien tiene una fila de `friendships` con
// quien llama (amigo o solicitud en cualquier sentido): con otro id no se hace nada (204), así no
// sirve para sondear ni para leer el nombre de cualquiera en GET /blocks.

interface PairRow {
  id: string;
  requester_id: string;
  status: FriendshipStatus;
}

/** POST /blocks: 204 siempre. */
export async function blockUser(db: Db, viewerId: string, userId: string): Promise<void> {
  if (!isUuid(userId) || userId.toLowerCase() === viewerId.toLowerCase()) return;
  await db.transaction(async (tx) => {
    await lockPair(tx, viewerId, userId);
    const rows = (await tx.execute(sql`
      SELECT id, requester_id, status FROM friendships
      WHERE LEAST(requester_id, addressee_id) = LEAST(${viewerId}::uuid, ${userId}::uuid)
        AND GREATEST(requester_id, addressee_id) = GREATEST(${viewerId}::uuid, ${userId}::uuid)`)) as unknown as PairRow[];
    const row = rows[0];
    if (!row) return;
    if (row.status === 'accepted' || row.requester_id === viewerId) {
      // Amistad o mi solicitud: desaparece (para el otro es como si le eliminara).
      await tx.execute(sql`DELETE FROM friendships WHERE id = ${row.id}::uuid`);
    } else if (row.status === 'pending') {
      // Su solicitud hacia mí: pasa a rechazada; el bloqueado sigue viendo "sin respuesta".
      await tx.execute(sql`UPDATE friendships SET status = 'declined', updated_at = now() WHERE id = ${row.id}::uuid`);
    }
    await tx.execute(sql`
      INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${viewerId}::uuid, ${userId}::uuid)
      ON CONFLICT DO NOTHING`);
  });
}

/** DELETE /blocks/{userId}: 204 siempre. No restaura ninguna amistad ni solicitud. */
export async function unblockUser(db: Db, viewerId: string, userId: string): Promise<void> {
  if (!isUuid(userId)) return;
  await db.execute(sql`DELETE FROM user_blocks WHERE blocker_id = ${viewerId}::uuid AND blocked_id = ${userId}::uuid`);
}

/** GET /blocks: solo id y nombre de usuario de los que he bloqueado. */
export async function listBlocks(db: Db, viewerId: string): Promise<{ blocked: { userId: string; username: string }[] }> {
  const rows = (await db.execute(sql`
    SELECT u.id, u.username::text AS username
    FROM user_blocks b JOIN users u ON u.id = b.blocked_id
    WHERE b.blocker_id = ${viewerId}::uuid
    ORDER BY u.username, u.id`)) as unknown as { id: string; username: string }[];
  return { blocked: rows.map((r) => ({ userId: r.id, username: r.username })) };
}
