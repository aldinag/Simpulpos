-- =============================================================================
-- 0008_row_level_security.sql
-- Isolasi tenant dengan Row-Level Security.
--
-- Cara pakai di aplikasi (per request / per transaksi):
--   SELECT set_config('app.tenant_id', '<uuid tenant>', true);
--
-- Peran database yang disarankan (dibuat oleh DBA / Terraform, bukan migrasi):
--   app_rw      : dipakai API; TIDAK memiliki tabel → tunduk pada RLS
--   app_worker  : dipakai worker webhook/sync; BYPASSRLS (lintas tenant)
--   app_migrator: pemilik tabel; menjalankan migrasi
-- =============================================================================

BEGIN;

SET LOCAL client_min_messages = warning;   -- redam NOTICE dari DROP POLICY IF EXISTS

-- Terapkan policy ke setiap tabel yang memiliki kolom tenant_id,
-- kecuali tabel sistem yang diproses worker lintas tenant.
DO $$
DECLARE
  t text;
BEGIN
  FOR t IN
    SELECT c.table_name
    FROM information_schema.columns c
    JOIN information_schema.tables tb
      ON tb.table_schema = c.table_schema AND tb.table_name = c.table_name
    WHERE c.table_schema = 'public'
      AND c.column_name  = 'tenant_id'
      AND tb.table_type  = 'BASE TABLE'
      AND c.table_name NOT IN ('webhook_inbox', 'outbox_events', 'sync_jobs')
      AND c.table_name NOT LIKE 'stock_movements\_%'   -- partisi mewarisi dari parent
  LOOP
    EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('DROP POLICY IF EXISTS tenant_isolation ON %I', t);
    EXECUTE format(
      'CREATE POLICY tenant_isolation ON %I
         USING (tenant_id = current_tenant_id())
         WITH CHECK (tenant_id = current_tenant_id())', t);
  END LOOP;
END;
$$;

-- tenants: hanya baris milik tenant aktif
ALTER TABLE tenants ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS tenant_self ON tenants;
CREATE POLICY tenant_self ON tenants
  USING (id = current_tenant_id())
  WITH CHECK (id = current_tenant_id());

COMMIT;
