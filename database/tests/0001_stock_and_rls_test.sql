-- =============================================================================
-- 0001_stock_and_rls_test.sql
-- Uji fungsional fungsi stok & RLS terhadap data seed.
-- Jalankan setelah semua migrasi + seeds/0001_dev_seed.sql:
--   psql -v ON_ERROR_STOP=1 -d pos -f tests/0001_stock_and_rls_test.sql
-- Setiap blok gagal dengan EXCEPTION jika hasil tidak sesuai.
-- Semua perubahan di-ROLLBACK di akhir agar seed tetap bersih.
-- =============================================================================

BEGIN;
SELECT set_config('app.tenant_id', '10000000-0000-0000-0000-000000000001', true);

-- Pesanan Shopee dummy untuk menampung reservasi
INSERT INTO sales_orders (id, outlet_id, channel_account_id, order_no, external_order_id, order_type, status)
VALUES ('e0000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
        '70000000-0000-0000-0000-000000000002', 'TEST-SP-1', 'SP-ORDER-1', 'marketplace', 'confirmed');

DO $$
DECLARE
  loc  uuid := '30000000-0000-0000-0000-000000000001';
  ord  uuid := 'e0000000-0000-0000-0000-000000000001';
  kaos_l uuid := 'a0000000-0000-0000-0000-000000000003';
  kaos_m uuid := 'a0000000-0000-0000-0000-000000000002';
  bundle uuid := 'a0000000-0000-0000-0000-000000000004';
  menu   uuid := 'a0000000-0000-0000-0000-000000000005';
  r1 uuid; r2 uuid; r3 uuid;
  v  numeric;
  n  int;
