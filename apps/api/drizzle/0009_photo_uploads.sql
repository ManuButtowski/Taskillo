-- Spec 009, corrección de la cuota de fotos (T025; data-model.md, "Servidor: migración 0009_photo_uploads";
-- research R5 "Cuotas"; decisiones.md 2026-12-17). Generada con `pnpm db:generate --name photo_uploads` y
-- ajustada a mano (cabecera y relleno). La 0008 no se toca.
--
-- El fallo: la cuota de 20 fotos en 24 h se contaba en photo_objects, y la recolección borra esas filas
-- en cuanto una foto queda sin referencia. Subir, quitar y recolectar en bucle dejaba la cuenta en 1 y
-- permitía subidas sin límite al almacenamiento. La corrección:
-- 1. photo_uploads: una fila por cada subida que llega a intentarse contra el almacenamiento (acabe
--    bien, falle o se quede sin enlazar). No guarda la clave de la foto; la recolección no la toca salvo
--    para purgar lo de más de 24 h. Borrar la cuenta borra sus filas (cascada).
-- 2. idx_photo_objects_owner_created ya no lo usa nadie: se quita.
-- 3. Relleno: las subidas con dueño de las últimas 24 h que aún estén en photo_objects (también las
--    fallidas), para que una base con subidas recientes no regale cuota al migrar. Solo INSERT en la tabla
--    nueva: ningún completado cambia de version, server_seq ni updated_at.
-- Todo corre en la transacción del migrador.
CREATE TABLE "photo_uploads" (
	"id" bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY (sequence name "photo_uploads_id_seq" INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1),
	"user_id" uuid NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
DROP INDEX "idx_photo_objects_owner_created";--> statement-breakpoint
ALTER TABLE "photo_uploads" ADD CONSTRAINT "photo_uploads_user_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "idx_photo_uploads_user_created" ON "photo_uploads" USING btree ("user_id","created_at");--> statement-breakpoint
INSERT INTO "photo_uploads" ("user_id", "created_at")
SELECT "owner_id", "created_at" FROM "photo_objects"
WHERE "owner_id" IS NOT NULL AND "created_at" > now() - interval '24 hours'
ORDER BY "created_at";
