// Invitaciones por enlace (spec 008, contracts/api.md §5; research R7).
// - Token de 32 bytes aleatorios en base64url (43 caracteres); se guarda solo su SHA-256 en hex y se
//   muestra una vez, al crearla. La URL lo lleva en el FRAGMENTO (`/invitacion#<token>`): el
//   navegador no lo envía, así que no acaba en logs, Referer ni cachés. Vista previa y aceptación
//   lo reciben en el cuerpo (nunca en la ruta).
// - Uso único, caduca a los 7 días, revocable, como mucho 5 activas por usuario (supuesto de Manuel).
// - Aceptar crea la amistad `accepted` directamente (o convierte la solicitud que hubiera); si ya
//   eran amigos, no se gasta.
// - Inexistente, caducada, revocada, usada, invitador con lo social apagado o bloqueo del invitador:
//   el 404 uniforme (resolveAccess con el hash: la misma sentencia que un token que no existe).
import { createHash, randomBytes } from 'node:crypto';
import { sql } from 'drizzle-orm';
import { v7 as uuidv7 } from 'uuid';
import type { Database } from '../db/client.js';
import { decideAccess, resolveAccess, type ResolvedAccess } from './access.js';
import { isUuid, lockPair, type Denied } from './friendships.js';
import type { FriendOut, SocialRelation } from './schemas.js';

type Db = Database['db'];

export const MAX_ACTIVE_INVITES = 5;
export const INVITE_TTL_DAYS = 7;
// Literal y no parámetro: coincide con INVITE_TTL_DAYS.
const EXPIRES_AT = sql`now() + interval '7 days'`;

export const hashInviteToken = (token: string) => createHash('sha256').update(token).digest('hex');

const iso = (v: Date | string) => (v instanceof Date ? v : new Date(v)).toISOString();

export type CreateResult =
  | Denied
  | { tooMany: true }
  | { invite: { id: string; token: string; expiresAt: string } };

/** POST /invites. El máximo de activas se comprueba con el cerrojo del usuario (espacio 2009). */
export async function createInvite(db: Db, viewerId: string): Promise<CreateResult> {
  return db.transaction(async (tx) => {
    await tx.execute(sql`SELECT pg_advisory_xact_lock(2009, hashtext(${viewerId}::text))`);
    const [me] = (await tx.execute(sql`
      SELECT u.social_enabled,
             (SELECT count(*)::int FROM friend_invites i
              WHERE i.inviter_id = u.id AND i.revoked_at IS NULL AND i.used_at IS NULL AND i.expires_at > now()) AS active
      FROM users u WHERE u.id = ${viewerId}::uuid`)) as unknown as { social_enabled: boolean; active: number }[];
    if (!me?.social_enabled) return { denied: 'social_disabled' } as const;
    if (me.active >= MAX_ACTIVE_INVITES) return { tooMany: true } as const;
    const token = randomBytes(32).toString('base64url');
    const id = uuidv7();
    const [row] = (await tx.execute(sql`
      INSERT INTO friend_invites (id, inviter_id, token_hash, expires_at)
      VALUES (${id}::uuid, ${viewerId}::uuid, ${hashInviteToken(token)}, ${EXPIRES_AT})
      RETURNING expires_at`)) as unknown as { expires_at: Date | string }[];
    return { invite: { id, token, expiresAt: iso(row!.expires_at) } };
  });
}

/** GET /invites: solo las activas, sin token. */
export async function listInvites(db: Db, viewerId: string) {
  const rows = (await db.execute(sql`
    SELECT id, created_at, expires_at FROM friend_invites
    WHERE inviter_id = ${viewerId}::uuid AND revoked_at IS NULL AND used_at IS NULL AND expires_at > now()
    ORDER BY created_at, id`)) as unknown as { id: string; created_at: Date | string; expires_at: Date | string }[];
  return { invites: rows.map((r) => ({ id: r.id, createdAt: iso(r.created_at), expiresAt: iso(r.expires_at) })) };
}

/** DELETE /invites/{inviteId}: 204 siempre; solo actúa sobre las propias sin usar. */
export async function revokeInvite(db: Db, viewerId: string, inviteId: string): Promise<void> {
  if (!isUuid(inviteId)) return;
  await db.execute(sql`
    UPDATE friend_invites SET revoked_at = now()
    WHERE id = ${inviteId}::uuid AND inviter_id = ${viewerId}::uuid AND revoked_at IS NULL AND used_at IS NULL`);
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
    default:
      return 'none';
  }
}

/** POST /invites/preview: quién invita y qué relación tenemos. No gasta el enlace. */
export async function previewInvite(
  db: Db,
  viewerId: string,
  token: string,
): Promise<Denied | { inviter: { username: string; displayName: string }; relation: SocialRelation }> {
  const r = await resolveAccess(db, viewerId, { inviteTokenHash: hashInviteToken(token) });
  const d = decideAccess('invite', r.facts);
  // Un enlace de alguien a quien bloqueé se puede ver (yo ya lo sé); aceptarlo da 409.
  if (d !== 'ok' && d !== 'blocked_by_you') return { denied: d };
  return {
    inviter: { username: r.target!.username, displayName: r.target!.displayName },
    relation: relationOf(r),
  };
}

/** POST /invites/accept. */
export async function acceptInvite(db: Db, viewerId: string, token: string): Promise<Denied | { friend: FriendOut }> {
  const target = { inviteTokenHash: hashInviteToken(token) };
  return db.transaction(async (tx) => {
    const first = await resolveAccess(tx, viewerId, target);
    const d1 = decideAccess('invite', first.facts);
    if (d1 !== 'ok') return { denied: d1 };
    await lockPair(tx, viewerId, first.target!.id);
    const r = await resolveAccess(tx, viewerId, target);
    const d2 = decideAccess('invite', r.facts);
    if (d2 !== 'ok') return { denied: d2 };
    const t = r.target!;
    const friend: FriendOut = {
      userId: t.id,
      username: t.username,
      displayName: t.displayName,
      sharesSchedule: t.socialEnabled && t.shareSchedule,
    };
    // Ya amigos: no se gasta.
    if (r.facts.friendship === 'accepted') return { friend };
    // Gastar el enlace primero: con dos aceptaciones simultáneas de personas distintas, la segunda
    // espera el cerrojo de la fila y, al releer la condición, ya no la cumple.
    const used = (await tx.execute(sql`
      UPDATE friend_invites SET used_at = now(), used_by = ${viewerId}::uuid
      WHERE id = ${r.inviteId}::uuid AND revoked_at IS NULL AND used_at IS NULL AND expires_at > now()
      RETURNING id`)) as unknown as { id: string }[];
    if (used.length === 0) return { denied: 'not_found' } as const;
    if (r.friendship) {
      await tx.execute(sql`
        UPDATE friendships SET status = 'accepted', accepted_at = now(), updated_at = now()
        WHERE id = ${r.friendship.id}::uuid`);
    } else {
      await tx.execute(sql`
        INSERT INTO friendships (id, requester_id, addressee_id, status, accepted_at)
        VALUES (${uuidv7()}::uuid, ${t.id}::uuid, ${viewerId}::uuid, 'accepted', now())`);
    }
    return { friend };
  });
}
