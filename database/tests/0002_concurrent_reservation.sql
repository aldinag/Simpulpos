-- =============================================================================
-- 0002_concurrent_reservation.sql
-- Uji race condition: dua sesi mereservasi 3 dari 5 Kaos L secara bersamaan.
-- Hasil yang diharapkan: satu berhasil, satu DITOLAK (tidak overselling).
--
-- Jalankan dua sesi paralel (sesi kedua dimulai saat sesi pertama masih tidur):
--   psql -qAt -d pos -v no=RACE-A -f tests/0002_concurrent_reservation.sql &
--   sleep 0.5
--   psql -qAt -d pos -v no=RACE-B -f tests/0002_concurrent_reservation.sql &
--   wait
--
-- Data uji TIDAK di-rollback: jalankan di database dev yang bisa di-reset.
-- =============================================================================
BEGIN;
SELECT set_config('app.tenant_id', '10000000-0000-0000-0000-000000000001', true);

INSERT INTO sales_orders (outlet_id, channel_account_id, order_no, external_order_id, order_type, status)
VALUES ('20000000-0000-0000-0000-000000000001', '70000000-0000-0000-0000-000000000002',
        :'no', :'no', 'marketplace', 'confirmed')
RETURNING id \gset

SELECT :'no' || ' -> ' || COALESCE(
  reserve_stock(:'id', '30000000-0000-0000-0000-000000000001',
                'a0000000-0000-0000-0000-000000000003', 3)::text,
  'DITOLAK');

SELECT pg_sleep(2);   -- tahan lock agar sesi kedua benar-benar bersaing
COMMIT;
