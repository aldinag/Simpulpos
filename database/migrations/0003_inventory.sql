-- =============================================================================
-- 0003_inventory.sql
-- Stock level, ledger (partisi bulanan), opname, transfer, supplier & pembelian.
-- Reservasi stok ada di 0005 (butuh sales_orders).
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- stock_levels: snapshot cepat per lokasi × varian
-- -----------------------------------------------------------------------------
CREATE TABLE stock_levels (
  location_id     uuid          NOT NULL REFERENCES locations(id),
  variant_id      uuid          NOT NULL REFERENCES product_variants(id),
  tenant_id       uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  on_hand         numeric(14,3) NOT NULL DEFAULT 0,   -- boleh negatif (konflik offline) → alert
  reserved        numeric(14,3) NOT NULL DEFAULT 0 CHECK (reserved >= 0),
  safety_buffer   numeric(14,3) NOT NULL DEFAULT 0 CHECK (safety_buffer >= 0),
  reorder_point   numeric(14,3),
  reorder_qty     numeric(14,3),
  version         bigint        NOT NULL DEFAULT 0,
  updated_at      timestamptz   NOT NULL DEFAULT now(),
  PRIMARY KEY (location_id, variant_id)
);
CREATE INDEX idx_stock_levels_variant ON stock_levels (variant_id);
CREATE INDEX idx_stock_levels_low ON stock_levels (tenant_id)
  WHERE reorder_point IS NOT NULL AND on_hand - reserved <= reorder_point;

-- -----------------------------------------------------------------------------
-- stock_movements: ledger append-only, partisi RANGE per bulan
-- -----------------------------------------------------------------------------
CREATE TABLE stock_movements (
  id            uuid          NOT NULL DEFAULT gen_random_uuid(),
  tenant_id     uuid          NOT NULL DEFAULT current_tenant_id(),
  location_id   uuid          NOT NULL,
  variant_id    uuid          NOT NULL,
  qty           numeric(14,3) NOT NULL CHECK (qty <> 0),   -- + masuk, − keluar
  type          text          NOT NULL CHECK (type IN (
                  'opening', 'sale', 'consumption', 'purchase', 'adjustment', 'waste',
                  'transfer_out', 'transfer_in', 'opname', 'return', 'void')),
  unit_cost     numeric(14,4) NOT NULL DEFAULT 0,
  on_hand_after numeric(14,3) NOT NULL,                     -- saldo berjalan untuk kartu stok
  ref_type      text,                                       -- 'sales_order', 'stock_transfer', ...
  ref_id        uuid,
  note          text,
  created_by    uuid,
  created_at    timestamptz   NOT NULL DEFAULT now(),
  PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);

-- partisi default menampung data di luar rentang; job bulanan membuat partisi baru
CREATE TABLE stock_movements_default PARTITION OF stock_movements DEFAULT;

CREATE INDEX idx_movements_card ON stock_movements (variant_id, location_id, created_at);
CREATE INDEX idx_movements_ref  ON stock_movements (ref_type, ref_id);
CREATE INDEX idx_movements_tenant_time ON stock_movements (tenant_id, created_at);

-- Fungsi pembuat partisi bulanan, contoh: SELECT create_stock_movement_partition('2027-01-01');
CREATE OR REPLACE FUNCTION create_stock_movement_partition(p_month date) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
  v_start date := date_trunc('month', p_month)::date;
  v_end   date := (date_trunc('month', p_month) + interval '1 month')::date;
  v_name  text := format('stock_movements_%s', to_char(v_start, 'YYYYMM'));
BEGIN
  EXECUTE format(
    'CREATE TABLE IF NOT EXISTS %I PARTITION OF stock_movements FOR VALUES FROM (%L) TO (%L)',
    v_name, v_start, v_end);
END;
$$;

-- -----------------------------------------------------------------------------
-- suppliers, purchase_orders, goods_receipts
-- -----------------------------------------------------------------------------
CREATE TABLE suppliers (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  name          text        NOT NULL,
  contact_name  text,
  phone         text,
  email         citext,
  address       text,
  payment_terms_days int    NOT NULL DEFAULT 0,
  archived_at   timestamptz,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now()
);
CREATE TRIGGER trg_suppliers_updated BEFORE UPDATE ON suppliers
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE purchase_orders (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id       uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  po_no           text          NOT NULL,
  supplier_id     uuid          NOT NULL REFERENCES suppliers(id),
  location_id     uuid          NOT NULL REFERENCES locations(id),
  status          text          NOT NULL DEFAULT 'draft'
                  CHECK (status IN ('draft', 'sent', 'partially_received', 'received', 'cancelled')),
  expected_at     date,
  total           numeric(14,2) NOT NULL DEFAULT 0,
  note            text,
  created_by      uuid          REFERENCES users(id),
  created_at      timestamptz   NOT NULL DEFAULT now(),
  updated_at      timestamptz   NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, po_no)
);
CREATE TRIGGER trg_po_updated BEFORE UPDATE ON purchase_orders
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE purchase_order_lines (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  po_id         uuid          NOT NULL REFERENCES purchase_orders(id) ON DELETE CASCADE,
  variant_id    uuid          NOT NULL REFERENCES product_variants(id),
  uom           text          NOT NULL,
  qty           numeric(14,3) NOT NULL CHECK (qty > 0),
  unit_price    numeric(14,2) NOT NULL CHECK (unit_price >= 0),
  qty_received  numeric(14,3) NOT NULL DEFAULT 0
);
CREATE INDEX idx_po_lines_po ON purchase_order_lines (po_id);

