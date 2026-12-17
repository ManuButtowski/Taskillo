// Publicación retirada entre el acceso y la escritura (T027; QA bloque 3, hallazgo 2; research R8;
// decisiones.md 2026-12-18). Dar me gusta, comentar u ocultar comprueban el acceso y después escriben; si la
// publicación se retira justo en medio, la FK de la fila nueva hacia task_completions(post_id) falla
// (23503). Quien pedía tenía acceso un instante antes y ya no: la respuesta correcta es el 404 uniforme, que
// no filtra nada. Solo se traducen esas tres FK; cualquier otro error sigue subiendo (500).
const POST_FKEYS = new Set(['post_likes_post_fkey', 'post_comments_post_fkey', 'hidden_posts_post_fkey']);

/** ¿El error (o alguna de sus causas) es la violación de la FK de la publicación? */
export function isPostGone(err: unknown): boolean {
  for (let e: unknown = err; e; e = (e as { cause?: unknown }).cause) {
    const { code, constraint_name: constraint } = e as { code?: unknown; constraint_name?: unknown };
    if (code === '23503' && typeof constraint === 'string' && POST_FKEYS.has(constraint)) return true;
  }
  return false;
}

/** Ejecuta `write` y responde `{ denied: 'not_found' }` si la publicación desapareció en medio. */
export async function unlessPostGone<T>(write: () => Promise<T>): Promise<T | { denied: 'not_found' }> {
  try {
    return await write();
  } catch (err) {
    if (isPostGone(err)) return { denied: 'not_found' };
    throw err;
  }
}
