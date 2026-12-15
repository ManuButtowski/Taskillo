ALTER TABLE "devices" ADD COLUMN "fcm_token" text;--> statement-breakpoint
ALTER TABLE "task_groups" ADD COLUMN "is_visible_in_widget" boolean DEFAULT true NOT NULL;--> statement-breakpoint
ALTER TABLE "devices" ADD CONSTRAINT "devices_fcm_token_key" UNIQUE("fcm_token");--> statement-breakpoint
ALTER TABLE "devices" ADD CONSTRAINT "devices_fcm_token_chk" CHECK (fcm_token IS NULL OR (platform = 'android' AND fcm_token ~ '^[A-Za-z0-9_:-]+$' AND char_length(fcm_token) <= 4096));