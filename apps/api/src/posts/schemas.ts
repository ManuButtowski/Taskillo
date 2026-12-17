// Tipos de salida de las publicaciones (spec 009, contracts/api.md §3 y §4; data-model.md "Servidor: tipos
// de salida"). Tipos PROPIOS, `.strict()` en todos los niveles (respondStrict los valida antes de enviar: un
// campo de más es un 500, nunca una fuga), construidos campo a campo, nunca con `...` sobre una fila.
// Nunca llevan: id del completado, de la tarea ni del grupo; notas; zona; correo; copa; la clave de la foto
// fuera de su URL firmada.
import { z } from '@hono/zod-openapi';

const isoDateTime = z.string().openapi({ format: 'date-time' });
const uuid = z.string().openapi({ format: 'uuid' });

export const PhotoUrl = z
  .strictObject({
    url: z.string().openapi({ format: 'uri', description: 'URL de lectura firmada; sirve la foto hasta expiresAt.' }),
    expiresAt: isoDateTime,
  })
  .openapi('PhotoUrl');
export type PhotoUrlOut = z.infer<typeof PhotoUrl>;

export const PostAuthor = z
  .strictObject({ userId: uuid, username: z.string(), displayName: z.string() })
  .openapi('PostAuthor');

export const TimelinePost = z
  .strictObject({
    postId: uuid,
    author: PostAuthor,
    taskTitle: z.string(),
    groupName: z.string().nullable().openapi({
      description: 'Nombre del grupo. Solo es null en mi propia publicación cuya tarea ya no tiene grupo.',
    }),
    colorHex: z.string().nullable().openapi({ description: 'Color del grupo (#RRGGBB); null como groupName.' }),
    completedAt: isoDateTime,
    completedOn: z.string().openapi({ format: 'date', description: 'Día de copas del autor (cup_date).' }),
    publishedAt: isoDateTime,
    comment: z.string().nullable(),
    photo: PhotoUrl.nullable(),
    likeCount: z.number().int().min(0),
    likedByMe: z.boolean(),
    commentCount: z.number().int().min(0),
    isMine: z.boolean(),
  })
  .openapi('TimelinePost');
export type TimelinePostOut = z.infer<typeof TimelinePost>;

export const TimelineResponse = z
  .strictObject({ items: z.array(TimelinePost), nextCursor: z.string().nullable() })
  .openapi('TimelineResponse');

export const PostResponse = z.strictObject({ post: TimelinePost }).openapi('PostResponse');

/** Cursor opaco del timeline (base64url de `{t: publishedAt en ms, p: postId}`). */
export const TimelineQuery = z.object({
  cursor: z.string().max(200).optional().openapi({ description: 'nextCursor de la página anterior (opaco).' }),
  limit: z.coerce.number().int().min(1).max(50).default(20),
});
