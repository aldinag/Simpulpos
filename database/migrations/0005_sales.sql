-- =============================================================================
-- 0005_sales.sql
-- Shift kasir, pelanggan, pesanan (semua channel), item, split bill,
-- pembayaran, refund, pengiriman, dan reservasi stok.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- cashier_shifts & cash_movements
-- -----------------------------------------------------------------------------
CREATE TABLE cashier_shifts (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id       uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  outlet_id       uuid          NOT NULL REFERENCES outlets(id),
  device_id       uuid          NOT NULL REFERENCES devices(id),
  cashier_id      uuid          NOT NULL REFERENCES users(id),
  client_shift_id uuid          NOT NULL,              -- dibuat di perangkat (offline-safe)
  status          text          NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'closed')),
  opened_at       timestamptz   NOT NULL DEFAULT now(),
  opening_cash    numeric(14,2) NOT NULL DEFAULT 0 CHECK (opening_cash >= 0),
  closed_at       timestamptz,
  closed_by       uuid          REFERENCES users(id),
  expected_cash   numeric(14,2),
  counted_cash    numeric(14,2),
  cash_denominations jsonb,                           -- {"100000": 3, "50000": 2, ...}
  variance        numeric(14,2) GENERATED ALWAYS AS (counted_cash - expected_cash) STORED,
  close_note      text,
  created_at      timestamptz   NOT NULL DEFAULT now(),
  updated_at      timestamptz   NOT NULL DEFAULT now(),
  UNIQUE (device_id, client_shift_id),
  CHECK ((status = 'closed') = (closed_at IS NOT NULL))
);
-- hanya satu shift terbuka per perangkat
CREATE UNIQUE INDEX uq_shift_open_per_device ON cashier_shifts (device_id) WHERE status = 'open';
CREATE INDEX idx_shifts_outlet_time ON cashier_shifts (outlet_id, opened_at DESC);
CREATE TRIGGER trg_shifts_updated BEFORE UPDATE ON cashier_shifts
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE cash_movements (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  shift_id      uuid          NOT NULL REFERENCES cashier_shifts(id),
  client_id     uuid          NOT NULL,                  -- idempotensi dari perangkat
  type          text          NOT NULL CHECK (type IN ('in', 'out')),
  amount        numeric(14,2) NOT NULL CHECK (amount > 0),
  reason_code   text          NOT NULL,                  -- 'petty_cash', 'deposit_owner', 'supplies', ...
  note          text,
  created_by    uuid          NOT NULL REFERENCES users(id),
  created_at    timestamptz   NOT NULL DEFAULT now(),
  UNIQUE (shift_id, client_id)
);

