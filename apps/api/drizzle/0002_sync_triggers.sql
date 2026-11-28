-- Migración personalizada (drizzle-kit generate --custom --name sync_triggers): drizzle-kit no
-- genera funciones ni disparadores. Reproduce data-model.md, "Migración 0002".
CREATE FUNCTION sync_lock_user(p_user_id uuid) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  -- Cerrojo de transacción por usuario (research R2). 2002 = espacio "sync".
  PERFORM pg_advisory_xact_lock(2002, hashtext(p_user_id::text));
END $$;
--> statement-breakpoint
CREATE FUNCTION sync_touch() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM sync_lock_user(NEW.user_id);
  IF TG_OP = 'INSERT' THEN
    NEW.version    := 1;
    NEW.created_at := now();
  ELSE
    IF NEW.id IS DISTINCT FROM OLD.id OR NEW.user_id IS DISTINCT FROM OLD.user_id THEN
      RAISE EXCEPTION 'sync_touch: id y user_id no se pueden cambiar'
        USING ERRCODE = 'check_violation';
    END IF;
    NEW.version    := OLD.version + 1;
    NEW.created_at := OLD.created_at;
  END IF;
  NEW.updated_at := now();
  NEW.server_seq := nextval('sync_seq');
  RETURN NEW;
END $$;
--> statement-breakpoint
CREATE TRIGGER trg_task_groups_sync
  BEFORE INSERT OR UPDATE ON task_groups
  FOR EACH ROW EXECUTE FUNCTION sync_touch();
