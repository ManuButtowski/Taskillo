// Tipos de salida de las publicaciones (spec 009, contracts/api.md §3 y §4; data-model.md "Servidor: tipos
// de salida"). Tipos PROPIOS, `.strict()` en todos los niveles (respondStrict los valida antes de enviar: un
// campo de más es un 500, nunca una fuga), construidos campo a campo, nunca con `...` sobre una fila.
// Nunca llevan: id del completado, de la tarea ni del grupo; notas; zona; correo; copa; la clave de la foto
// fuera de su URL firmada.
import { z } from '@hono/zod-openapi';

const isoDateTime = z.string().openapi({ format: 'date-time' });
const uuid = z.string().openapi({ format: 'uuid' });

const photoUrlShape = {
  url: z.string().openapi({ format: 'uri', description: 'URL de lectura firmada; sirve la foto hasta expiresAt.' }),
  expiresAt: isoDateTime,
};

export const PhotoUrl = z.strictObject(photoUrlShape).openapi('PhotoUrl');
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
      description: 'Nombre del grupo vivo. Solo es null en mi propia publicación cuya tarea ya no tiene un grupo vivo (sin grupo o con el grupo borrado).',
    }),
    colorHex: z.string().nullable().openapi({ description: 'Color del grupo (#RRGGBB); null como groupName.' }),
    completedAt: isoDateTime,
    completedOn: z.string().openapi({ format: 'date', description: 'Día de copas del autor (cup_date).' }),
    publishedAt: isoDateTime,
    comment: z.string().nullable(),
    // En línea y no como referencia a PhotoUrl: con `allOf` + null el generador de Dart lo leía como
    // obligatorio y no nulo (bloque 4, T016). Mismo JSON en el cable.
    photo: z.strictObject(photoUrlShape).nullable().openapi({ description: 'Foto (URL firmada); null sin foto o con las fotos desactivadas.' }),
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

export const LikeState = z
  .strictObject({ liked: z.boolean(), likeCount: z.number().int().min(0) })
  .openapi('LikeState', { description: 'Mi me gusta y el número que puedo ver (nunca quién).' });

export const PostCommentAuthor = z
  .strictObject({ username: z.string(), displayName: z.string(), isMe: z.boolean() })
  .openapi('PostCommentAuthor');

export const PostComment = z
  .strictObject({
    commentId: uuid.openapi({ description: 'Id del servidor (distinto del clientId con que se creó).' }),
    author: PostCommentAuthor,
    body: z.string().openapi({ description: 'Texto plano tal cual (también con < y saltos de línea).' }),
    createdAt: isoDateTime,
    canDelete: z.boolean().openapi({ description: 'Soy el autor del comentario o el dueño de la publicación.' }),
  })
  .openapi('PostComment');
export type PostCommentOut = z.infer<typeof PostComment>;

export const CommentsResponse = z
  .strictObject({ items: z.array(PostComment), nextCursor: z.string().nullable() })
  .openapi('CommentsResponse');

export const CommentResponse = z.strictObject({ comment: PostComment }).openapi('CommentResponse');

export const CommentRequest = z
  .object({
    clientId: uuid.regex(/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i).openapi({
      description:
        'Clave de idempotencia del cliente (UUIDv7, una por borrador). Con el mismo clientId en la misma publicación devuelve el comentario que ya hay; en otra publicación o de otra persona no choca. Nunca sale en una respuesta.',
    }),
    body: z.string().max(4000).openapi({
      description: 'Texto plano de 1 a 500 caracteres tras recortar, sin caracteres de control salvo el salto de línea ni controles bidireccionales U+202A-U+202E y U+2066-U+2069; un texto sin ningún carácter visible cuenta como vacío. Casos en packages/contrato/casos/textos.json.',
    }),
  })
  .strict()
  .openapi('CommentRequest');

export const CommentsQuery = z.object({
  cursor: z.string().max(200).optional().openapi({ description: 'nextCursor de la página anterior (opaco).' }),
  limit: z.coerce.number().int().min(1).max(50).default(50),
});