-- -----------------------------------------------------------------------------
-- customers (minimal, sesuai UU PDP)
-- -----------------------------------------------------------------------------
CREATE TABLE customers (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id       uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  name            text,
  phone           text,
  email           citext,
  marketing_consent boolean   NOT NULL DEFAULT false,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX uq_customers_phone ON customers (tenant_id, phone) WHERE phone IS NOT NULL;
CREATE TRIGGER trg_customers_updated BEFORE UPDATE ON customers
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- sales_orders: SATU tabel untuk semua channel
-- -----------------------------------------------------------------------------
CREATE TABLE sales_orders (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id           uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  outlet_id           uuid          NOT NULL REFERENCES outlets(id),
  channel_account_id  uuid          NOT NULL REFERENCES channel_accounts(id),
  order_no            text          NOT NULL,          -- nomor tampil, contoh 'KMG-A-000123'
  external_order_id   text,                            -- ID pesanan di platform (NULL untuk POS)
  external_order_no   text,                            -- nomor pendek yang ditunjukkan driver
  device_id           uuid          REFERENCES devices(id),
  client_txn_id       uuid,                            -- idempotensi POS offline
  shift_id            uuid          REFERENCES cashier_shifts(id),
  cashier_id          uuid          REFERENCES users(id),
  customer_id         uuid          REFERENCES customers(id),
  order_type          text          NOT NULL CHECK (order_type IN (
                        'dine_in', 'takeaway', 'delivery', 'marketplace')),
  status              text          NOT NULL DEFAULT 'open' CHECK (status IN (
                        'open',             -- POS: keranjang aktif / hold
                        'pending_payment',  -- online: belum dibayar pembeli
                        'confirmed',        -- diterima / siap diproses
                        'preparing',
                        'ready',
                        'shipped',          -- marketplace: dikirim / food: diambil driver
                        'completed',
                        'cancelled',
                        'returned',
                        'voided')),
  payment_status      text          NOT NULL DEFAULT 'unpaid'
                      CHECK (payment_status IN ('unpaid', 'partial', 'paid', 'refunded', 'partially_refunded')),
  table_no            text,
  guest_count         smallint,
  held_at             timestamptz,                     -- non-NULL = hold order
  hold_label          text,
  subtotal            numeric(14,2) NOT NULL DEFAULT 0,
  discount_total      numeric(14,2) NOT NULL DEFAULT 0,
  service_charge      numeric(14,2) NOT NULL DEFAULT 0,
  tax_total           numeric(14,2) NOT NULL DEFAULT 0,
  rounding            numeric(14,2) NOT NULL DEFAULT 0,
  total               numeric(14,2) NOT NULL DEFAULT 0,
  -- komponen biaya channel online (untuk laba kotor & rekonsiliasi)
  platform_commission numeric(14,2) NOT NULL DEFAULT 0,
  platform_other_fees numeric(14,2) NOT NULL DEFAULT 0,
  shipping_fee        numeric(14,2) NOT NULL DEFAULT 0,
  merchant_promo      numeric(14,2) NOT NULL DEFAULT 0,   -- promo ditanggung merchant
  platform_promo      numeric(14,2) NOT NULL DEFAULT 0,   -- promo ditanggung platform
  expected_payout     numeric(14,2),                      -- perkiraan dana cair
  customer_name       text,
  customer_phone      text,
  note                text,
  pickup_eta          timestamptz,                        -- food delivery
  ship_by             timestamptz,                        -- marketplace: batas kirim
  external_status     text,                               -- status mentah dari platform
  external_updated_at timestamptz,                        -- untuk menolak event usang
  raw_payload         jsonb,
  accepted_at         timestamptz,
  completed_at        timestamptz,
  cancelled_at        timestamptz,
  cancel_reason       text,
  voided_by           uuid          REFERENCES users(id),
  created_at          timestamptz   NOT NULL DEFAULT now(),
  updated_at          timestamptz   NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, order_no),
  UNIQUE (channel_account_id, external_order_id),
  UNIQUE (device_id, client_txn_id)
);
CREATE INDEX idx_orders_outlet_time ON sales_orders (outlet_id, created_at DESC);
CREATE INDEX idx_orders_channel_status ON sales_orders (channel_account_id, status);
CREATE INDEX idx_orders_shift ON sales_orders (shift_id) WHERE shift_id IS NOT NULL;
CREATE INDEX idx_orders_held ON sales_orders (outlet_id) WHERE held_at IS NOT NULL AND status = 'open';
CREATE INDEX idx_orders_active_online ON sales_orders (outlet_id, status)
  WHERE status IN ('pending_payment', 'confirmed', 'preparing', 'ready');
