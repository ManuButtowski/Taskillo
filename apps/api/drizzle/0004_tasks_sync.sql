-- Migración personalizada (drizzle-kit generate --custom --name tasks_sync). Reproduce
-- data-model.md de la spec 003, "Migración 0004".
-- FK de tasks a task_groups: SET NULL solo de group_id (PostgreSQL 15+), Drizzle no la
-- expresa. Red de seguridad al purgar un grupo (data-model de la 002, "Borrado de un grupo").
-- No está en schema.ts: Drizzle no la genera ni la borra (sus instantáneas comparan con schema.ts).
ALTER TABLE tasks ADD CONSTRAINT tasks_group_fkey
  FOREIGN KEY (group_id, user_id) REFERENCES task_groups(id, user_id)
  ON DELETE SET NULL (group_id);
--> statement-breakpoint
CREATE TRIGGER trg_tasks_sync
  BEFORE INSERT OR UPDATE ON tasks
  FOR EACH ROW EXECUTE FUNCTION sync_touch();
--> statement-breakpoint
CREATE TRIGGER trg_task_exceptions_sync
  BEFORE INSERT OR UPDATE ON task_exceptions
  FOR EACH ROW EXECUTE FUNCTION sync_touch();
--> statement-breakpoint
CREATE TRIGGER trg_task_completions_sync
  BEFORE INSERT OR UPDATE ON task_completions
  FOR EACH ROW EXECUTE FUNCTION sync_touch();
