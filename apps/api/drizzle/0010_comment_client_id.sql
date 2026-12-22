-- Spec 009, corrección del bloque 3 (T026; data-model.md "Servidor: migración 0010_comment_client_id";
-- research R8; decisiones.md 2026-12-18; QA bloque 3, hallazgo 1). Generada con
-- `pnpm db:generate --name comment_client_id` y ajustada a mano (cabecera, relleno y orden). La 0008 y la
-- 0009 no se tocan.
--
-- El fallo: post_comments.id era el UUID que elegía el cliente y era único en toda la tabla. Con un id ya
-- usado, el alta respondía 409 id_conflict, así que cualquiera podía saber si un comentario (y con él su
-- publicación) seguía existiendo en una publicación a la que ya no tenía acceso. La corrección:
-- 1. client_id: la clave de idempotencia del cliente, con ámbito (post_id, user_id, client_id). El único
--    conflicto posible es con un comentario propio en la misma publicación, que quien llama ya ve.
-- 2. id (el commentId público) lo genera el servidor: gen_random_uuid(), del núcleo de PostgreSQL 13+.
-- 3. Relleno: los comentarios que ya hay conservan su idempotencia con client_id = id.
-- Todo corre en la transacción del migrador.
ALTER TABLE "post_comments" ADD COLUMN "client_id" uuid;--> statement-breakpoint
UPDATE "post_comments" SET "client_id" = "id";--> statement-breakpoint
ALTER TABLE "post_comments" ALTER COLUMN "client_id" SET NOT NULL;--> statement-breakpoint
ALTER TABLE "post_comments" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();--> statement-breakpoint
ALTER TABLE "post_comments" ADD CONSTRAINT "post_comments_client_key" UNIQUE("post_id","user_id","client_id");