CREATE TRIGGER trg_orders_updated BEFORE UPDATE ON sales_orders
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- order_items & modifiers
-- -----------------------------------------------------------------------------
CREATE TABLE order_items (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id           uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  order_id            uuid          NOT NULL REFERENCES sales_orders(id) ON DELETE CASCADE,
  line_no             smallint      NOT NULL,
  variant_id          uuid          REFERENCES product_variants(id),  -- NULL jika item channel belum terpetakan
  channel_listing_id  uuid          REFERENCES channel_listings(id),
  name_snapshot       text          NOT NULL,
  qty                 numeric(14,3) NOT NULL CHECK (qty > 0),
  unit_price          numeric(14,2) NOT NULL CHECK (unit_price >= 0),
  modifier_total      numeric(14,2) NOT NULL DEFAULT 0,
  discount            numeric(14,2) NOT NULL DEFAULT 0 CHECK (discount >= 0),
  line_total          numeric(14,2) NOT NULL,
  unit_cost_snapshot  numeric(14,4) NOT NULL DEFAULT 0,   -- HPP saat terjual
  is_unmapped         boolean       NOT NULL DEFAULT false,
  kitchen_status      text          CHECK (kitchen_status IN ('queued', 'cooking', 'done')),
  note                text,
  UNIQUE (order_id, line_no)
);
CREATE INDEX idx_order_items_variant ON order_items (variant_id);

CREATE TABLE order_item_modifiers (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id       uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  order_item_id   uuid          NOT NULL REFERENCES order_items(id) ON DELETE CASCADE,
  modifier_id     uuid          REFERENCES modifiers(id),
  name_snapshot   text          NOT NULL,
  qty             smallint      NOT NULL DEFAULT 1 CHECK (qty > 0),
  price_delta     numeric(14,2) NOT NULL DEFAULT 0
);
CREATE INDEX idx_oim_item ON order_item_modifiers (order_item_id);

-- -----------------------------------------------------------------------------
-- split bill
-- -----------------------------------------------------------------------------
CREATE TABLE bill_splits (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id   uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  order_id    uuid          NOT NULL REFERENCES sales_orders(id) ON DELETE CASCADE,
  label       text          NOT NULL,               -- "Bill 1", "Andi"
  split_type  text          NOT NULL CHECK (split_type IN ('by_item', 'equal', 'by_amount')),
  amount      numeric(14,2) NOT NULL CHECK (amount >= 0),
  status      text          NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'paid')),
  created_at  timestamptz   NOT NULL DEFAULT now()
);
CREATE INDEX idx_bill_splits_order ON bill_splits (order_id);

CREATE TABLE bill_split_items (
  bill_split_id  uuid          NOT NULL REFERENCES bill_splits(id) ON DELETE CASCADE,
  order_item_id  uuid          NOT NULL REFERENCES order_items(id) ON DELETE CASCADE,
  tenant_id      uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  qty            numeric(14,3) NOT NULL CHECK (qty > 0),
  PRIMARY KEY (bill_split_id, order_item_id)
);

