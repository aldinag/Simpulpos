-- =============================================================================
-- 0004_channels.sql
-- Akun channel (POS, marketplace, food delivery) dan pemetaan listing.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- channel_accounts: satu akun toko di satu channel, terikat ke satu outlet.
-- Setiap outlet otomatis punya satu akun channel 'pos'.
-- -----------------------------------------------------------------------------
CREATE TABLE channel_accounts (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id           uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  outlet_id           uuid          NOT NULL REFERENCES outlets(id),
  channel             text          NOT NULL CHECK (channel IN (
                        'pos', 'shopee', 'tiktokshop', 'gofood', 'grabfood', 'shopeefood', 'aggregator')),
  channel_kind        text          NOT NULL CHECK (channel_kind IN ('pos', 'marketplace', 'food_delivery')),
  display_name        text          NOT NULL,
  external_shop_id    text,                        -- shop_id / merchant_id di platform
  aggregator_provider text,                        -- isi jika channel='aggregator' (jubelio, ginee, ...)
  credentials_ref     text,                        -- pointer ke Secret Manager, BUKAN token mentah
  token_expires_at    timestamptz,
  stock_location_id   uuid          REFERENCES locations(id), -- lokasi sumber stok untuk channel ini
  markup_pct          numeric(6,2)  NOT NULL DEFAULT 0 CHECK (markup_pct > -100),
  price_rounding      numeric(10,2) NOT NULL DEFAULT 0,    -- 0 = tanpa pembulatan, 500 = ke atas per Rp500
  default_buffer      numeric(14,3) NOT NULL DEFAULT 0 CHECK (default_buffer >= 0),
  auto_accept         boolean       NOT NULL DEFAULT false, -- food delivery: terima otomatis
  sync_stock          boolean       NOT NULL DEFAULT true,
  sync_price          boolean       NOT NULL DEFAULT false,
  status              text          NOT NULL DEFAULT 'pending'
                      CHECK (status IN ('pending', 'active', 'paused', 'disconnected', 'error')),
  last_error          text,
  last_order_cursor   text,                         -- cursor polling pesanan
  last_order_pull_at  timestamptz,
  connected_at        timestamptz,
  created_at          timestamptz   NOT NULL DEFAULT now(),
  updated_at          timestamptz   NOT NULL DEFAULT now(),
  CHECK ((channel = 'pos') = (channel_kind = 'pos'))
);
CREATE UNIQUE INDEX uq_channel_accounts_shop
  ON channel_accounts (channel, external_shop_id) WHERE external_shop_id IS NOT NULL;
CREATE UNIQUE INDEX uq_channel_accounts_pos_per_outlet
  ON channel_accounts (outlet_id) WHERE channel = 'pos';
CREATE INDEX idx_channel_accounts_tenant ON channel_accounts (tenant_id, channel);
CREATE TRIGGER trg_channel_accounts_updated BEFORE UPDATE ON channel_accounts
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- channel_listings: varian internal ↔ item/model di channel eksternal
-- -----------------------------------------------------------------------------
CREATE TABLE channel_listings (
  id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id             uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  channel_account_id    uuid          NOT NULL REFERENCES channel_accounts(id) ON DELETE CASCADE,
  variant_id            uuid          REFERENCES product_variants(id),   -- NULL = belum terpetakan
  external_item_id      text          NOT NULL,    -- item/product id
  external_model_id     text          NOT NULL DEFAULT '',  -- model/sku id varian; '' jika tanpa varian
  external_sku          text,
  external_name         text,
  price_override        numeric(14,2) CHECK (price_override >= 0),
  safety_buffer         numeric(14,3) CHECK (safety_buffer >= 0),  -- NULL = pakai default akun
  is_available          boolean       NOT NULL DEFAULT true,
  sync_enabled          boolean       NOT NULL DEFAULT true,
  last_pushed_qty       numeric(14,3),
  last_pushed_price     numeric(14,2),
  last_pushed_version   bigint        NOT NULL DEFAULT 0,
  last_synced_at        timestamptz,
  last_error            text,
  created_at            timestamptz   NOT NULL DEFAULT now(),
  updated_at            timestamptz   NOT NULL DEFAULT now(),
  UNIQUE (channel_account_id, external_item_id, external_model_id)
);
CREATE INDEX idx_listings_variant ON channel_listings (variant_id) WHERE variant_id IS NOT NULL;
CREATE INDEX idx_listings_unmapped ON channel_listings (channel_account_id) WHERE variant_id IS NULL;
CREATE TRIGGER trg_listings_updated BEFORE UPDATE ON channel_listings
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMIT;
