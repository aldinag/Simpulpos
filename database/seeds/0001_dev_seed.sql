-- =============================================================================
-- 0001_dev_seed.sql
-- Data contoh untuk development & demo. JANGAN dijalankan di production.
-- UUID dibuat tetap agar mudah dirujuk di test dan dokumentasi API.
--
-- Isi:
--   1 tenant (hybrid retail + F&B), 1 outlet, 1 lokasi stok
--   4 role, 4 user, 1 perangkat POS
--   3 channel account: pos, shopee, grabfood
--   Retail : Kaos Basic Hitam S/M/L + bundle "Paket 2 Kaos M"
--   F&B    : Es Kopi Susu (resep 4 bahan) + modifier Extra Shot
--   Stok awal via record_stock_movement('opening')
-- =============================================================================

BEGIN;

SELECT set_config('app.tenant_id', '10000000-0000-0000-0000-000000000001', true);

-- -----------------------------------------------------------------------------
-- Organisasi
-- -----------------------------------------------------------------------------
INSERT INTO tenants (id, name, legal_name, business_type, plan)
VALUES ('10000000-0000-0000-0000-000000000001', 'Kopi & Kaos Demo', 'PT Demo Omnichannel', 'hybrid', 'pro');

INSERT INTO outlets (id, code, name, address, tax_name, tax_rate, service_charge_rate, receipt_footer)
VALUES ('20000000-0000-0000-0000-000000000001', 'KMG', 'Outlet Kemang',
        'Jl. Kemang Raya No. 1, Jakarta Selatan', 'PB1', 10, 0,
        'Terima kasih! Struk digital: cek WhatsApp Anda.');

INSERT INTO locations (id, outlet_id, code, name, type)
VALUES ('30000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
        'KMG-STORE', 'Kemang - Toko', 'store');

-- -----------------------------------------------------------------------------
-- Role & user. Password back office semua akun demo: simpul-dev
-- PIN kasir di POS: Kasir Demo 246810, Supervisor Demo 135790
-- -----------------------------------------------------------------------------
INSERT INTO roles (id, code, name, is_system, permissions) VALUES
  ('40000000-0000-0000-0000-000000000001', 'owner', 'Owner', true, '{*}'),
  ('40000000-0000-0000-0000-000000000002', 'admin_gudang', 'Admin Gudang', true,
     '{catalog.read,catalog.write,stock.read,stock.adjust,stock.receive,stock.transfer,stock.opname,channel.mapping}'),
  ('40000000-0000-0000-0000-000000000003', 'kasir', 'Kasir', true,
     '{pos.sell,pos.hold,pos.split,shift.open,shift.close,cash.move,order.read,order.online.accept,menu.toggle}'),
  ('40000000-0000-0000-0000-000000000004', 'supervisor', 'Supervisor', true,
     '{pos.sell,order.read,order.void,order.refund,discount.override,shift.close}');

INSERT INTO users (id, full_name, email, phone, password_hash, pin_hash) VALUES
  ('50000000-0000-0000-0000-000000000001', 'Owner Demo',      'owner@demo.test',  '080000000001', '$argon2id$v=19$m=19456,t=2,p=1$5mbxrqZfZRv9oVYNJoceqw$oR+3bCKDKV4bZurxdSgTZ0Te5xYr6RZ+XN7w5m8O7lU', NULL),
  ('50000000-0000-0000-0000-000000000002', 'Admin Gudang Demo','gudang@demo.test', '080000000002', '$argon2id$v=19$m=19456,t=2,p=1$5mbxrqZfZRv9oVYNJoceqw$oR+3bCKDKV4bZurxdSgTZ0Te5xYr6RZ+XN7w5m8O7lU', NULL),
  ('50000000-0000-0000-0000-000000000003', 'Kasir Demo',      NULL,               '080000000003', NULL, '$argon2id$v=19$m=19456,t=2,p=1$c5psCVEcBWxuD6UXzDYXKQ$i6G0BrXA9vM2avOouWm/sn4PkIvoVTXxhrdKDdjZ1xc'),
  ('50000000-0000-0000-0000-000000000004', 'Supervisor Demo', NULL,               '080000000004', NULL, '$argon2id$v=19$m=19456,t=2,p=1$CURUHTMGPmP3u5JIvFxJ/w$roc5cFhlVhkSXolS39nrlCyYG0gJ4l413McDh4ngu5w');

INSERT INTO user_roles (user_id, role_id, outlet_id) VALUES
  ('50000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', NULL),
  ('50000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000002', NULL),
  ('50000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000001'),
  ('50000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000001');

INSERT INTO devices (id, outlet_id, name, platform, app_version, receipt_prefix)
VALUES ('60000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
        'Tablet Kasir 1', 'android', '0.1.0', 'A');

-- -----------------------------------------------------------------------------
-- Channel accounts
-- -----------------------------------------------------------------------------
INSERT INTO channel_accounts
  (id, outlet_id, channel, channel_kind, display_name, external_shop_id, credentials_ref,
   stock_location_id, markup_pct, price_rounding, default_buffer, auto_accept, status, connected_at)
