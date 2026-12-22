-- Spec 009, timeline, me gusta, comentarios y fotos (data-model.md, "Servidor: migración 0008_timeline";
-- research R0, R1, R5 y R8). Generada con `pnpm db:generate --name timeline` y ajustada a mano, como la
-- 0004, la 0006 y la 0007, para seguir el orden de data-model.md (drizzle-kit añadía las FK hacia
-- task_completions(post_id) antes que su UNIQUE, que es lo que esas FK necesitan):
-- 1. photo_objects: registro de cada objeto subido al almacenamiento (va primero: photo_key lo
--    referencia). owner_id pasa a NULL al borrar la cuenta, para que la recolección borre el objeto.
-- 2. task_completions: comment, published_at, post_id y photo_key, nulas y SIN valor por defecto:
--    ADD COLUMN sin DEFAULT no reescribe filas ni dispara sync_touch(), así que ningún completado
--    cambia de version, server_seq ni updated_at (test/db/timeline-schema.test.ts). La app vuelve a
--    bajarlo todo por kSyncSchemaVersion (R2). Restricciones (UNIQUE de post_id, FK RESTRICT de
--    photo_key, comentario de 1 a 200, publicación coherente, un borrado sin nada social) e índices
--    del timeline (DESC NULLS FIRST, el orden de ORDER BY ... DESC) y de la recolección.
--    Disparador trg_task_completions_social (BEFORE UPDATE; por orden alfabético va antes que
--    trg_task_completions_sync), función task_completions_social_guard():
--    - desmarcar (deleted_at no nulo) vacía published_at, post_id, comment y photo_key (FR-005);
--    - si post_id cambia o pasa a NULL (retirar, desmarcar, volver a publicar), borra los me gusta,
--      comentarios y ocultaciones de la publicación anterior (FR-003, FR-016).
--    Así ningún camino (push, rutas, purga, SQL a mano) deja nada colgado de una publicación retirada.
--    Las filas hijas se borran antes de que cambie la clave referenciada: las FK de 3-5 (NO ACTION en
--    UPDATE) se comprueban al final de la sentencia y se cumplen.
-- 3-5. post_likes, post_comments y hidden_posts (no sincronizables), con FK en cascada a la
--    publicación (task_completions.post_id) y a users.
-- Sin extensiones: gen_random_uuid() (lo usará el servidor al publicar) es del núcleo desde la 13.
-- drizzle aplica todas las migraciones pendientes en una sola transacción: si algo falla, la base
-- queda como estaba (test "atómica" de timeline-schema.test.ts).

-- 1. photo_objects
CREATE TABLE "photo_objects" (
	"key" text PRIMARY KEY NOT NULL,
	"owner_id" uuid,
	"byte_size" integer NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"linked_at" timestamp with time zone,
	"upload_failed" boolean DEFAULT false NOT NULL,
	CONSTRAINT "photo_objects_key_chk" CHECK (key ~ '^p/[A-Za-z0-9_-]{22}\.webp$'),
	CONSTRAINT "photo_objects_size_chk" CHECK (byte_size BETWEEN 1 AND 300000)
);
--> statement-breakpoint
ALTER TABLE "photo_objects" ADD CONSTRAINT "photo_objects_owner_fkey" FOREIGN KEY ("owner_id") REFERENCES "public"."users"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "idx_photo_objects_owner_created" ON "photo_objects" USING btree ("owner_id","created_at");--> statement-breakpoint
CREATE INDEX "idx_photo_objects_created" ON "photo_objects" USING btree ("created_at");--> statement-breakpoint