BEGIN
  -- T1: reservasi berhasil saat stok cukup (Kaos L stok 5)
  r1 := reserve_stock(ord, loc, kaos_l, 3, interval '30 minutes');
  IF r1 IS NULL THEN RAISE EXCEPTION 'T1 gagal: reservasi 3 dari 5 seharusnya berhasil'; END IF;
  SELECT reserved INTO v FROM stock_levels WHERE location_id = loc AND variant_id = kaos_l;
  IF v <> 3 THEN RAISE EXCEPTION 'T1 gagal: reserved=% (harap 3)', v; END IF;
  RAISE NOTICE 'T1 OK  reservasi 3/5 Kaos L berhasil';

  -- T2: reservasi DITOLAK saat stok tersedia kurang (sisa 2, minta 3)
  r2 := reserve_stock(ord, loc, kaos_l, 3);
  IF r2 IS NOT NULL THEN RAISE EXCEPTION 'T2 gagal: reservasi melebihi stok tersedia diterima'; END IF;
  RAISE NOTICE 'T2 OK  reservasi melebihi available ditolak (anti-overselling)';

  -- T3: sellable_qty & target channel (buffer default Shopee = 1)
  v := sellable_qty(kaos_l, loc);
  IF v <> 2 THEN RAISE EXCEPTION 'T3 gagal: sellable Kaos L=% (harap 2)', v; END IF;
  SELECT target_qty INTO v FROM v_channel_listing_targets
  WHERE channel_listing_id = 'd0000000-0000-0000-0000-000000000001';
  IF v <> 1 THEN RAISE EXCEPTION 'T3 gagal: target_qty Shopee=% (harap 2-1=1)', v; END IF;
  RAISE NOTICE 'T3 OK  sellable=2, target Shopee setelah buffer=1';

  -- T4: consume reservasi → on_hand 5-3=2, reserved 0, ledger 'sale' tercatat
  IF NOT consume_reservation(r1) THEN RAISE EXCEPTION 'T4 gagal: consume pertama'; END IF;
  IF consume_reservation(r1) THEN RAISE EXCEPTION 'T4 gagal: consume kedua harus idempoten (false)'; END IF;
  SELECT on_hand INTO v FROM stock_levels WHERE location_id = loc AND variant_id = kaos_l;
  IF v <> 2 THEN RAISE EXCEPTION 'T4 gagal: on_hand=% (harap 2)', v; END IF;
  SELECT reserved INTO v FROM stock_levels WHERE location_id = loc AND variant_id = kaos_l;
  IF v <> 0 THEN RAISE EXCEPTION 'T4 gagal: reserved=% (harap 0)', v; END IF;
  SELECT count(*) INTO n FROM stock_movements WHERE ref_id = ord AND type = 'sale';
  IF n <> 1 THEN RAISE EXCEPTION 'T4 gagal: ledger sale=% (harap 1)', n; END IF;
  RAISE NOTICE 'T4 OK  consume idempoten, on_hand=2, ledger tercatat';

  -- T5: release reservasi mengembalikan available
  r3 := reserve_stock(ord, loc, kaos_m, 4);
  IF NOT release_reservation(r3) THEN RAISE EXCEPTION 'T5 gagal: release'; END IF;
  IF release_reservation(r3) THEN RAISE EXCEPTION 'T5 gagal: release kedua harus false'; END IF;
  SELECT reserved INTO v FROM stock_levels WHERE location_id = loc AND variant_id = kaos_m;
  IF v <> 0 THEN RAISE EXCEPTION 'T5 gagal: reserved Kaos M=% (harap 0)', v; END IF;
  RAISE NOTICE 'T5 OK  release idempoten';

  -- T6: reservasi kedaluwarsa dilepas oleh job
  r3 := reserve_stock(ord, loc, kaos_m, 1, interval '-1 minute');
  n := release_expired_reservations();
  IF n < 1 THEN RAISE EXCEPTION 'T6 gagal: tidak ada reservasi kedaluwarsa yang dilepas'; END IF;
  RAISE NOTICE 'T6 OK  % reservasi kedaluwarsa dilepas', n;

  -- T7: sellable bundle = floor(15 / 2) = 7
  v := sellable_qty(bundle, loc);
  IF v <> 7 THEN RAISE EXCEPTION 'T7 gagal: sellable bundle=% (harap 7)', v; END IF;
  RAISE NOTICE 'T7 OK  bundle Paket 2 Kaos M sellable=7';

  -- T8: sellable menu = min(1000/18, 3000/150, 500/20, 100/1) = 20 (dibatasi susu)
  v := sellable_qty(menu, loc);
  IF v <> 20 THEN RAISE EXCEPTION 'T8 gagal: sellable menu=% (harap 20)', v; END IF;
  RAISE NOTICE 'T8 OK  Es Kopi Susu sellable=20 porsi';

  -- T9: harga GrabFood = ceil(22000 × 1.20 / 500) × 500 = 26500
  SELECT target_price INTO v FROM v_channel_listing_targets
  WHERE channel_listing_id = 'd0000000-0000-0000-0000-000000000003';
  IF v <> 26500 THEN RAISE EXCEPTION 'T9 gagal: harga GrabFood=% (harap 26500)', v; END IF;
  RAISE NOTICE 'T9 OK  harga markup GrabFood=26500';
END;
$$;

-- T10: consume_recipe untuk 2 porsi + 1 Extra Shot per porsi
INSERT INTO sales_orders (id, outlet_id, channel_account_id, order_no, order_type, status)
VALUES ('e0000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000001',
        '70000000-0000-0000-0000-000000000001', 'TEST-POS-1', 'takeaway', 'completed');
INSERT INTO order_items (id, order_id, line_no, variant_id, name_snapshot, qty, unit_price, line_total)
VALUES ('e1000000-0000-0000-0000-000000000001', 'e0000000-0000-0000-0000-000000000002', 1,
        'a0000000-0000-0000-0000-000000000005', 'Es Kopi Susu Gula Aren', 2, 22000, 54000);
INSERT INTO order_item_modifiers (order_item_id, modifier_id, name_snapshot, qty, price_delta)
VALUES ('e1000000-0000-0000-0000-000000000001', 'c1000000-0000-0000-0000-000000000001', 'Extra Shot', 1, 5000);

DO $$
DECLARE
  loc uuid := '30000000-0000-0000-0000-000000000001';
  v numeric;
  n int;
