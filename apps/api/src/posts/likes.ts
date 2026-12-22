// Me gusta y ocultar (spec 009, contracts/api.md §4; research R8). Todo pasa antes por el acceso a la
// publicación (`resolveAccess` con destino `{ postId }`, una sola sentencia): sin acceso, la ruta da el 404
// uniforme. Me gusta idempotente (`INSERT … ON CONFLICT DO NOTHING` y `DELETE`); el conteo que se devuelve
// usa la regla de `comentarios` (lo que quien mira podría ver).
import { sql } from 'drizzle-orm';
import type { Database } from '../db/client.js';
import { decideAccess, resolveAccess, type AccessResult } from '../social/access.js';
import { unlessPostGone } from './post-gone.js';
import { actorVisible } from './timeline.js';

type Db = Database['db'];

export interface LikeState {
  liked: boolean;
  likeCount: number;
}

export type LikeResult = { denied: Exclude<AccessResult, 'ok'> } | { state: LikeState };

/** Una retirada entre el acceso y el INSERT → 404 uniforme (T027, `unlessPostGone`). */
export async function setLike(db: Db, viewer: string, postId: string, liked: boolean): Promise<LikeResult> {
  return unlessPostGone(() => db.transaction(async (tx): Promise<LikeResult> => {
    const access = await resolveAccess(tx, viewer, { postId });
    const decision = decideAccess('post', access.facts);
    if (decision !== 'ok') return { denied: decision };
    const author = access.target!.id;
    if (liked) {
      await tx.execute(sql`INSERT INTO post_likes (post_id, user_id) VALUES (${postId}::uuid, ${viewer}::uuid) ON CONFLICT DO NOTHING`);
    } else {
      await tx.execute(sql`DELETE FROM post_likes WHERE post_id = ${postId}::uuid AND user_id = ${viewer}::uuid`);
    }
    const [row] = (await tx.execute(sql`
      SELECT count(*)::int AS n FROM post_likes l
      WHERE l.post_id = ${postId}::uuid AND ${actorVisible(sql`l.user_id`, viewer, sql`${author}::uuid`)}`)) as unknown as Array<{ n: number }>;
    return { state: { liked, likeCount: row!.n } };
  }));
}

/**
 * Ocultar una publicación para quien llama. Idempotente: ocultar otra vez la que ya oculté es 204, así que
 * aquí no cuenta `hiddenByViewer` (el resto del acceso, sí). La propia no se puede ocultar: 404 uniforme.
 */
export async function hidePost(db: Db, viewer: string, postId: string): Promise<{ denied: Exclude<AccessResult, 'ok'> } | { ok: true }> {
  return unlessPostGone(() => db.transaction(async (tx): Promise<{ denied: Exclude<AccessResult, 'ok'> } | { ok: true }> => {
    const access = await resolveAccess(tx, viewer, { postId });
    const post = access.facts.post && { ...access.facts.post, hiddenByViewer: false };
    const decision = decideAccess('post', { ...access.facts, post });
    if (decision !== 'ok') return { denied: decision };
    if (access.facts.isSelf) return { denied: 'not_found' as const };
    await tx.execute(sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${viewer}::uuid, ${postId}::uuid) ON CONFLICT DO NOTHING`);
    return { ok: true as const };
  }));
}
