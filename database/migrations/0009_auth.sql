-- =============================================================================
-- 0009_auth.sql
-- Sesi login, pairing perangkat, dan pencarian sebelum tenant diketahui.
-- Rancangan: docs/10-implementation-plans/auth.md
-- =============================================================================

BEGIN;

-- Satu email untuk satu bisnis: login cukup email + password, tanpa memilih tenant.
ALTER TABLE users DROP CONSTRAINT users_tenant_id_email_key;
CREATE UNIQUE INDEX uq_users_email ON users (email);

ALTER TABLE devices ADD COLUMN token_hash bytea;   -- SHA-256 device_token; NULL = belum dipasangkan
CREATE UNIQUE INDEX uq_devices_token_hash ON devices (token_hash);

-- -----------------------------------------------------------------------------
-- auth_sessions
-- -----------------------------------------------------------------------------
CREATE TABLE auth_sessions (
  id                      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id               uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  user_id                 uuid        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  device_id               uuid        REFERENCES devices(id),   -- NULL = sesi back office
  refresh_hash            bytea,        -- SHA-256 refresh token aktif; NULL untuk sesi kasir
  previous_refresh_hash   bytea,        -- token sebelum rotasi terakhir, untuk mendeteksi pemakaian ulang
  rotated_at              timestamptz,
  expires_at              timestamptz NOT NULL,
  revoked_at              timestamptz,
  created_at              timestamptz NOT NULL DEFAULT now(),
  CHECK ((device_id IS NULL) = (refresh_hash IS NOT NULL))
);
CREATE UNIQUE INDEX uq_auth_sessions_refresh ON auth_sessions (refresh_hash);
CREATE INDEX idx_auth_sessions_previous ON auth_sessions (previous_refresh_hash)
  WHERE previous_refresh_hash IS NOT NULL;
CREATE INDEX idx_auth_sessions_user ON auth_sessions (user_id) WHERE revoked_at IS NULL;
CREATE INDEX idx_auth_sessions_device ON auth_sessions (device_id) WHERE revoked_at IS NULL;

-- -----------------------------------------------------------------------------
-- device_pairing_codes
-- -----------------------------------------------------------------------------
CREATE TABLE device_pairing_codes (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id        uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  outlet_id        uuid        NOT NULL REFERENCES outlets(id),
  code_hash        bytea       NOT NULL UNIQUE,   -- SHA-256 kode pairing
  device_name      text        NOT NULL,
  receipt_prefix   text        NOT NULL,          -- disalin ke devices saat kode dipakai
  created_by       uuid        NOT NULL REFERENCES users(id),
  expires_at       timestamptz NOT NULL,
  used_at          timestamptz,                   -- kode hanya berlaku sekali
  device_id        uuid        REFERENCES devices(id),   -- perangkat hasil pairing
  created_at       timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_device_pairing_codes_outlet ON device_pairing_codes (outlet_id);

ALTER TABLE auth_sessions ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON auth_sessions
  USING (tenant_id = current_tenant_id()) WITH CHECK (tenant_id = current_tenant_id());

ALTER TABLE device_pairing_codes ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON device_pairing_codes
  USING (tenant_id = current_tenant_id()) WITH CHECK (tenant_id = current_tenant_id());

-- -----------------------------------------------------------------------------
-- Pencarian sebelum tenant diketahui.
-- SECURITY DEFINER: berjalan sebagai pemilik tabel sehingga melewati RLS. Hanya
-- mengembalikan ID; hash dan status dibaca setelahnya, di bawah RLS.
-- -----------------------------------------------------------------------------
CREATE FUNCTION auth_find_login(p_email citext)
RETURNS TABLE (tenant_id uuid, user_id uuid)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp AS $$
  SELECT u.tenant_id, u.id FROM public.users u WHERE u.email = p_email
$$;

CREATE FUNCTION auth_find_pairing_tenant(p_code_hash bytea) RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp AS $$
  SELECT c.tenant_id FROM public.device_pairing_codes c WHERE c.code_hash = p_code_hash
$$;

REVOKE EXECUTE ON FUNCTION auth_find_login(citext), auth_find_pairing_tenant(bytea) FROM PUBLIC;

-- Role dibuat di luar migrasi, jadi belum tentu ada (misalnya di database uji sementara).
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_rw') THEN
    GRANT EXECUTE ON FUNCTION auth_find_login(citext), auth_find_pairing_tenant(bytea) TO app_rw;
  END IF;
END;
$$;

COMMIT;