-- -----------------------------------------------------------------------------
-- payments
-- -----------------------------------------------------------------------------
CREATE TABLE payments (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id       uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  order_id        uuid          NOT NULL REFERENCES sales_orders(id),
  bill_split_id   uuid          REFERENCES bill_splits(id),
  shift_id        uuid          REFERENCES cashier_shifts(id),
  client_payment_id uuid,                               -- idempotensi dari perangkat
  method          text          NOT NULL CHECK (method IN (
                    'cash', 'qris_dynamic', 'qris_static', 'edc', 'ewallet', 'bank_transfer', 'platform')),
  provider        text,                                 -- 'xendit', 'midtrans', 'bca_edc', 'ovo', ...
  amount          numeric(14,2) NOT NULL CHECK (amount > 0),
  tendered        numeric(14,2),                        -- tunai diterima
  change_amount   numeric(14,2),
  mdr_fee         numeric(14,2) NOT NULL DEFAULT 0,
  pg_reference    text,                                 -- id transaksi payment gateway
  qr_string       text,                                 -- payload QRIS dinamis
  card_last4      char(4),
  approval_code   text,
  status          text          NOT NULL DEFAULT 'pending'
                  CHECK (status IN ('pending', 'paid', 'failed', 'expired', 'cancelled', 'refunded')),
  expires_at      timestamptz,
  paid_at         timestamptz,
  raw_callback    jsonb,
  created_at      timestamptz   NOT NULL DEFAULT now(),
  updated_at      timestamptz   NOT NULL DEFAULT now(),
  UNIQUE (provider, pg_reference),
  UNIQUE (order_id, client_payment_id)
);
CREATE INDEX idx_payments_order ON payments (order_id);
CREATE INDEX idx_payments_shift_method ON payments (shift_id, method) WHERE status = 'paid';
CREATE INDEX idx_payments_pending ON payments (expires_at) WHERE status = 'pending';
CREATE TRIGGER trg_payments_updated BEFORE UPDATE ON payments
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- refunds
-- -----------------------------------------------------------------------------
CREATE TABLE refunds (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  order_id      uuid          NOT NULL REFERENCES sales_orders(id),
  payment_id    uuid          REFERENCES payments(id),
  shift_id      uuid          REFERENCES cashier_shifts(id),
  amount        numeric(14,2) NOT NULL CHECK (amount > 0),
  method        text          NOT NULL,
  restock       boolean       NOT NULL DEFAULT true,
  reason        text          NOT NULL,
  approved_by   uuid          NOT NULL REFERENCES users(id),   -- PIN supervisor
  created_by    uuid          NOT NULL REFERENCES users(id),
  created_at    timestamptz   NOT NULL DEFAULT now()
);

CREATE TABLE refund_lines (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id      uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  refund_id      uuid          NOT NULL REFERENCES refunds(id) ON DELETE CASCADE,
  order_item_id  uuid          NOT NULL REFERENCES order_items(id),
  qty            numeric(14,3) NOT NULL CHECK (qty > 0),
  amount         numeric(14,2) NOT NULL CHECK (amount >= 0)
);

-- -----------------------------------------------------------------------------
-- shipments (marketplace)
-- -----------------------------------------------------------------------------
CREATE TABLE shipments (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id         uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  order_id          uuid        NOT NULL UNIQUE REFERENCES sales_orders(id),
  courier           text,
  service_type      text,
  tracking_no       text,
  external_package_id text,
  label_url         text,
  label_printed_at  timestamptz,
  status            text        NOT NULL DEFAULT 'pending' CHECK (status IN (
                      'pending', 'arranged', 'label_ready', 'picked_up', 'in_transit',
                      'delivered', 'failed', 'returned')),
  pickup_mode       text        CHECK (pickup_mode IN ('pickup', 'dropoff')),
  shipped_at        timestamptz,
  delivered_at      timestamptz,
  created_at        timestamptz NOT NULL DEFAULT now(),
  updated_at        timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_shipments_tracking ON shipments (tracking_no) WHERE tracking_no IS NOT NULL;
CREATE TRIGGER trg_shipments_updated BEFORE UPDATE ON shipments
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- stock_reservations
-- -----------------------------------------------------------------------------
CREATE TABLE stock_reservations (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  order_id      uuid          NOT NULL REFERENCES sales_orders(id),
  order_item_id uuid          REFERENCES order_items(id),
  location_id   uuid          NOT NULL,
  variant_id    uuid          NOT NULL,
  qty           numeric(14,3) NOT NULL CHECK (qty > 0),
  status        text          NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'consumed', 'released')),
  expires_at    timestamptz,
  created_at    timestamptz   NOT NULL DEFAULT now(),
  resolved_at   timestamptz,
  FOREIGN KEY (location_id, variant_id) REFERENCES stock_levels (location_id, variant_id)
);
CREATE INDEX idx_reservations_order ON stock_reservations (order_id);
CREATE INDEX idx_reservations_expiry ON stock_reservations (expires_at) WHERE status = 'active';
CREATE INDEX idx_reservations_stock ON stock_reservations (location_id, variant_id) WHERE status = 'active';

COMMIT;