-- 2. task_completions
ALTER TABLE "task_completions" ADD COLUMN "comment" text;--> statement-breakpoint
ALTER TABLE "task_completions" ADD COLUMN "published_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "task_completions" ADD COLUMN "post_id" uuid;--> statement-breakpoint
ALTER TABLE "task_completions" ADD COLUMN "photo_key" text;--> statement-breakpoint
ALTER TABLE "task_completions" ADD CONSTRAINT "task_completions_post_id_key" UNIQUE("post_id");--> statement-breakpoint
ALTER TABLE "task_completions" ADD CONSTRAINT "task_completions_photo_fkey" FOREIGN KEY ("photo_key") REFERENCES "public"."photo_objects"("key") ON DELETE restrict ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "task_completions" ADD CONSTRAINT "task_completions_comment_chk" CHECK (comment IS NULL OR (char_length(comment) BETWEEN 1 AND 200 AND comment = btrim(comment)));--> statement-breakpoint
ALTER TABLE "task_completions" ADD CONSTRAINT "task_completions_post_chk" CHECK ((published_at IS NULL) = (post_id IS NULL));--> statement-breakpoint
ALTER TABLE "task_completions" ADD CONSTRAINT "task_completions_tombstone_social_chk" CHECK (deleted_at IS NULL OR (published_at IS NULL AND post_id IS NULL AND comment IS NULL AND photo_key IS NULL));--> statement-breakpoint
CREATE INDEX "idx_task_completions_published" ON "task_completions" USING btree ("user_id","published_at" DESC NULLS FIRST,"post_id" DESC NULLS FIRST) WHERE published_at IS NOT NULL;--> statement-breakpoint
CREATE INDEX "idx_task_completions_photo" ON "task_completions" USING btree ("photo_key") WHERE photo_key IS NOT NULL;--> statement-breakpoint
CREATE FUNCTION task_completions_social_guard() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  -- Desmarcar: nada social en un completado borrado (FR-005).
  IF NEW.deleted_at IS NOT NULL THEN
    NEW.published_at := NULL;
    NEW.post_id := NULL;
    NEW.comment := NULL;
    NEW.photo_key := NULL;
  END IF;
  -- Retirar, desmarcar o volver a publicar: lo de la publicación anterior desaparece (FR-003, FR-016).
  IF OLD.post_id IS NOT NULL AND NEW.post_id IS DISTINCT FROM OLD.post_id THEN
    DELETE FROM post_likes WHERE post_id = OLD.post_id;
    DELETE FROM post_comments WHERE post_id = OLD.post_id;
    DELETE FROM hidden_posts WHERE post_id = OLD.post_id;
  END IF;
  RETURN NEW;
END $$;
--> statement-breakpoint
CREATE TRIGGER trg_task_completions_social
  BEFORE UPDATE ON task_completions
  FOR EACH ROW EXECUTE FUNCTION task_completions_social_guard();
--> statement-breakpoint

-- 3. post_likes
CREATE TABLE "post_likes" (
	"post_id" uuid NOT NULL,
	"user_id" uuid NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "post_likes_pkey" PRIMARY KEY("post_id","user_id")
);
--> statement-breakpoint
ALTER TABLE "post_likes" ADD CONSTRAINT "post_likes_post_fkey" FOREIGN KEY ("post_id") REFERENCES "public"."task_completions"("post_id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "post_likes" ADD CONSTRAINT "post_likes_user_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "idx_post_likes_user" ON "post_likes" USING btree ("user_id");--> statement-breakpoint

-- 4. post_comments
CREATE TABLE "post_comments" (
	"id" uuid PRIMARY KEY NOT NULL,
	"post_id" uuid NOT NULL,
	"user_id" uuid NOT NULL,
	"body" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "post_comments_body_chk" CHECK (char_length(body) BETWEEN 1 AND 500 AND body = btrim(body))
);
--> statement-breakpoint
ALTER TABLE "post_comments" ADD CONSTRAINT "post_comments_post_fkey" FOREIGN KEY ("post_id") REFERENCES "public"."task_completions"("post_id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "post_comments" ADD CONSTRAINT "post_comments_user_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "idx_post_comments_post" ON "post_comments" USING btree ("post_id","created_at","id");--> statement-breakpoint
CREATE INDEX "idx_post_comments_user" ON "post_comments" USING btree ("user_id");--> statement-breakpoint

-- 5. hidden_posts
CREATE TABLE "hidden_posts" (
	"user_id" uuid NOT NULL,
	"post_id" uuid NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "hidden_posts_pkey" PRIMARY KEY("user_id","post_id")
);
--> statement-breakpoint
ALTER TABLE "hidden_posts" ADD CONSTRAINT "hidden_posts_user_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "hidden_posts" ADD CONSTRAINT "hidden_posts_post_fkey" FOREIGN KEY ("post_id") REFERENCES "public"."task_completions"("post_id") ON DELETE cascade ON UPDATE no action;
