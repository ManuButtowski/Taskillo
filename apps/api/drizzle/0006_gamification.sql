-- Spec 007, gamificación (data-model.md, servidor; research R1, R2, R4 y R7). Generada con
-- `pnpm db:generate --name gamification` y ajustada a mano, como la 0004:
-- 1. cup_date se añade nula, se rellena con la zona ACTUAL del perfil de cada usuario (la única que
--    se conoce) y después pasa a NOT NULL. drizzle-kit la generaba NOT NULL directamente, lo que
--    falla con completados ya guardados. El UPDATE pasa por sync_touch(): sube version y server_seq
--    de todos los completados y los dispositivos los vuelven a bajar con su copa.
-- 2. points_awarded (DEFAULT 0, sin reescribir filas) con su CHECK, e índice por día de copas.
-- 3. Tabla streak_goals (historial de la meta diaria; no sincronizable).
-- 4. Funciones de reparto (no las genera drizzle-kit ni están en schema.ts) y relleno de las copas
--    con el tope por defecto (20). Si DAILY_CUP_CAP es otro, repetirlo a mano con
--    `SELECT cups_recompute_all(<tope>);` (deploy/README.md): es idempotente.
-- drizzle aplica todas las migraciones pendientes en una sola transacción: si algo falla, la base
-- queda como estaba.
ALTER TABLE "task_completions" ADD COLUMN "cup_date" date;--> statement-breakpoint
UPDATE "task_completions" c SET "cup_date" = (c."completed_at" AT TIME ZONE u."timezone")::date
  FROM "users" u WHERE u."id" = c."user_id";--> statement-breakpoint
ALTER TABLE "task_completions" ALTER COLUMN "cup_date" SET NOT NULL;--> statement-breakpoint
ALTER TABLE "task_completions" ADD COLUMN "points_awarded" smallint DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE "task_completions" ADD CONSTRAINT "task_completions_points_chk" CHECK (points_awarded IN (0, 1));--> statement-breakpoint
CREATE INDEX "idx_task_completions_cup_day" ON "task_completions" USING btree ("user_id","cup_date") WHERE deleted_at IS NULL;--> statement-breakpoint
CREATE TABLE "streak_goals" (
	"user_id" uuid NOT NULL,
	"effective_from" date NOT NULL,
	"goal" smallint NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "streak_goals_pkey" PRIMARY KEY("user_id","effective_from"),
	CONSTRAINT "streak_goals_goal_chk" CHECK (goal BETWEEN 1 AND 1000)
);
--> statement-breakpoint
ALTER TABLE "streak_goals" ADD CONSTRAINT "streak_goals_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
-- Regla de reparto de un día (research R1): los p_cap primeros completados vivos del usuario en
-- p_day por (completed_at, id) valen 1; el resto, y los borrados, 0. Solo escribe las filas cuyo
-- valor cambia, así que repetirla no sube version ni server_seq. Toma el cerrojo del usuario
-- (reentrante: el push ya lo tiene) para que también sea segura lanzada a mano.
CREATE FUNCTION cups_recompute_day(p_user uuid, p_day date, p_cap integer) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  IF p_cap IS NULL OR p_cap < 1 THEN
    RAISE EXCEPTION 'cups_recompute_day: tope no válido (%)', p_cap USING ERRCODE = 'invalid_parameter_value';
  END IF;
  PERFORM sync_lock_user(p_user);
  WITH target AS (
    SELECT id,
           (CASE WHEN row_number() OVER (ORDER BY completed_at, id) <= p_cap THEN 1 ELSE 0 END)::smallint AS points
    FROM task_completions
    WHERE user_id = p_user AND cup_date = p_day AND deleted_at IS NULL
    UNION ALL
    SELECT id, 0::smallint
    FROM task_completions
    WHERE user_id = p_user AND cup_date = p_day AND deleted_at IS NOT NULL AND points_awarded <> 0
  )
  UPDATE task_completions c SET points_awarded = t.points
  FROM target t
  WHERE c.id = t.id AND c.points_awarded IS DISTINCT FROM t.points;
END $$;
--> statement-breakpoint
-- Recalcula cada (usuario, día de copas) existente. Idempotente.
CREATE FUNCTION cups_recompute_all(p_cap integer) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
  d record;
BEGIN
  IF p_cap IS NULL OR p_cap < 1 THEN
    RAISE EXCEPTION 'cups_recompute_all: tope no válido (%)', p_cap USING ERRCODE = 'invalid_parameter_value';
  END IF;
  FOR d IN SELECT DISTINCT user_id, cup_date FROM task_completions ORDER BY user_id, cup_date LOOP
    PERFORM cups_recompute_day(d.user_id, d.cup_date, p_cap);
  END LOOP;
END $$;
--> statement-breakpoint
SELECT cups_recompute_all(20);