CREATE TABLE goods_receipts (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  receipt_no    text        NOT NULL,
  po_id         uuid        REFERENCES purchase_orders(id),     -- NULL = penerimaan tanpa PO
  supplier_id   uuid        REFERENCES suppliers(id),
  location_id   uuid        NOT NULL REFERENCES locations(id),
  status        text        NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'posted', 'cancelled')),
  invoice_no    text,
  received_at   timestamptz NOT NULL DEFAULT now(),
  posted_at     timestamptz,
  created_by    uuid        REFERENCES users(id),
  created_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, receipt_no)
);

CREATE TABLE goods_receipt_lines (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  receipt_id    uuid          NOT NULL REFERENCES goods_receipts(id) ON DELETE CASCADE,
  po_line_id    uuid          REFERENCES purchase_order_lines(id),
  variant_id    uuid          NOT NULL REFERENCES product_variants(id),
  uom           text          NOT NULL,
  qty           numeric(14,3) NOT NULL CHECK (qty > 0),
  qty_stock_uom numeric(14,3) NOT NULL CHECK (qty_stock_uom > 0),  -- setelah konversi
  unit_cost     numeric(14,4) NOT NULL CHECK (unit_cost >= 0),     -- per satuan stok
  expiry_date   date
);
CREATE INDEX idx_gr_lines_receipt ON goods_receipt_lines (receipt_id);

-- -----------------------------------------------------------------------------
-- stock_opnames
-- -----------------------------------------------------------------------------
CREATE TABLE stock_opnames (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  opname_no     text        NOT NULL,
  location_id   uuid        NOT NULL REFERENCES locations(id),
  scope         text        NOT NULL DEFAULT 'full' CHECK (scope IN ('full', 'category', 'selected')),
  category_id   uuid        REFERENCES categories(id),
  status        text        NOT NULL DEFAULT 'draft'
                CHECK (status IN ('draft', 'counting', 'review', 'posted', 'cancelled')),
  freeze_sales  boolean     NOT NULL DEFAULT false,
  started_at    timestamptz,
  posted_at     timestamptz,
  created_by    uuid        REFERENCES users(id),
  approved_by   uuid        REFERENCES users(id),
  note          text,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, opname_no)
);
CREATE TRIGGER trg_opnames_updated BEFORE UPDATE ON stock_opnames
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE stock_opname_lines (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  opname_id     uuid          NOT NULL REFERENCES stock_opnames(id) ON DELETE CASCADE,
  variant_id    uuid          NOT NULL REFERENCES product_variants(id),
  system_qty    numeric(14,3) NOT NULL,          -- snapshot saat mulai hitung
  counted_qty   numeric(14,3),
  variance      numeric(14,3) GENERATED ALWAYS AS (counted_qty - system_qty) STORED,
  counted_by    uuid          REFERENCES users(id),
  counted_at    timestamptz,
  note          text,
  UNIQUE (opname_id, variant_id)
);

-- -----------------------------------------------------------------------------
-- stock_transfers
-- -----------------------------------------------------------------------------
CREATE TABLE stock_transfers (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id         uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  transfer_no       text        NOT NULL,
  from_location_id  uuid        NOT NULL REFERENCES locations(id),
  to_location_id    uuid        NOT NULL REFERENCES locations(id),
  status            text        NOT NULL DEFAULT 'draft'
                    CHECK (status IN ('draft', 'in_transit', 'received', 'cancelled')),
  sent_at           timestamptz,
  received_at       timestamptz,
  created_by        uuid        REFERENCES users(id),
  received_by       uuid        REFERENCES users(id),
  note              text,
  created_at        timestamptz NOT NULL DEFAULT now(),
  updated_at        timestamptz NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, transfer_no),
  CHECK (from_location_id <> to_location_id)
);
CREATE TRIGGER trg_transfers_updated BEFORE UPDATE ON stock_transfers
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE stock_transfer_lines (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  transfer_id   uuid          NOT NULL REFERENCES stock_transfers(id) ON DELETE CASCADE,
  variant_id    uuid          NOT NULL REFERENCES product_variants(id),
  qty_sent      numeric(14,3) NOT NULL CHECK (qty_sent > 0),
  qty_received  numeric(14,3) CHECK (qty_received >= 0),
  unit_cost     numeric(14,4) NOT NULL DEFAULT 0,
  note          text,
  UNIQUE (transfer_id, variant_id)
);

COMMIT;
