CREATE SEQUENCE "public"."sync_seq" INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1;--> statement-breakpoint
CREATE TABLE "sync_changes" (
	"change_id" uuid PRIMARY KEY NOT NULL,
	"user_id" uuid NOT NULL,
	"entity" varchar(40) NOT NULL,
	"row_id" uuid NOT NULL,
	"received_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "sync_purge_marks" (
	"user_id" uuid PRIMARY KEY NOT NULL,
	"purged_seq" bigint NOT NULL,
	"purged_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "sync_purge_marks_seq_chk" CHECK (purged_seq > 0)
);
--> statement-breakpoint
CREATE TABLE "task_groups" (
	"id" uuid PRIMARY KEY NOT NULL,
	"user_id" uuid NOT NULL,
	"name" varchar(80) NOT NULL,
	"color_hex" char(7) DEFAULT '#3B82F6' NOT NULL,
	"icon" varchar(50),
	"sort_order" integer DEFAULT 0 NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"version" integer DEFAULT 1 NOT NULL,
	"server_seq" bigint DEFAULT nextval('sync_seq') NOT NULL,
	CONSTRAINT "task_groups_name_chk" CHECK (char_length(name) BETWEEN 1 AND 80 AND name = btrim(name)),
	CONSTRAINT "task_groups_color_hex_chk" CHECK (color_hex ~ '^#[0-9A-F]{6}$'),
	CONSTRAINT "task_groups_icon_chk" CHECK (icon IS NULL OR icon ~ '^[a-z0-9_]{1,50}$'),
	CONSTRAINT "task_groups_sort_order_chk" CHECK (sort_order >= 0),
	CONSTRAINT "task_groups_version_chk" CHECK (version >= 1)
);
--> statement-breakpoint
ALTER TABLE "sync_changes" ADD CONSTRAINT "sync_changes_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "sync_purge_marks" ADD CONSTRAINT "sync_purge_marks_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "task_groups" ADD CONSTRAINT "task_groups_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "idx_sync_changes_user" ON "sync_changes" USING btree ("user_id");--> statement-breakpoint
CREATE INDEX "idx_sync_changes_received" ON "sync_changes" USING btree ("received_at");--> statement-breakpoint
CREATE INDEX "idx_task_groups_sync" ON "task_groups" USING btree ("user_id","server_seq");--> statement-breakpoint
CREATE INDEX "idx_task_groups_purge" ON "task_groups" USING btree ("deleted_at") WHERE deleted_at IS NOT NULL;