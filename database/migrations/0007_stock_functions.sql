-- =============================================================================
-- 0007_stock_functions.sql
-- Fungsi inti stok: catat pergerakan, reservasi atomik, konsumsi, rilis,
-- kuantitas jual (bundle & resep), dan qty yang dipublikasikan ke channel.
-- Semua fungsi menulis outbox 'stock.changed' dalam transaksi yang sama.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- record_stock_movement
-- Satu-satunya pintu untuk mengubah on_hand. Mengunci baris stock_levels,
-- memperbarui HPP rata-rata (untuk pemasukan berbiaya), menulis ledger & outbox.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION record_stock_movement(
  p_location_id uuid,
  p_variant_id  uuid,
  p_qty         numeric,
  p_type        text,
  p_unit_cost   numeric DEFAULT NULL,   -- wajib untuk purchase/opening/transfer_in
  p_ref_type    text    DEFAULT NULL,
  p_ref_id      uuid    DEFAULT NULL,
  p_note        text    DEFAULT NULL,
  p_user_id     uuid    DEFAULT NULL
) RETURNS numeric   -- on_hand setelah pergerakan
LANGUAGE plpgsql AS $$
DECLARE
  v_tenant      uuid;
  v_on_hand     numeric;
  v_total_qty   numeric;
  v_avg_cost    numeric;
  v_cost        numeric;
BEGIN
  IF p_qty = 0 THEN
    RAISE EXCEPTION 'qty tidak boleh 0';
  END IF;

  SELECT tenant_id, avg_cost INTO v_tenant, v_avg_cost
  FROM product_variants WHERE id = p_variant_id
  FOR UPDATE;                                     -- serialisasi update avg_cost
  IF v_tenant IS NULL THEN
    RAISE EXCEPTION 'varian % tidak ditemukan', p_variant_id;
  END IF;

  -- pastikan baris stock_levels ada
  INSERT INTO stock_levels (location_id, variant_id, tenant_id)
  VALUES (p_location_id, p_variant_id, v_tenant)
  ON CONFLICT (location_id, variant_id) DO NOTHING;

  -- HPP rata-rata bergerak untuk pemasukan berbiaya
  IF p_qty > 0 AND p_type IN ('purchase', 'opening', 'transfer_in') AND p_unit_cost IS NOT NULL THEN
    SELECT COALESCE(SUM(GREATEST(on_hand, 0)), 0) INTO v_total_qty
    FROM stock_levels WHERE variant_id = p_variant_id;

    IF v_total_qty <= 0 THEN
      v_avg_cost := p_unit_cost;
    ELSE
      v_avg_cost := (v_total_qty * v_avg_cost + p_qty * p_unit_cost) / (v_total_qty + p_qty);
    END IF;

    UPDATE product_variants SET avg_cost = round(v_avg_cost, 4) WHERE id = p_variant_id;
  END IF;

  v_cost := COALESCE(p_unit_cost, v_avg_cost);

  UPDATE stock_levels
  SET    on_hand    = on_hand + p_qty,
         version    = version + 1,
         updated_at = now()
  WHERE  location_id = p_location_id AND variant_id = p_variant_id
  RETURNING on_hand INTO v_on_hand;

  INSERT INTO stock_movements
    (tenant_id, location_id, variant_id, qty, type, unit_cost, on_hand_after,
     ref_type, ref_id, note, created_by)
  VALUES
    (v_tenant, p_location_id, p_variant_id, p_qty, p_type, v_cost, v_on_hand,
     p_ref_type, p_ref_id, p_note, p_user_id);

  INSERT INTO outbox_events (tenant_id, aggregate_type, aggregate_id, event_type, payload)
  VALUES (v_tenant, 'stock', p_variant_id, 'stock.changed',
          jsonb_build_object('location_id', p_location_id, 'variant_id', p_variant_id,
                             'on_hand', v_on_hand, 'reason', p_type,
                             'negative', v_on_hand < 0));

  RETURN v_on_hand;
END;
$$;