VALUES
  ('70000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
   'pos', 'pos', 'POS Kemang', NULL, NULL,
   '30000000-0000-0000-0000-000000000001', 0, 0, 0, false, 'active', now()),
  ('70000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000001',
   'shopee', 'marketplace', 'Shopee - Kaos Demo', 'SHOPEE-DEMO-1001', 'secret://dev/shopee/1001',
   '30000000-0000-0000-0000-000000000001', 0, 0, 1, false, 'active', now()),
  ('70000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000001',
   'grabfood', 'food_delivery', 'GrabFood - Kopi Demo', 'GRAB-DEMO-2001', 'secret://dev/grabfood/2001',
   '30000000-0000-0000-0000-000000000001', 20, 500, 0, false, 'active', now());

-- -----------------------------------------------------------------------------
-- Katalog
-- -----------------------------------------------------------------------------
INSERT INTO categories (id, name, sort_order) VALUES
  ('80000000-0000-0000-0000-000000000001', 'Pakaian', 1),
  ('80000000-0000-0000-0000-000000000002', 'Minuman', 2),
  ('80000000-0000-0000-0000-000000000003', 'Bahan Baku', 9);

INSERT INTO products (id, category_id, name, product_type, has_variants, is_sellable) VALUES
  ('90000000-0000-0000-0000-000000000001', '80000000-0000-0000-0000-000000000001', 'Kaos Basic Hitam', 'goods', true, true),
  ('90000000-0000-0000-0000-000000000002', '80000000-0000-0000-0000-000000000001', 'Paket 2 Kaos M', 'bundle', false, true),
  ('90000000-0000-0000-0000-000000000003', '80000000-0000-0000-0000-000000000002', 'Es Kopi Susu Gula Aren', 'menu', false, true),
  ('90000000-0000-0000-0000-000000000004', '80000000-0000-0000-0000-000000000003', 'Biji Kopi House Blend', 'ingredient', false, false),
  ('90000000-0000-0000-0000-000000000005', '80000000-0000-0000-0000-000000000003', 'Susu Segar', 'ingredient', false, false),
  ('90000000-0000-0000-0000-000000000006', '80000000-0000-0000-0000-000000000003', 'Gula Aren Cair', 'ingredient', false, false),
  ('90000000-0000-0000-0000-000000000007', '80000000-0000-0000-0000-000000000003', 'Cup 16oz + Seal + Sedotan', 'ingredient', false, false);

-- Opsi varian: Ukuran {S, M, L}
INSERT INTO product_options (id, product_id, name, position)
VALUES ('b0000000-0000-0000-0000-000000000001', '90000000-0000-0000-0000-000000000001', 'Ukuran', 1);

INSERT INTO product_option_values (id, option_id, value, position) VALUES
  ('b1000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', 'S', 1),
  ('b1000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000001', 'M', 2),
  ('b1000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000001', 'L', 3);

INSERT INTO product_variants (id, product_id, sku, barcode, name, item_type, uom, base_price, track_stock, weight_gram) VALUES
  ('a0000000-0000-0000-0000-000000000001', '90000000-0000-0000-0000-000000000001', 'KB-HTM-S', '8990000000011', 'Kaos Basic Hitam - S', 'goods', 'pcs', 79000, true, 200),
  ('a0000000-0000-0000-0000-000000000002', '90000000-0000-0000-0000-000000000001', 'KB-HTM-M', '8990000000012', 'Kaos Basic Hitam - M', 'goods', 'pcs', 79000, true, 210),
  ('a0000000-0000-0000-0000-000000000003', '90000000-0000-0000-0000-000000000001', 'KB-HTM-L', '8990000000013', 'Kaos Basic Hitam - L', 'goods', 'pcs', 79000, true, 220),
  ('a0000000-0000-0000-0000-000000000004', '90000000-0000-0000-0000-000000000002', 'BND-2KAOS-M', NULL, 'Paket 2 Kaos M', 'bundle', 'pcs', 145000, false, 420),
  ('a0000000-0000-0000-0000-000000000005', '90000000-0000-0000-0000-000000000003', 'MN-EKSGA', NULL, 'Es Kopi Susu Gula Aren', 'menu', 'pcs', 22000, false, NULL),
  ('a0000000-0000-0000-0000-000000000006', '90000000-0000-0000-0000-000000000004', 'BB-KOPI', NULL, NULL, 'ingredient', 'gram', 0, true, NULL),
  ('a0000000-0000-0000-0000-000000000007', '90000000-0000-0000-0000-000000000005', 'BB-SUSU', NULL, NULL, 'ingredient', 'ml', 0, true, NULL),
  ('a0000000-0000-0000-0000-000000000008', '90000000-0000-0000-0000-000000000006', 'BB-GULA-AREN', NULL, NULL, 'ingredient', 'ml', 0, true, NULL),
  ('a0000000-0000-0000-0000-000000000009', '90000000-0000-0000-0000-000000000007', 'BB-CUP16', NULL, NULL, 'ingredient', 'pcs', 0, true, NULL);

