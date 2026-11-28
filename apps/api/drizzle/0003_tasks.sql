CREATE TABLE "task_completions" (
	"id" uuid PRIMARY KEY NOT NULL,
	"task_id" uuid NOT NULL,
	"user_id" uuid NOT NULL,
	"occurrence_date" date NOT NULL,
	"completed_at" timestamp with time zone NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"version" integer DEFAULT 1 NOT NULL,
	"server_seq" bigint DEFAULT nextval('sync_seq') NOT NULL,
	CONSTRAINT "task_completions_task_date_key" UNIQUE("task_id","occurrence_date"),
	CONSTRAINT "task_completions_version_chk" CHECK (version >= 1)
);
--> statement-breakpoint
CREATE TABLE "task_exceptions" (
	"id" uuid PRIMARY KEY NOT NULL,
	"task_id" uuid NOT NULL,
	"user_id" uuid NOT NULL,
	"occurrence_date" date NOT NULL,
	"kind" varchar(4) NOT NULL,
	"new_date" date,
	"new_start_time" time,
	"new_duration_minutes" integer,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"version" integer DEFAULT 1 NOT NULL,
	"server_seq" bigint DEFAULT nextval('sync_seq') NOT NULL,
	CONSTRAINT "task_exceptions_task_date_key" UNIQUE("task_id","occurrence_date"),
	CONSTRAINT "task_exceptions_kind_chk" CHECK ((kind = 'SKIP' AND new_date IS NULL AND new_start_time IS NULL AND new_duration_minutes IS NULL) OR (kind = 'MOVE' AND (new_date IS NOT NULL OR new_start_time IS NOT NULL OR new_duration_minutes IS NOT NULL))),
	CONSTRAINT "task_exceptions_time_chk" CHECK (new_start_time IS NULL OR extract(second FROM new_start_time) = 0),
	CONSTRAINT "task_exceptions_duration_chk" CHECK (new_duration_minutes IS NULL OR new_duration_minutes BETWEEN 1 AND 1440),
	CONSTRAINT "task_exceptions_version_chk" CHECK (version >= 1)
);
--> statement-breakpoint
CREATE TABLE "tasks" (
	"id" uuid PRIMARY KEY NOT NULL,
	"user_id" uuid NOT NULL,
	"group_id" uuid,
	"title" varchar(200) NOT NULL,
	"notes" text,
	"start_time" time,
	"duration_minutes" integer,
	"alarm_offset_minutes" integer,
	"alarm_time" time,
	"scheduled_date" date,
	"recurrence_type" varchar(7),
	"recurrence_days" smallint[],
	"recurrence_start_date" date,
	"recurrence_end_date" date,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"version" integer DEFAULT 1 NOT NULL,
	"server_seq" bigint DEFAULT nextval('sync_seq') NOT NULL,
	CONSTRAINT "tasks_id_user_id_key" UNIQUE("id","user_id"),
	CONSTRAINT "tasks_title_chk" CHECK (char_length(title) BETWEEN 1 AND 200 AND title = btrim(title)),
	CONSTRAINT "tasks_notes_chk" CHECK (notes IS NULL OR char_length(notes) BETWEEN 1 AND 2000),
	CONSTRAINT "tasks_start_time_chk" CHECK (start_time IS NULL OR extract(second FROM start_time) = 0),
	CONSTRAINT "tasks_alarm_time_chk" CHECK (alarm_time IS NULL OR extract(second FROM alarm_time) = 0),
	CONSTRAINT "tasks_duration_chk" CHECK (duration_minutes IS NULL OR (duration_minutes BETWEEN 1 AND 1440 AND start_time IS NOT NULL)),
	CONSTRAINT "tasks_alarm_offset_chk" CHECK (alarm_offset_minutes IS NULL OR (alarm_offset_minutes BETWEEN 0 AND 1440 AND start_time IS NOT NULL)),
	CONSTRAINT "tasks_alarm_one_chk" CHECK (alarm_time IS NULL OR (alarm_offset_minutes IS NULL AND start_time IS NULL)),
	CONSTRAINT "tasks_when_chk" CHECK ((start_time IS NULL AND alarm_time IS NULL AND alarm_offset_minutes IS NULL) OR scheduled_date IS NOT NULL OR recurrence_type IS NOT NULL),
	CONSTRAINT "tasks_recurrence_chk" CHECK ((recurrence_type IS NULL AND recurrence_days IS NULL AND recurrence_start_date IS NULL AND recurrence_end_date IS NULL) OR (recurrence_type IS NOT NULL AND scheduled_date IS NULL AND recurrence_start_date IS NOT NULL AND (recurrence_end_date IS NULL OR recurrence_end_date >= recurrence_start_date))),
	CONSTRAINT "tasks_recurrence_type_chk" CHECK (recurrence_type IN ('DAILY','WEEKLY','MONTHLY')),
	CONSTRAINT "tasks_recurrence_days_chk" CHECK (COALESCE((recurrence_type IS NULL) OR (recurrence_type = 'DAILY' AND recurrence_days IS NULL) OR (recurrence_type IN ('WEEKLY','MONTHLY') AND recurrence_days IS NOT NULL AND array_ndims(recurrence_days) = 1 AND array_lower(recurrence_days, 1) = 1 AND array_position(recurrence_days, NULL) IS NULL AND ((recurrence_type = 'WEEKLY' AND cardinality(recurrence_days) BETWEEN 1 AND 7 AND recurrence_days <@ ARRAY[1,2,3,4,5,6,7]::smallint[]) OR (recurrence_type = 'MONTHLY' AND cardinality(recurrence_days) = 1 AND recurrence_days[1] BETWEEN 1 AND 31))), false)),
	CONSTRAINT "tasks_version_chk" CHECK (version >= 1)
);
--> statement-breakpoint
ALTER TABLE "task_completions" ADD CONSTRAINT "task_completions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "task_completions" ADD CONSTRAINT "task_completions_task_fkey" FOREIGN KEY ("task_id","user_id") REFERENCES "public"."tasks"("id","user_id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "task_exceptions" ADD CONSTRAINT "task_exceptions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "task_exceptions" ADD CONSTRAINT "task_exceptions_task_fkey" FOREIGN KEY ("task_id","user_id") REFERENCES "public"."tasks"("id","user_id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tasks" ADD CONSTRAINT "tasks_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "idx_task_completions_sync" ON "task_completions" USING btree ("user_id","server_seq");--> statement-breakpoint
CREATE INDEX "idx_task_completions_purge" ON "task_completions" USING btree ("deleted_at") WHERE deleted_at IS NOT NULL;--> statement-breakpoint
CREATE INDEX "idx_task_exceptions_sync" ON "task_exceptions" USING btree ("user_id","server_seq");--> statement-breakpoint
CREATE INDEX "idx_task_exceptions_purge" ON "task_exceptions" USING btree ("deleted_at") WHERE deleted_at IS NOT NULL;--> statement-breakpoint
CREATE INDEX "idx_tasks_sync" ON "tasks" USING btree ("user_id","server_seq");--> statement-breakpoint
CREATE INDEX "idx_tasks_purge" ON "tasks" USING btree ("deleted_at") WHERE deleted_at IS NOT NULL;--> statement-breakpoint
CREATE INDEX "idx_tasks_group" ON "tasks" USING btree ("group_id") WHERE group_id IS NOT NULL AND deleted_at IS NULL;--> statement-breakpoint
ALTER TABLE "task_groups" ADD CONSTRAINT "task_groups_id_user_id_key" UNIQUE("id","user_id");