// Casos sin acceso a una publicación montados en la base (spec 009, T010 y T011; research R6). Cada uno
// parte de una publicación visible de `author` para `viewer` (amigos aceptados, grupo visible) y la deja
// fuera de su alcance; devuelve el `postId` que hay que pedir. Todos deben dar el 404 uniforme.
import { randomUUID } from 'node:crypto';
import type { Database } from '../../src/db/client.js';
import type { SeededPost } from './post-support.js';

type Sql = Database['client'];

export interface NoAccessContext {
  sql: Sql;
  viewer: string;
  author: string;
  post: SeededPost;
}

export interface NoAccessCase {
  name: string;
  setup: (x: NoAccessContext) => Promise<string>;
}

export const noAccessCases: NoAccessCase[] = [
  { name: 'no existe', setup: async () => randomUUID() },
  { name: 'id mal formado', setup: async () => 'no-es-un-uuid' },
  { name: 'id del completado en lugar del postId', setup: async ({ post }) => post.completionId },
  {
    name: 'retirada',
    setup: async ({ sql, post }) => {
      await sql`UPDATE task_completions SET published_at = NULL, post_id = NULL WHERE id = ${post.completionId}`;
      return post.postId;
    },
  },
  {
    name: 'de un completado desmarcado',
    setup: async ({ sql, post }) => {
      await sql`UPDATE task_completions SET deleted_at = now() WHERE id = ${post.completionId}`;
      return post.postId;
    },
  },
  {
    name: 'tarea borrada',
    setup: async ({ sql, post }) => {
      await sql`UPDATE tasks SET deleted_at = now() WHERE id = ${post.taskId}`;
      return post.postId;
    },
  },
  {
    name: 'grupo no visible',
    setup: async ({ sql, post }) => {
      await sql`UPDATE task_groups SET is_visible_to_friends = false WHERE id = ${post.groupId}`;
      return post.postId;
    },
  },
  {
    name: 'grupo borrado',
    setup: async ({ sql, post }) => {
      await sql`UPDATE task_groups SET deleted_at = now() WHERE id = ${post.groupId}`;
      return post.postId;
    },
  },
  {
    name: 'tarea sin grupo',
    setup: async ({ sql, post }) => {
      await sql`UPDATE tasks SET group_id = NULL WHERE id = ${post.taskId}`;
      return post.postId;
    },
  },
  {
    name: 'sin amistad',
    setup: async ({ sql, viewer, author, post }) => {
      await sql`DELETE FROM friendships WHERE (requester_id = ${viewer} AND addressee_id = ${author}) OR (requester_id = ${author} AND addressee_id = ${viewer})`;
      return post.postId;
    },
  },
  {
    name: 'solicitud pendiente',
    setup: async ({ sql, viewer, author, post }) => {
      await sql`UPDATE friendships SET status = 'pending', accepted_at = NULL
                WHERE (requester_id = ${viewer} AND addressee_id = ${author}) OR (requester_id = ${author} AND addressee_id = ${viewer})`;
      return post.postId;
    },
  },
  {
    name: 'autor con lo social apagado',
    setup: async ({ sql, author, post }) => {
      await sql`UPDATE users SET social_enabled = false WHERE id = ${author}`;
      return post.postId;
    },
  },
  {
    name: 'el autor me bloqueó',
    setup: async ({ sql, viewer, author, post }) => {
      await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${author}, ${viewer})`;
      return post.postId;
    },
  },
  {
    name: 'lo bloqueé yo',
    setup: async ({ sql, viewer, author, post }) => {
      await sql`INSERT INTO user_blocks (blocker_id, blocked_id) VALUES (${viewer}, ${author})`;
      return post.postId;
    },
  },
  {
    name: 'oculta por mí',
    setup: async ({ sql, viewer, post }) => {
      await sql`INSERT INTO hidden_posts (user_id, post_id) VALUES (${viewer}, ${post.postId})`;
      return post.postId;
    },
  },
];