INSERT INTO variant_option_values (variant_id, option_value_id) VALUES
  ('a0000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001'),
  ('a0000000-0000-0000-0000-000000000002', 'b1000000-0000-0000-0000-000000000002'),
  ('a0000000-0000-0000-0000-000000000003', 'b1000000-0000-0000-0000-000000000003');

-- Konversi satuan: susu dibeli per karton (12 liter), kopi per kg
INSERT INTO uom_conversions (variant_id, from_uom, factor, purpose) VALUES
  ('a0000000-0000-0000-0000-000000000007', 'karton', 12000, 'purchase'),
  ('a0000000-0000-0000-0000-000000000006', 'kg', 1000, 'purchase');

-- Bundle: Paket 2 Kaos M = 2 × KB-HTM-M
INSERT INTO bundle_components (bundle_variant_id, component_variant_id, qty)
VALUES ('a0000000-0000-0000-0000-000000000004', 'a0000000-0000-0000-0000-000000000002', 2);

-- Resep Es Kopi Susu Gula Aren (per porsi, satuan stok bahan)
INSERT INTO recipe_lines (menu_variant_id, ingredient_variant_id, qty, waste_pct) VALUES
  ('a0000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-000000000006', 18,  0),  -- kopi gram
  ('a0000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-000000000007', 150, 0),  -- susu ml
  ('a0000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-000000000008', 20,  0),  -- gula aren ml
  ('a0000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-000000000009', 1,   0);  -- cup

-- Modifier: Extra Shot (+Rp5.000, +18 g kopi)
INSERT INTO modifier_groups (id, name, min_select, max_select)
VALUES ('c0000000-0000-0000-0000-000000000001', 'Tambahan', 0, 3);

INSERT INTO modifiers (id, group_id, name, price_delta)
VALUES ('c1000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001', 'Extra Shot', 5000);

INSERT INTO product_modifier_groups (product_id, group_id)
VALUES ('90000000-0000-0000-0000-000000000003', 'c0000000-0000-0000-0000-000000000001');

INSERT INTO modifier_recipe_lines (modifier_id, ingredient_variant_id, qty)
VALUES ('c1000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-000000000006', 18);

-- -----------------------------------------------------------------------------
-- Listing channel
-- -----------------------------------------------------------------------------
INSERT INTO channel_listings
  (id, channel_account_id, variant_id, external_item_id, external_model_id, external_sku, external_name, safety_buffer)
VALUES
  ('d0000000-0000-0000-0000-000000000001', '70000000-0000-0000-0000-000000000002',
   'a0000000-0000-0000-0000-000000000003', 'SP-ITEM-555', 'SP-MODEL-L', 'KB-HTM-L', 'Kaos Basic Hitam - L', NULL),
  ('d0000000-0000-0000-0000-000000000002', '70000000-0000-0000-0000-000000000002',
   'a0000000-0000-0000-0000-000000000004', 'SP-ITEM-777', '', 'BND-2KAOS-M', 'Paket 2 Kaos M', 0),
  ('d0000000-0000-0000-0000-000000000003', '70000000-0000-0000-0000-000000000003',
   'a0000000-0000-0000-0000-000000000005', 'GRAB-ITEM-EKSGA', '', 'MN-EKSGA', 'Es Kopi Susu Gula Aren', NULL),
  -- contoh item yang belum terpetakan (muncul di halaman Mapping Channel)
  ('d0000000-0000-0000-0000-000000000004', '70000000-0000-0000-0000-000000000002',
   NULL, 'SP-ITEM-999', 'SP-MODEL-XL', NULL, 'Kaos Basic Hitam - XL', NULL);

-- -----------------------------------------------------------------------------
-- Stok awal (melalui fungsi agar ledger, HPP, dan outbox konsisten)
-- -----------------------------------------------------------------------------
SELECT record_stock_movement('30000000-0000-0000-0000-000000000001', v.variant_id::uuid, v.qty, 'opening',
                             v.cost, 'seed', NULL, 'Stok awal seed',
                             '50000000-0000-0000-0000-000000000002')
FROM (VALUES
  ('a0000000-0000-0000-0000-000000000001', 10,   35000),   -- Kaos S
  ('a0000000-0000-0000-0000-000000000002', 15,   35000),   -- Kaos M
  ('a0000000-0000-0000-0000-000000000003', 5,    36000),   -- Kaos L
  ('a0000000-0000-0000-0000-000000000006', 1000, 250),     -- Kopi 1 kg
  ('a0000000-0000-0000-0000-000000000007', 3000, 20),      -- Susu 3 liter
  ('a0000000-0000-0000-0000-000000000008', 500,  40),      -- Gula aren 500 ml
  ('a0000000-0000-0000-0000-000000000009', 100,  1200)     -- Cup 100 pcs
) AS v(variant_id, qty, cost);

UPDATE stock_levels SET reorder_point = 3
WHERE variant_id IN ('a0000000-0000-0000-0000-000000000001',
                     'a0000000-0000-0000-0000-000000000002',
                     'a0000000-0000-0000-0000-000000000003');
UPDATE stock_levels SET reorder_point = 300
WHERE variant_id = 'a0000000-0000-0000-0000-000000000007';

COMMIT;
