-- =============================================================================
-- 0001_foundation.sql
-- Organisasi, akses, perangkat, audit, dan utilitas umum.
-- Target: PostgreSQL 14+
-- =============================================================================

BEGIN;

CREATE EXTENSION IF NOT EXISTS citext;

-- -----------------------------------------------------------------------------
-- Utilitas: trigger updated_at
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION set_updated_at() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

-- Helper: tenant aktif dari session (dipakai RLS & default kolom)
CREATE OR REPLACE FUNCTION current_tenant_id() RETURNS uuid
LANGUAGE sql STABLE AS $$
  SELECT NULLIF(current_setting('app.tenant_id', true), '')::uuid
$$;

-- -----------------------------------------------------------------------------
-- tenants
-- -----------------------------------------------------------------------------
CREATE TABLE tenants (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name            text        NOT NULL,
  legal_name      text,
  npwp            text,
  business_type   text        NOT NULL DEFAULT 'retail'
                  CHECK (business_type IN ('retail', 'fnb', 'hybrid')),
  timezone        text        NOT NULL DEFAULT 'Asia/Jakarta',
  currency        char(3)     NOT NULL DEFAULT 'IDR',
  plan            text        NOT NULL DEFAULT 'trial',
  status          text        NOT NULL DEFAULT 'active'
                  CHECK (status IN ('active', 'suspended', 'closed')),
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE TRIGGER trg_tenants_updated BEFORE UPDATE ON tenants
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- outlets (cabang)
-- -----------------------------------------------------------------------------
CREATE TABLE outlets (
  id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id             uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  code                  text        NOT NULL,
  name                  text        NOT NULL,
  address               text,
  phone                 text,
  latitude              numeric(9,6),
  longitude             numeric(9,6),
  tax_name              text        NOT NULL DEFAULT 'PB1',
  tax_rate              numeric(5,2) NOT NULL DEFAULT 0 CHECK (tax_rate BETWEEN 0 AND 100),
  tax_inclusive         boolean     NOT NULL DEFAULT false,
  service_charge_rate   numeric(5,2) NOT NULL DEFAULT 0 CHECK (service_charge_rate BETWEEN 0 AND 100),
  receipt_header        text,
  receipt_footer        text,
  archived_at           timestamptz,
  created_at            timestamptz NOT NULL DEFAULT now(),
  updated_at            timestamptz NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, code)
);
CREATE INDEX idx_outlets_tenant ON outlets (tenant_id);
CREATE TRIGGER trg_outlets_updated BEFORE UPDATE ON outlets
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- locations (gudang / area stok dalam outlet)
-- -----------------------------------------------------------------------------
CREATE TABLE locations (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  outlet_id     uuid        NOT NULL REFERENCES outlets(id),
  code          text        NOT NULL,
  name          text        NOT NULL,
  type          text        NOT NULL DEFAULT 'store'
                CHECK (type IN ('store', 'warehouse', 'kitchen', 'transit')),
  is_sellable   boolean     NOT NULL DEFAULT true,   -- stok di lokasi ini dihitung untuk channel
  archived_at   timestamptz,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, code)
);
CREATE INDEX idx_locations_outlet ON locations (outlet_id);
CREATE TRIGGER trg_locations_updated BEFORE UPDATE ON locations
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- users, roles, user_roles
-- -----------------------------------------------------------------------------
CREATE TABLE users (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id       uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  full_name       text        NOT NULL,
  email           citext,
  phone           text,
  password_hash   text,                 -- untuk login back office (argon2id)
  pin_hash        text,                 -- untuk login kasir di POS
  status          text        NOT NULL DEFAULT 'active'
                  CHECK (status IN ('active', 'invited', 'disabled')),
  last_login_at   timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, email)
);
CREATE INDEX idx_users_tenant ON users (tenant_id);
CREATE TRIGGER trg_users_updated BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE roles (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  code          text        NOT NULL,          -- owner, admin_gudang, kasir, supervisor
  name          text        NOT NULL,
  permissions   text[]      NOT NULL DEFAULT '{}',  -- contoh: {'order.void','stock.adjust'}
  is_system     boolean     NOT NULL DEFAULT false,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, code)
);
CREATE TRIGGER trg_roles_updated BEFORE UPDATE ON roles
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE user_roles (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id   uuid NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  user_id     uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role_id     uuid NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
  outlet_id   uuid REFERENCES outlets(id) ON DELETE CASCADE,   -- NULL = semua outlet
  created_at  timestamptz NOT NULL DEFAULT now()
);
-- satu kombinasi user+role per outlet (NULL outlet dianggap "semua")
CREATE UNIQUE INDEX uq_user_roles_scope
  ON user_roles (user_id, role_id, COALESCE(outlet_id, '00000000-0000-0000-0000-000000000000'::uuid));

-- -----------------------------------------------------------------------------
-- devices (perangkat POS terdaftar)
-- -----------------------------------------------------------------------------
CREATE TABLE devices (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id         uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  outlet_id         uuid        NOT NULL REFERENCES outlets(id),
  name              text        NOT NULL,
  platform          text        NOT NULL CHECK (platform IN ('android', 'windows', 'ios', 'web')),
  app_version       text,
  push_token        text,                 -- FCM token
  receipt_prefix    text        NOT NULL, -- prefiks nomor struk per perangkat, contoh 'A'
  receipt_seq       bigint      NOT NULL DEFAULT 0,
  last_seen_at      timestamptz,
  last_sync_cursor  text,
  status            text        NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'revoked')),
  created_at        timestamptz NOT NULL DEFAULT now(),
  updated_at        timestamptz NOT NULL DEFAULT now(),
  UNIQUE (outlet_id, receipt_prefix)
);
CREATE TRIGGER trg_devices_updated BEFORE UPDATE ON devices
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- audit_logs (append-only)
-- -----------------------------------------------------------------------------
CREATE TABLE audit_logs (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id     uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  actor_user_id uuid        REFERENCES users(id),
  actor_type    text        NOT NULL DEFAULT 'user' CHECK (actor_type IN ('user', 'system', 'integration')),
  action        text        NOT NULL,   -- contoh: 'price.update', 'order.void'
  entity_type   text        NOT NULL,
  entity_id     uuid,
  before_data   jsonb,
  after_data    jsonb,
  ip_address    inet,
  device_id     uuid,
  created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_audit_entity ON audit_logs (tenant_id, entity_type, entity_id, created_at DESC);

COMMIT;
