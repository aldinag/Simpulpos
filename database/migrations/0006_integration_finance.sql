-- =============================================================================
-- 0006_integration_finance.sql
-- Webhook inbox, outbox, sync jobs, notifikasi, settlement & rekonsiliasi.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- webhook_inbox: payload mentah dari platform (bisa di-replay)
-- -----------------------------------------------------------------------------
CREATE TABLE webhook_inbox (
  id                  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id           uuid,                 -- diisi setelah channel account teridentifikasi
  channel             text        NOT NULL,
  channel_account_id  uuid        REFERENCES channel_accounts(id),
  event_type          text,
  external_event_id   text,                 -- jika platform menyediakan ID event
  dedupe_key          text        NOT NULL, -- external_event_id atau sha256(body)
  raw_headers         jsonb       NOT NULL,
  raw_payload         jsonb       NOT NULL,
  signature_valid     boolean     NOT NULL,
  status              text        NOT NULL DEFAULT 'received'
                      CHECK (status IN ('received', 'processing', 'processed', 'failed', 'ignored')),
  attempts            int         NOT NULL DEFAULT 0,
  last_error          text,
  received_at         timestamptz NOT NULL DEFAULT now(),
  processed_at        timestamptz,
  UNIQUE (channel, dedupe_key)
);
CREATE INDEX idx_inbox_pending ON webhook_inbox (received_at) WHERE status IN ('received', 'failed');
CREATE INDEX idx_inbox_account ON webhook_inbox (channel_account_id, received_at DESC);

-- -----------------------------------------------------------------------------
-- outbox_events: transactional outbox
-- -----------------------------------------------------------------------------
CREATE TABLE outbox_events (
  id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id       uuid        NOT NULL,
  aggregate_type  text        NOT NULL,          -- 'stock', 'order', 'catalog', 'menu'
  aggregate_id    uuid        NOT NULL,
  event_type      text        NOT NULL,          -- 'stock.changed', 'order.created', ...
  payload         jsonb       NOT NULL DEFAULT '{}',
  created_at      timestamptz NOT NULL DEFAULT now(),
  published_at    timestamptz
);
CREATE INDEX idx_outbox_unpublished ON outbox_events (id) WHERE published_at IS NULL;

-- -----------------------------------------------------------------------------
-- sync_jobs: jejak setiap push ke channel (stok, harga, ketersediaan, status)
-- -----------------------------------------------------------------------------
CREATE TABLE sync_jobs (
  id                  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id           uuid        NOT NULL,
  channel_account_id  uuid        NOT NULL REFERENCES channel_accounts(id),
  channel_listing_id  uuid        REFERENCES channel_listings(id),
  order_id            uuid        REFERENCES sales_orders(id),
  job_type            text        NOT NULL CHECK (job_type IN (
                        'stock', 'price', 'availability', 'order_status', 'shipment',
                        'catalog', 'order_pull', 'stock_reconcile', 'settlement_pull')),
  priority            smallint    NOT NULL DEFAULT 5,   -- 1 tertinggi
  payload             jsonb       NOT NULL DEFAULT '{}',
  source_version      bigint,
  status              text        NOT NULL DEFAULT 'queued'
                      CHECK (status IN ('queued', 'running', 'succeeded', 'failed', 'skipped', 'dead')),
  attempts            int         NOT NULL DEFAULT 0,
  next_attempt_at     timestamptz NOT NULL DEFAULT now(),
  request_body        jsonb,
  response_body       jsonb,
  http_status         int,
  last_error          text,
  created_at          timestamptz NOT NULL DEFAULT now(),
  finished_at         timestamptz
);
CREATE INDEX idx_sync_jobs_queue ON sync_jobs (priority, next_attempt_at) WHERE status IN ('queued', 'failed');
CREATE INDEX idx_sync_jobs_listing ON sync_jobs (channel_listing_id, created_at DESC);
CREATE INDEX idx_sync_jobs_dead ON sync_jobs (channel_account_id) WHERE status = 'dead';

