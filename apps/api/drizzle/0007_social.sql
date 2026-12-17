-- Spec 008, social y privacidad (data-model.md, "Servidor: migración 0007_social"; research R0, R1,
-- R4, R5 y R7). Generada con `pnpm db:generate --name social` y ajustada a mano, como la 0004 y la
-- 0006, para seguir el orden de data-model.md:
-- 1. users: social_enabled y share_schedule (FALSE). 2. task_groups: is_visible_to_friends (FALSE)
--    y private_schedule_mode ('BUSY') con su CHECK. ADD COLUMN ... DEFAULT no dispara sync_touch():
--    las filas existentes no cambian de server_seq (la app vuelve a bajarlo todo por
--    kSyncSchemaVersion, R15).
-- 3. task_completions.received_on: drizzle-kit la generaba NOT NULL directamente, lo que falla con
--    completados ya guardados. Se añade nula, se rellena con el día (zona ACTUAL del perfil) del
--    primer alta en el servidor, o con cup_date si es posterior (una fila revivida), y pasa a NOT
--    NULL. El relleno apaga trg_task_completions_sync solo durante el UPDATE: la columna no viaja en
--    el pull, así que no debe subir version ni server_seq (test/db/social-schema.test.ts).
-- 4-6. Tablas friendships, user_blocks y friend_invites (no sincronizables), con sus FK en cascada
--    (used_by de una invitación ajena pasa a NULL) e índices.
-- drizzle aplica todas las migraciones pendientes en una sola transacción: si algo falla, la base
-- queda como estaba (también el disparador, que se vuelve a encender en la misma transacción).
ALTER TABLE "users" ADD COLUMN "social_enabled" boolean DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE "users" ADD COLUMN "share_schedule" boolean DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE "task_groups" ADD COLUMN "is_visible_to_friends" boolean DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE "task_groups" ADD COLUMN "private_schedule_mode" varchar(6) DEFAULT 'BUSY' NOT NULL;--> statement-breakpoint
ALTER TABLE "task_groups" ADD CONSTRAINT "task_groups_private_mode_chk" CHECK (private_schedule_mode IN ('BUSY','HIDDEN'));--> statement-breakpoint
ALTER TABLE "task_completions" ADD COLUMN "received_on" date;--> statement-breakpoint
ALTER TABLE "task_completions" DISABLE TRIGGER "trg_task_completions_sync";--> statement-breakpoint
UPDATE "task_completions" c
  SET "received_on" = GREATEST((c."created_at" AT TIME ZONE u."timezone")::date, c."cup_date")
  FROM "users" u WHERE u."id" = c."user_id";--> statement-breakpoint
ALTER TABLE "task_completions" ENABLE TRIGGER "trg_task_completions_sync";--> statement-breakpoint
ALTER TABLE "task_completions" ALTER COLUMN "received_on" SET NOT NULL;--> statement-breakpoint
CREATE TABLE "friendships" (
	"id" uuid PRIMARY KEY NOT NULL,
	"requester_id" uuid NOT NULL,
	"addressee_id" uuid NOT NULL,
	"status" varchar(10) NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"accepted_at" timestamp with time zone,
	CONSTRAINT "friendships_status_chk" CHECK (status IN ('pending','accepted','declined')),
	CONSTRAINT "friendships_accepted_chk" CHECK ((status = 'accepted') = (accepted_at IS NOT NULL)),
	CONSTRAINT "friendships_not_self_chk" CHECK (requester_id <> addressee_id)
);
--> statement-breakpoint
ALTER TABLE "friendships" ADD CONSTRAINT "friendships_requester_fkey" FOREIGN KEY ("requester_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "friendships" ADD CONSTRAINT "friendships_addressee_fkey" FOREIGN KEY ("addressee_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE UNIQUE INDEX "uq_friendships_pair" ON "friendships" USING btree (LEAST("requester_id", "addressee_id"),GREATEST("requester_id", "addressee_id"));--> statement-breakpoint
CREATE INDEX "idx_friendships_requester" ON "friendships" USING btree ("requester_id","status");--> statement-breakpoint
CREATE INDEX "idx_friendships_addressee" ON "friendships" USING btree ("addressee_id","status");--> statement-breakpoint
CREATE TABLE "user_blocks" (
	"blocker_id" uuid NOT NULL,
	"blocked_id" uuid NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "user_blocks_pkey" PRIMARY KEY("blocker_id","blocked_id"),
	CONSTRAINT "user_blocks_not_self_chk" CHECK (blocker_id <> blocked_id)
);
--> statement-breakpoint
ALTER TABLE "user_blocks" ADD CONSTRAINT "user_blocks_blocker_fkey" FOREIGN KEY ("blocker_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "user_blocks" ADD CONSTRAINT "user_blocks_blocked_fkey" FOREIGN KEY ("blocked_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "idx_user_blocks_blocked" ON "user_blocks" USING btree ("blocked_id");--> statement-breakpoint
CREATE TABLE "friend_invites" (
	"id" uuid PRIMARY KEY NOT NULL,
	"inviter_id" uuid NOT NULL,
	"token_hash" text NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"revoked_at" timestamp with time zone,
	"used_at" timestamp with time zone,
	"used_by" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "friend_invites_token_hash_key" UNIQUE("token_hash"),
	CONSTRAINT "friend_invites_token_hash_chk" CHECK (token_hash ~ '^[0-9a-f]{64}$'),
	CONSTRAINT "friend_invites_expires_chk" CHECK (expires_at > created_at),
	CONSTRAINT "friend_invites_used_chk" CHECK (used_by IS NULL OR used_at IS NOT NULL)
);
--> statement-breakpoint
ALTER TABLE "friend_invites" ADD CONSTRAINT "friend_invites_inviter_fkey" FOREIGN KEY ("inviter_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "friend_invites" ADD CONSTRAINT "friend_invites_used_by_fkey" FOREIGN KEY ("used_by") REFERENCES "public"."users"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "idx_friend_invites_inviter" ON "friend_invites" USING btree ("inviter_id") WHERE revoked_at IS NULL AND used_at IS NULL;