-- -----------------------------------------------------------------------------
-- reserve_stock: decrement atomik tanpa lock eksplisit.
-- Mengembalikan id reservasi, atau NULL jika stok tidak cukup.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION reserve_stock(
  p_order_id      uuid,
  p_location_id   uuid,
  p_variant_id    uuid,
  p_qty           numeric,
  p_ttl           interval DEFAULT NULL,
  p_order_item_id uuid     DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql AS $$
DECLARE
  v_tenant uuid;
  v_id     uuid;
BEGIN
  IF p_qty <= 0 THEN
    RAISE EXCEPTION 'qty reservasi harus > 0';
  END IF;

  UPDATE stock_levels
  SET    reserved   = reserved + p_qty,
         version    = version + 1,
         updated_at = now()
  WHERE  location_id = p_location_id
    AND  variant_id  = p_variant_id
    AND  (on_hand - reserved) >= p_qty
  RETURNING tenant_id INTO v_tenant;

  IF NOT FOUND THEN
    RETURN NULL;                                  -- stok tidak cukup
  END IF;

  INSERT INTO stock_reservations
    (tenant_id, order_id, order_item_id, location_id, variant_id, qty, expires_at)
  VALUES
    (v_tenant, p_order_id, p_order_item_id, p_location_id, p_variant_id, p_qty,
     CASE WHEN p_ttl IS NULL THEN NULL ELSE now() + p_ttl END)
  RETURNING id INTO v_id;

  INSERT INTO outbox_events (tenant_id, aggregate_type, aggregate_id, event_type, payload)
  VALUES (v_tenant, 'stock', p_variant_id, 'stock.changed',
          jsonb_build_object('location_id', p_location_id, 'variant_id', p_variant_id,
                             'reason', 'reserve', 'order_id', p_order_id));
  RETURN v_id;
END;
$$;

-- -----------------------------------------------------------------------------
-- consume_reservation: pesanan dikirim/diambil → potong on_hand & reserved.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION consume_reservation(
  p_reservation_id uuid,
  p_user_id        uuid DEFAULT NULL
) RETURNS boolean
LANGUAGE plpgsql AS $$
DECLARE
  r stock_reservations%ROWTYPE;
BEGIN
  UPDATE stock_reservations
  SET    status = 'consumed', resolved_at = now()
  WHERE  id = p_reservation_id AND status = 'active'
  RETURNING * INTO r;

  IF NOT FOUND THEN
    RETURN false;                                 -- sudah diproses (idempoten)
  END IF;

  UPDATE stock_levels
  SET    reserved = reserved - r.qty
  WHERE  location_id = r.location_id AND variant_id = r.variant_id;

  PERFORM record_stock_movement(r.location_id, r.variant_id, -r.qty, 'sale',
                                NULL, 'sales_order', r.order_id, NULL, p_user_id);
  RETURN true;
END;
$$;

-- -----------------------------------------------------------------------------
-- release_reservation: pesanan batal / kedaluwarsa.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION release_reservation(p_reservation_id uuid)
RETURNS boolean
LANGUAGE plpgsql AS $$
DECLARE
  r stock_reservations%ROWTYPE;
BEGIN
  UPDATE stock_reservations
  SET    status = 'released', resolved_at = now()
  WHERE  id = p_reservation_id AND status = 'active'
  RETURNING * INTO r;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  UPDATE stock_levels
  SET    reserved   = reserved - r.qty,
         version    = version + 1,
         updated_at = now()
  WHERE  location_id = r.location_id AND variant_id = r.variant_id;

  INSERT INTO outbox_events (tenant_id, aggregate_type, aggregate_id, event_type, payload)
  VALUES (r.tenant_id, 'stock', r.variant_id, 'stock.changed',
          jsonb_build_object('location_id', r.location_id, 'variant_id', r.variant_id,
                             'reason', 'release', 'order_id', r.order_id));
  RETURN true;
END;
$$;

-- Job berkala (setiap 1 menit): lepas reservasi yang lewat TTL.
CREATE OR REPLACE FUNCTION release_expired_reservations(p_limit int DEFAULT 500)
RETURNS int
LANGUAGE plpgsql AS $$
DECLARE
  v_id    uuid;
  v_count int := 0;
BEGIN
  FOR v_id IN
    SELECT id FROM stock_reservations
    WHERE status = 'active' AND expires_at < now()
    ORDER BY expires_at
    LIMIT p_limit
    FOR UPDATE SKIP LOCKED
  LOOP
    IF release_reservation(v_id) THEN
      v_count := v_count + 1;
    END IF;
  END LOOP;
  RETURN v_count;
END;
$$;

-- -----------------------------------------------------------------------------
-- sellable_qty: qty yang bisa dijual untuk satu varian di satu lokasi.
--   goods/ingredient (track_stock) → on_hand − reserved
--   bundle                         → min(floor(avail_komponen / qty))
--   menu dengan resep              → min(floor(avail_bahan / (qty × (1+waste))))
--   tidak dilacak / tanpa resep    → NULL (tak terbatas)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION sellable_qty(p_variant_id uuid, p_location_id uuid)
RETURNS numeric
LANGUAGE plpgsql STABLE AS $$
DECLARE
  v_type  text;
  v_track boolean;
  v_qty   numeric;
BEGIN
  SELECT item_type, track_stock INTO v_type, v_track
  FROM product_variants WHERE id = p_variant_id;

  IF v_type = 'bundle' THEN
    SELECT MIN(floor(COALESCE(sl.on_hand - sl.reserved, 0) / bc.qty))
    INTO v_qty
    FROM bundle_components bc
    LEFT JOIN stock_levels sl
      ON sl.variant_id = bc.component_variant_id AND sl.location_id = p_location_id
    WHERE bc.bundle_variant_id = p_variant_id;
    RETURN GREATEST(v_qty, 0);
  END IF;

  IF v_type = 'menu' AND EXISTS (SELECT 1 FROM recipe_lines WHERE menu_variant_id = p_variant_id) THEN
    SELECT MIN(floor(COALESCE(sl.on_hand - sl.reserved, 0)
                     / (rl.qty * (1 + rl.waste_pct / 100))))
    INTO v_qty
    FROM recipe_lines rl
    LEFT JOIN stock_levels sl
      ON sl.variant_id = rl.ingredient_variant_id AND sl.location_id = p_location_id
    WHERE rl.menu_variant_id = p_variant_id;
    RETURN GREATEST(v_qty, 0);
  END IF;

  IF NOT v_track THEN
    RETURN NULL;
  END IF;

  SELECT on_hand - reserved INTO v_qty
  FROM stock_levels
  WHERE variant_id = p_variant_id AND location_id = p_location_id;
  RETURN GREATEST(COALESCE(v_qty, 0), 0);
END;
$$;

-- -----------------------------------------------------------------------------
-- consume_recipe: potong bahan baku untuk menu yang terjual (termasuk modifier).
-- Dipanggil saat pesanan F&B mulai disiapkan / dibayar di POS.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION consume_recipe(
  p_order_item_id uuid,
  p_location_id   uuid,
  p_user_id       uuid DEFAULT NULL
) RETURNS int
LANGUAGE plpgsql AS $$
DECLARE
  oi      order_items%ROWTYPE;
  rec     record;
  v_lines int := 0;
BEGIN
  SELECT * INTO oi FROM order_items WHERE id = p_order_item_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'order_item % tidak ditemukan', p_order_item_id;
  END IF;

  FOR rec IN
    WITH needs AS (
      SELECT rl.ingredient_variant_id AS ingredient_id,
             rl.qty * (1 + rl.waste_pct / 100) * oi.qty AS qty
      FROM recipe_lines rl
      WHERE rl.menu_variant_id = oi.variant_id
      UNION ALL
      SELECT mrl.ingredient_variant_id,
             mrl.qty * oim.qty * oi.qty
      FROM order_item_modifiers oim
      JOIN modifier_recipe_lines mrl ON mrl.modifier_id = oim.modifier_id
      WHERE oim.order_item_id = oi.id
    )
    SELECT ingredient_id, SUM(qty) AS qty
    FROM needs GROUP BY ingredient_id HAVING SUM(qty) > 0
  LOOP
    PERFORM record_stock_movement(p_location_id, rec.ingredient_id, -rec.qty, 'consumption',
                                  NULL, 'order_item', oi.id, NULL, p_user_id);
    v_lines := v_lines + 1;
  END LOOP;

  RETURN v_lines;
END;
$$;

-- -----------------------------------------------------------------------------
-- Views
-- -----------------------------------------------------------------------------

-- Stok tersedia per lokasi
CREATE OR REPLACE VIEW v_stock_available AS
SELECT sl.tenant_id,
       sl.location_id,
       sl.variant_id,
       pv.sku,
       COALESCE(pv.name, p.name)            AS item_name,
       sl.on_hand,
       sl.reserved,
       sl.on_hand - sl.reserved             AS available,
       sl.reorder_point,
       (sl.reorder_point IS NOT NULL
        AND sl.on_hand - sl.reserved <= sl.reorder_point) AS is_low,
       sl.on_hand < 0                       AS is_negative,
       sl.on_hand * pv.avg_cost             AS stock_value,
       sl.version
FROM stock_levels sl
JOIN product_variants pv ON pv.id = sl.variant_id
JOIN products p          ON p.id  = pv.product_id;

-- Qty & harga yang seharusnya dipublikasikan ke setiap listing channel
CREATE OR REPLACE VIEW v_channel_listing_targets AS
SELECT cl.id                    AS channel_listing_id,
       cl.tenant_id,
       ca.id                    AS channel_account_id,
       ca.channel,
       cl.variant_id,
       cl.external_item_id,
       cl.external_model_id,
       q.sellable,
       CASE
         WHEN NOT cl.is_available THEN 0
         WHEN q.sellable IS NULL  THEN NULL          -- tidak dilacak
         ELSE GREATEST(0, q.sellable - COALESCE(cl.safety_buffer, ca.default_buffer))
       END                      AS target_qty,
       COALESCE(cl.price_override,
         CASE WHEN ca.price_rounding > 0
              THEN ceil(pv.base_price * (1 + ca.markup_pct / 100) / ca.price_rounding) * ca.price_rounding
              ELSE round(pv.base_price * (1 + ca.markup_pct / 100), 0)
         END)                   AS target_price,
       cl.last_pushed_qty,
       cl.last_pushed_price
FROM channel_listings cl
JOIN channel_accounts ca ON ca.id = cl.channel_account_id
JOIN product_variants pv ON pv.id = cl.variant_id
CROSS JOIN LATERAL (
  SELECT sellable_qty(cl.variant_id, ca.stock_location_id) AS sellable
) q
WHERE cl.sync_enabled AND ca.status = 'active';

COMMIT;