BEGIN
  n := consume_recipe('e1000000-0000-0000-0000-000000000001', loc);
  IF n <> 4 THEN RAISE EXCEPTION 'T10 gagal: baris bahan=% (harap 4)', n; END IF;
  -- kopi: (18 + 18) × 2 = 72 → 1000 - 72 = 928
  SELECT on_hand INTO v FROM stock_levels WHERE location_id = loc AND variant_id = 'a0000000-0000-0000-0000-000000000006';
  IF v <> 928 THEN RAISE EXCEPTION 'T10 gagal: kopi=% (harap 928)', v; END IF;
  -- susu: 150 × 2 = 300 → 2700
  SELECT on_hand INTO v FROM stock_levels WHERE location_id = loc AND variant_id = 'a0000000-0000-0000-0000-000000000007';
  IF v <> 2700 THEN RAISE EXCEPTION 'T10 gagal: susu=% (harap 2700)', v; END IF;
  RAISE NOTICE 'T10 OK  resep + modifier terpotong (kopi 928 g, susu 2700 ml)';

  -- T11: HPP rata-rata bergerak: beli 1000 g kopi @300 → (928×250 + 1000×300)/1928
  PERFORM record_stock_movement(loc, 'a0000000-0000-0000-0000-000000000006', 1000, 'purchase', 300);
  SELECT avg_cost INTO v FROM product_variants WHERE id = 'a0000000-0000-0000-0000-000000000006';
  IF v <> round((928 * 250 + 1000 * 300)::numeric / 1928, 4) THEN
    RAISE EXCEPTION 'T11 gagal: avg_cost kopi=%', v;
  END IF;
  RAISE NOTICE 'T11 OK  HPP rata-rata kopi=%', v;

  -- T12: outbox terisi untuk setiap perubahan stok
  SELECT count(*) INTO n FROM outbox_events WHERE event_type = 'stock.changed' AND published_at IS NULL;
  IF n = 0 THEN RAISE EXCEPTION 'T12 gagal: outbox kosong'; END IF;
  RAISE NOTICE 'T12 OK  % event stock.changed menunggu publish', n;
END;
$$;

ROLLBACK;

-- T13: RLS — role non-owner tanpa app.tenant_id melihat 0 baris;
--      dengan tenant yang benar melihat data; tidak bisa menulis untuk tenant lain.
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rls_test_app') THEN
    CREATE ROLE rls_test_app NOLOGIN;
  END IF;
END $$;
GRANT USAGE ON SCHEMA public TO rls_test_app;
GRANT SELECT, INSERT ON ALL TABLES IN SCHEMA public TO rls_test_app;

BEGIN;
SET LOCAL ROLE rls_test_app;
DO $$
DECLARE n int;
BEGIN
  PERFORM set_config('app.tenant_id', '', true);
  SELECT count(*) INTO n FROM product_variants;
  IF n <> 0 THEN RAISE EXCEPTION 'T13 gagal: tanpa tenant terlihat % varian', n; END IF;
  SELECT count(*) INTO n FROM stock_movements;
  IF n <> 0 THEN RAISE EXCEPTION 'T13 gagal: tanpa tenant terlihat % ledger', n; END IF;

  PERFORM set_config('app.tenant_id', '10000000-0000-0000-0000-000000000001', true);
  SELECT count(*) INTO n FROM product_variants;
  IF n <> 9 THEN RAISE EXCEPTION 'T13 gagal: tenant demo melihat % varian (harap 9)', n; END IF;
  SELECT count(*) INTO n FROM stock_movements;
  IF n <> 7 THEN RAISE EXCEPTION 'T13 gagal: tenant demo melihat % ledger (harap 7)', n; END IF;

  PERFORM set_config('app.tenant_id', '99999999-9999-9999-9999-999999999999', true);
  SELECT count(*) INTO n FROM sales_orders;
  IF n <> 0 THEN RAISE EXCEPTION 'T13 gagal: tenant lain melihat % pesanan', n; END IF;

  BEGIN
    INSERT INTO categories (tenant_id, name)
    VALUES ('10000000-0000-0000-0000-000000000001', 'Penyusup');
    RAISE EXCEPTION 'T13 gagal: insert lintas tenant diterima';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;  -- diharapkan: melanggar WITH CHECK policy
  END;
  RAISE NOTICE 'T13 OK  RLS mengisolasi tenant (baca & tulis)';
END;
$$;
ROLLBACK;

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM rls_test_app;
REVOKE USAGE ON SCHEMA public FROM rls_test_app;
DROP ROLE rls_test_app;