-- -----------------------------------------------------------------------------
-- notifications (stok menipis, error sinkron, selisih kas, token kedaluwarsa)
-- -----------------------------------------------------------------------------
CREATE TABLE notifications (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  outlet_id     uuid        REFERENCES outlets(id),
  user_id       uuid        REFERENCES users(id),     -- NULL = semua yang berhak
  type          text        NOT NULL,                 -- 'stock.low', 'sync.error', 'shift.variance', ...
  severity      text        NOT NULL DEFAULT 'info' CHECK (severity IN ('info', 'warning', 'critical')),
  title         text        NOT NULL,
  body          text,
  entity_type   text,
  entity_id     uuid,
  channels      text[]      NOT NULL DEFAULT '{in_app}',   -- in_app, push, whatsapp, email
  read_at       timestamptz,
  created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_notifications_inbox ON notifications (tenant_id, user_id, created_at DESC);

-- -----------------------------------------------------------------------------
-- receipt_deliveries (struk digital WA/Email)
-- -----------------------------------------------------------------------------
CREATE TABLE receipt_deliveries (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id       uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  order_id        uuid        NOT NULL REFERENCES sales_orders(id),
  medium          text        NOT NULL CHECK (medium IN ('whatsapp', 'email')),
  destination     text        NOT NULL,
  public_token    text        NOT NULL UNIQUE,   -- untuk link struk publik
  provider_msg_id text,
  status          text        NOT NULL DEFAULT 'queued'
                  CHECK (status IN ('queued', 'sent', 'delivered', 'read', 'failed')),
  error           text,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE TRIGGER trg_receipt_deliveries_updated BEFORE UPDATE ON receipt_deliveries
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- settlements & settlement_lines (pencairan dana dari platform)
-- -----------------------------------------------------------------------------
CREATE TABLE settlements (
  id                      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id               uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  channel_account_id      uuid          NOT NULL REFERENCES channel_accounts(id),
  external_settlement_id  text          NOT NULL,
  period_start            date          NOT NULL,
  period_end              date          NOT NULL,
  gross_amount            numeric(14,2) NOT NULL DEFAULT 0,
  commission              numeric(14,2) NOT NULL DEFAULT 0,
  shipping_fee            numeric(14,2) NOT NULL DEFAULT 0,
  ads_fee                 numeric(14,2) NOT NULL DEFAULT 0,
  promo_cost              numeric(14,2) NOT NULL DEFAULT 0,
  other_fees              numeric(14,2) NOT NULL DEFAULT 0,
  adjustments             numeric(14,2) NOT NULL DEFAULT 0,
  net_payout              numeric(14,2) NOT NULL,
  payout_date             date,
  bank_received_amount    numeric(14,2),
  bank_received_at        date,
  bank_reference          text,
  match_status            text          NOT NULL DEFAULT 'pending'
                          CHECK (match_status IN ('pending', 'matched', 'partial', 'mismatch', 'reviewed')),
  reviewed_by             uuid          REFERENCES users(id),
  reviewed_at             timestamptz,
  note                    text,
  raw_payload             jsonb,
  created_at              timestamptz   NOT NULL DEFAULT now(),
  updated_at              timestamptz   NOT NULL DEFAULT now(),
  UNIQUE (channel_account_id, external_settlement_id),
  CHECK (period_end >= period_start)
);
CREATE INDEX idx_settlements_status ON settlements (tenant_id, match_status);
CREATE TRIGGER trg_settlements_updated BEFORE UPDATE ON settlements
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE settlement_lines (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id           uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  settlement_id       uuid          NOT NULL REFERENCES settlements(id) ON DELETE CASCADE,
  external_order_id   text,
  order_id            uuid          REFERENCES sales_orders(id),
  line_type           text          NOT NULL DEFAULT 'order'
                      CHECK (line_type IN ('order', 'refund', 'adjustment', 'fee', 'ads')),
  gross_amount        numeric(14,2) NOT NULL DEFAULT 0,
  fees                numeric(14,2) NOT NULL DEFAULT 0,
  net_amount          numeric(14,2) NOT NULL,
  expected_net        numeric(14,2),                      -- dari sales_orders.expected_payout
  difference          numeric(14,2) GENERATED ALWAYS AS (net_amount - expected_net) STORED,
  match_status        text          NOT NULL DEFAULT 'pending'
                      CHECK (match_status IN ('pending', 'matched', 'mismatch', 'unmatched', 'reviewed')),
  note                text
);
CREATE INDEX idx_settlement_lines_settlement ON settlement_lines (settlement_id);
CREATE INDEX idx_settlement_lines_order ON settlement_lines (order_id);
CREATE INDEX idx_settlement_lines_ext ON settlement_lines (external_order_id);

COMMIT;
