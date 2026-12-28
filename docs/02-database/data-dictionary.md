# Data Dictionary

> **Dokumen ini dibuat otomatis** dari skema PostgreSQL hasil `database/migrations/` oleh [`database/tools/gen_data_dictionary.py`](../../database/tools/gen_data_dictionary.py). Jangan edit manual: ubah migrasi (atau deskripsi di script), lalu jalankan ulang generator.

Ringkasan: **57 tabel**, **2 view**, **12 fungsi**. Relasi tingkat tinggi: [erd.md](erd.md). Panduan menjalankan skema: [database/README.md](../../database/README.md).

## Konvensi

| Hal | Konvensi |
|---|---|
| Primary key | `uuid` dengan default `gen_random_uuid()`. Tabel log volume tinggi memakai `bigint` identity |
| Uang | `numeric(14,2)` (Rupiah). HPP `numeric(14,4)` |
| Qty | `numeric(14,3)`, mendukung gram/ml |
| Enum | `text` + `CHECK`. Nilai yang diizinkan tercantum di kolom Keterangan ("Nilai: ...") |
| Waktu | `timestamptz` |
| Tenant | Kolom `tenant_id` default `current_tenant_id()`. Kolom ini tidak diulang penjelasannya per tabel |
| `created_at` / `updated_at` | Default `now()`. `updated_at` diisi trigger `set_updated_at` jika tabel ditandai *auto updated_at* |
| Soft delete | `archived_at` untuk master data. Data transaksi tidak pernah dihapus |
| RLS | ✅ = Row-Level Security aktif (isolasi per tenant) |

Legenda kolom tabel: **Null** ✓ = boleh NULL. **→** = foreign key ke tabel.kolom.

## Daftar Isi

- **Organisasi & Akses** (10): [`tenants`](#tenants), [`outlets`](#outlets), [`locations`](#locations), [`users`](#users), [`roles`](#roles), [`user_roles`](#user_roles), [`devices`](#devices), [`auth_sessions`](#auth_sessions), [`device_pairing_codes`](#device_pairing_codes), [`audit_logs`](#audit_logs)
- **Katalog** (14): [`categories`](#categories), [`products`](#products), [`product_options`](#product_options), [`product_option_values`](#product_option_values), [`product_variants`](#product_variants), [`variant_option_values`](#variant_option_values), [`variant_outlet_prices`](#variant_outlet_prices), [`uom_conversions`](#uom_conversions), [`bundle_components`](#bundle_components), [`recipe_lines`](#recipe_lines), [`modifier_groups`](#modifier_groups), [`modifiers`](#modifiers), [`product_modifier_groups`](#product_modifier_groups), [`modifier_recipe_lines`](#modifier_recipe_lines)
- **Inventaris** (7): [`stock_levels`](#stock_levels), [`stock_movements`](#stock_movements), [`stock_reservations`](#stock_reservations), [`stock_opnames`](#stock_opnames), [`stock_opname_lines`](#stock_opname_lines), [`stock_transfers`](#stock_transfers), [`stock_transfer_lines`](#stock_transfer_lines)
- **Pembelian** (5): [`suppliers`](#suppliers), [`purchase_orders`](#purchase_orders), [`purchase_order_lines`](#purchase_order_lines), [`goods_receipts`](#goods_receipts), [`goods_receipt_lines`](#goods_receipt_lines)
- **Kasir & Penjualan** (12): [`cashier_shifts`](#cashier_shifts), [`cash_movements`](#cash_movements), [`customers`](#customers), [`sales_orders`](#sales_orders), [`order_items`](#order_items), [`order_item_modifiers`](#order_item_modifiers), [`bill_splits`](#bill_splits), [`bill_split_items`](#bill_split_items), [`payments`](#payments), [`refunds`](#refunds), [`refund_lines`](#refund_lines), [`shipments`](#shipments)
- **Channel** (2): [`channel_accounts`](#channel_accounts), [`channel_listings`](#channel_listings)
- **Integrasi & Sistem** (5): [`webhook_inbox`](#webhook_inbox), [`outbox_events`](#outbox_events), [`sync_jobs`](#sync_jobs), [`notifications`](#notifications), [`receipt_deliveries`](#receipt_deliveries)
- **Keuangan** (2): [`settlements`](#settlements), [`settlement_lines`](#settlement_lines)
- **[Fungsi](#fungsi)** · **[View](#view)**

---

## Organisasi & Akses

### tenants

Pelanggan SaaS (satu bisnis). Akar dari semua data; zona waktu & mata uang laporan.

Migrasi: `0001_foundation.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `name` | text |  |  |  |
| `legal_name` | text | ✓ |  |  |
| `npwp` | text | ✓ |  |  |
| `business_type` | text |  | `'retail'` | Nilai: `retail`, `fnb`, `hybrid` |
| `timezone` | text |  | `'Asia/Jakarta'` |  |
| `currency` | character(3) |  | `'IDR'` |  |
| `plan` | text |  | `'trial'` |  |
| `status` | text |  | `'active'` | Nilai: `active`, `suspended`, `closed` |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`

### outlets

Cabang/toko fisik beserta pengaturan pajak (PB1/PPN), service charge, dan teks struk.

Migrasi: `0001_foundation.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `code` | text |  |  |  |
| `name` | text |  |  |  |
| `address` | text | ✓ |  |  |
| `phone` | text | ✓ |  |  |
| `latitude` | numeric(9,6) | ✓ |  |  |
| `longitude` | numeric(9,6) | ✓ |  |  |
| `tax_name` | text |  | `'PB1'` |  |
| `tax_rate` | numeric(5,2) |  | `0` |  |
| `tax_inclusive` | boolean |  | `false` |  |
| `service_charge_rate` | numeric(5,2) |  | `0` |  |
| `receipt_header` | text | ✓ |  |  |
| `receipt_footer` | text | ✓ |  |  |
| `archived_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK ((service_charge_rate >= 0) AND (service_charge_rate <= 100))`
- CHECK: `CHECK ((tax_rate >= 0) AND (tax_rate <= 100))`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (tenant_id, code)`
- INDEX `idx_outlets_tenant`: `(tenant_id)`

### locations

Lokasi stok di dalam outlet (toko, gudang, dapur, transit). `is_sellable` menentukan apakah stoknya dihitung untuk channel.

Migrasi: `0001_foundation.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `outlet_id` | uuid |  |  | → `outlets.id` |
| `code` | text |  |  |  |
| `name` | text |  |  |  |
| `type` | text |  | `'store'` | Nilai: `store`, `warehouse`, `kitchen`, `transit` |
| `is_sellable` | boolean |  | `true` | stok di lokasi ini dihitung untuk channel |
| `archived_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (tenant_id, code)`
- INDEX `idx_locations_outlet`: `(outlet_id)`

### users

Pengguna: login back office (email + password) dan login kasir (PIN).

Migrasi: `0001_foundation.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `full_name` | text |  |  |  |
| `email` | citext | ✓ |  |  |
| `phone` | text | ✓ |  |  |
| `password_hash` | text | ✓ |  | untuk login back office (argon2id) |
| `pin_hash` | text | ✓ |  | untuk login kasir di POS |
| `status` | text |  | `'active'` | Nilai: `active`, `invited`, `disabled` |
| `last_login_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `idx_users_tenant`: `(tenant_id)`
- INDEX `uq_users_email`: UNIQUE `(email)`

### roles

Peran per tenant dengan daftar permission (contoh `order.void`, `stock.adjust`).

Migrasi: `0001_foundation.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `code` | text |  |  | owner, admin_gudang, kasir, supervisor |
| `name` | text |  |  |  |
| `permissions` | text[] |  | `'{}'[]` | contoh: {'order.void','stock.adjust'} |
| `is_system` | boolean |  | `false` |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (tenant_id, code)`

### user_roles

Penugasan peran ke user, opsional dibatasi per outlet (`outlet_id` NULL = semua outlet).

Migrasi: `0001_foundation.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `user_id` | uuid |  |  | → `users.id` |
| `role_id` | uuid |  |  | → `roles.id` |
| `outlet_id` | uuid | ✓ |  | → `outlets.id`. NULL = semua outlet |
| `created_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `uq_user_roles_scope`: UNIQUE `(user_id, role_id, COALESCE(outlet_id, '00000000-0000-0000-0000-000000000000'))`

### devices

Perangkat POS terdaftar: token push, prefiks & nomor urut struk, cursor sinkron offline.

Migrasi: `0001_foundation.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `outlet_id` | uuid |  |  | → `outlets.id` |
| `name` | text |  |  |  |
| `platform` | text |  |  | Nilai: `android`, `windows`, `ios`, `web` |
| `app_version` | text | ✓ |  |  |
| `push_token` | text | ✓ |  | FCM token |
| `receipt_prefix` | text |  |  | prefiks nomor struk per perangkat, contoh 'A' |
| `receipt_seq` | bigint |  | `0` |  |
| `last_seen_at` | timestamptz | ✓ |  |  |
| `last_sync_cursor` | text | ✓ |  |  |
| `status` | text |  | `'active'` | Nilai: `active`, `revoked` |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |
| `token_hash` | bytea | ✓ |  |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (outlet_id, receipt_prefix)`
- INDEX `uq_devices_token_hash`: UNIQUE `(token_hash)`

### auth_sessions

Sesi login back office (dengan refresh token) dan kasir (terikat perangkat). Token hanya disimpan sebagai hash.

Migrasi: `0009_auth.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `user_id` | uuid |  |  | → `users.id` |
| `device_id` | uuid | ✓ |  | → `devices.id`. NULL = sesi back office |
| `refresh_hash` | bytea | ✓ |  | SHA-256 refresh token aktif; NULL untuk sesi kasir |
| `previous_refresh_hash` | bytea | ✓ |  | token sebelum rotasi terakhir, untuk mendeteksi pemakaian ulang |
| `rotated_at` | timestamptz | ✓ |  |  |
| `expires_at` | timestamptz |  |  |  |
| `revoked_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK ((device_id IS NULL) = (refresh_hash IS NOT NULL))`
- PK: `PRIMARY KEY (id)`
- INDEX `idx_auth_sessions_device`: `(device_id) WHERE (revoked_at IS NULL)`
- INDEX `idx_auth_sessions_previous`: `(previous_refresh_hash) WHERE (previous_refresh_hash IS NOT NULL)`
- INDEX `idx_auth_sessions_user`: `(user_id) WHERE (revoked_at IS NULL)`
- INDEX `uq_auth_sessions_refresh`: UNIQUE `(refresh_hash)`

### device_pairing_codes

Kode sekali pakai untuk menghubungkan tablet kasir ke outlet.

Migrasi: `0009_auth.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `outlet_id` | uuid |  |  | → `outlets.id` |
| `code_hash` | bytea |  |  | SHA-256 kode pairing |
| `device_name` | text |  |  |  |
| `receipt_prefix` | text |  |  | disalin ke devices saat kode dipakai |
| `created_by` | uuid |  |  | → `users.id` |
| `expires_at` | timestamptz |  |  |  |
| `used_at` | timestamptz | ✓ |  | kode hanya berlaku sekali |
| `device_id` | uuid | ✓ |  | → `devices.id`. perangkat hasil pairing |
| `created_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (code_hash)`
- INDEX `idx_device_pairing_codes_outlet`: `(outlet_id)`

### audit_logs

Jejak perubahan sensitif (harga, stok manual, void, pengaturan). Append-only.

Migrasi: `0001_foundation.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | bigint |  |  |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `actor_user_id` | uuid | ✓ |  | → `users.id` |
| `actor_type` | text |  | `'user'` | Nilai: `user`, `system`, `integration` |
| `action` | text |  |  | contoh: 'price.update', 'order.void' |
| `entity_type` | text |  |  |  |
| `entity_id` | uuid | ✓ |  |  |
| `before_data` | jsonb | ✓ |  |  |
| `after_data` | jsonb | ✓ |  |  |
| `ip_address` | inet | ✓ |  |  |
| `device_id` | uuid | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `idx_audit_entity`: `(tenant_id, entity_type, entity_id, created_at DESC)`

---

## Katalog

### categories

Kategori produk hierarkis (`parent_id`).

Migrasi: `0002_catalog.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `parent_id` | uuid | ✓ |  | → `categories.id` |
| `name` | text |  |  |  |
| `sort_order` | integer |  | `0` |  |
| `archived_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `idx_categories_tenant`: `(tenant_id, parent_id)`

### products

Induk produk. Varian, opsi, dan grup modifier menggantung di sini.

Migrasi: `0002_catalog.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `category_id` | uuid | ✓ |  | → `categories.id` |
| `name` | text |  |  |  |
| `description` | text | ✓ |  |  |
| `image_url` | text | ✓ |  |  |
| `product_type` | text |  | `'goods'` | Nilai: `goods`, `ingredient`, `menu`, `bundle`, `service` |
| `has_variants` | boolean |  | `false` |  |
| `is_sellable` | boolean |  | `true` | bahan baku: false |
| `archived_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `idx_products_name_fts`: gin `(to_tsvector('simple'::regconfig, name))`
- INDEX `idx_products_tenant`: `(tenant_id, category_id) WHERE (archived_at IS NULL)`

### product_options

Dimensi varian per produk, contoh Ukuran, Warna, Rasa.

Migrasi: `0002_catalog.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `product_id` | uuid |  |  | → `products.id` |
| `name` | text |  |  |  |
| `position` | smallint |  | `1` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (product_id, name)`

### product_option_values

Nilai dari satu opsi, contoh S/M/L.

Migrasi: `0002_catalog.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `option_id` | uuid |  |  | → `product_options.id` |
| `value` | text |  |  |  |
| `position` | smallint |  | `1` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (option_id, value)`

### product_variants

**Pusat model data.** SKU/unit terkecil: barang jadi, bahan baku, menu, bundle, atau jasa. Menyimpan harga dasar dan HPP rata-rata bergerak.

Migrasi: `0002_catalog.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `product_id` | uuid |  |  | → `products.id` |
| `sku` | text |  |  |  |
| `barcode` | text | ✓ |  |  |
| `name` | text | ✓ |  | override nama tampil, contoh "Kaos Hitam - L" |
| `item_type` | text |  |  | Nilai: `goods`, `ingredient`, `menu`, `bundle`, `service` |
| `uom` | text |  | `'pcs'` | satuan stok |
| `base_price` | numeric(14,2) |  | `0` |  |
| `avg_cost` | numeric(14,4) |  | `0` | HPP rata-rata bergerak |
| `track_stock` | boolean |  | `true` |  |
| `weight_gram` | integer | ✓ |  | untuk ongkir marketplace |
| `image_url` | text | ✓ |  |  |
| `archived_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (avg_cost >= 0)`
- CHECK: `CHECK (base_price >= 0)`
- CHECK: `CHECK (NOT ((item_type = 'bundle') AND track_stock))`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (tenant_id, sku)`
- INDEX `idx_variants_barcode`: `(tenant_id, barcode) WHERE (barcode IS NOT NULL)`
- INDEX `idx_variants_product`: `(product_id)`
- INDEX `idx_variants_type`: `(tenant_id, item_type) WHERE (archived_at IS NULL)`

### variant_option_values

Kombinasi nilai opsi yang membentuk satu varian (Hitam + L).

Migrasi: `0002_catalog.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `variant_id` | uuid |  |  | → `product_variants.id` |
| `option_value_id` | uuid |  |  | → `product_option_values.id` |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |

**Constraint & index**

- PK: `PRIMARY KEY (variant_id, option_value_id)`

### variant_outlet_prices

Override harga & ketersediaan per outlet. Jika tidak ada baris, pakai `base_price`.

Migrasi: `0002_catalog.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `variant_id` | uuid |  |  | → `product_variants.id` |
| `outlet_id` | uuid |  |  | → `outlets.id` |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `price` | numeric(14,2) |  |  |  |
| `is_available` | boolean |  | `true` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (price >= 0)`
- PK: `PRIMARY KEY (variant_id, outlet_id)`

### uom_conversions

Konversi satuan beli/resep ke satuan stok (`qty_stok = qty × factor`).

Migrasi: `0002_catalog.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `variant_id` | uuid |  |  | → `product_variants.id` |
| `from_uom` | text |  |  |  |
| `factor` | numeric(18,6) |  |  | qty_stok = qty_from × factor |
| `purpose` | text |  | `'any'` | Nilai: `purchase`, `recipe`, `any` |

**Constraint & index**

- CHECK: `CHECK (factor > 0)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (variant_id, from_uom)`

### bundle_components

Komposisi produk paket. Stok bundle dihitung dari komponen (lihat `sellable_qty`).

Migrasi: `0002_catalog.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `bundle_variant_id` | uuid |  |  | → `product_variants.id` |
| `component_variant_id` | uuid |  |  | → `product_variants.id` |
| `qty` | numeric(14,3) |  |  |  |

**Constraint & index**

- CHECK: `CHECK (bundle_variant_id <> component_variant_id)`
- CHECK: `CHECK (qty > 0)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (bundle_variant_id, component_variant_id)`
- INDEX `idx_bundle_component`: `(component_variant_id)`

### recipe_lines

Resep menu F&B → bahan baku, qty dalam satuan stok bahan, plus susut (`waste_pct`).

Migrasi: `0002_catalog.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `menu_variant_id` | uuid |  |  | → `product_variants.id` |
| `ingredient_variant_id` | uuid |  |  | → `product_variants.id` |
| `qty` | numeric(14,3) |  |  |  |
| `waste_pct` | numeric(5,2) |  | `0` |  |

**Constraint & index**

- CHECK: `CHECK (menu_variant_id <> ingredient_variant_id)`
- CHECK: `CHECK (qty > 0)`
- CHECK: `CHECK ((waste_pct >= 0) AND (waste_pct <= 100))`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (menu_variant_id, ingredient_variant_id)`
- INDEX `idx_recipe_ingredient`: `(ingredient_variant_id)`

### modifier_groups

Grup pilihan tambahan (topping, level gula) dengan aturan min/max pilih.

Migrasi: `0002_catalog.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `name` | text |  |  |  |
| `min_select` | smallint |  | `0` |  |
| `max_select` | smallint |  | `1` |  |
| `archived_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (max_select >= min_select)`
- CHECK: `CHECK (max_select >= 1)`
- CHECK: `CHECK (min_select >= 0)`
- PK: `PRIMARY KEY (id)`

### modifiers

Pilihan dalam grup modifier beserta selisih harga.

Migrasi: `0002_catalog.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `group_id` | uuid |  |  | → `modifier_groups.id` |
| `name` | text |  |  |  |
| `price_delta` | numeric(14,2) |  | `0` |  |
| `is_available` | boolean |  | `true` |  |
| `sort_order` | integer |  | `0` |  |
| `archived_at` | timestamptz | ✓ |  |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `idx_modifiers_group`: `(group_id)`

### product_modifier_groups

Grup modifier yang berlaku untuk suatu produk.

Migrasi: `0002_catalog.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `product_id` | uuid |  |  | → `products.id` |
| `group_id` | uuid |  |  | → `modifier_groups.id` |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `sort_order` | integer |  | `0` |  |

**Constraint & index**

- PK: `PRIMARY KEY (product_id, group_id)`

### modifier_recipe_lines

Efek modifier ke bahan baku. Qty negatif = mengurangi (contoh *less sugar*).

Migrasi: `0002_catalog.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `modifier_id` | uuid |  |  | → `modifiers.id` |
| `ingredient_variant_id` | uuid |  |  | → `product_variants.id` |
| `qty` | numeric(14,3) |  |  |  |

**Constraint & index**

- CHECK: `CHECK (qty <> 0)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (modifier_id, ingredient_variant_id)`

---

## Inventaris

### stock_levels

Snapshot cepat stok per lokasi × varian. `available = on_hand − reserved`. `version` naik setiap perubahan untuk sinkron channel.

Migrasi: `0003_inventory.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `location_id` | uuid |  |  | → `locations.id` |
| `variant_id` | uuid |  |  | → `product_variants.id` |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `on_hand` | numeric(14,3) |  | `0` | boleh negatif (konflik offline) → alert |
| `reserved` | numeric(14,3) |  | `0` |  |
| `safety_buffer` | numeric(14,3) |  | `0` |  |
| `reorder_point` | numeric(14,3) | ✓ |  |  |
| `reorder_qty` | numeric(14,3) | ✓ |  |  |
| `version` | bigint |  | `0` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (reserved >= 0)`
- CHECK: `CHECK (safety_buffer >= 0)`
- PK: `PRIMARY KEY (location_id, variant_id)`
- INDEX `idx_stock_levels_low`: `(tenant_id) WHERE ((reorder_point IS NOT NULL) AND ((on_hand - reserved) <= reorder_point))`
- INDEX `idx_stock_levels_variant`: `(variant_id)`

### stock_movements

**Ledger stok append-only** dan sumber kebenaran. Partisi RANGE bulanan pada `created_at` (buat partisi lewat `create_stock_movement_partition`).

Migrasi: `0003_inventory.sql` · RLS: ✅ · Partisi: RANGE (`created_at`)

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` |  |
| `location_id` | uuid |  |  |  |
| `variant_id` | uuid |  |  |  |
| `qty` | numeric(14,3) |  |  | + masuk, − keluar |
| `type` | text |  |  | Nilai: `opening`, `sale`, `consumption`, `purchase`, `adjustment`, `waste`, `transfer_out`, `transfer_in`, `opname`, `return`, `void` |
| `unit_cost` | numeric(14,4) |  | `0` |  |
| `on_hand_after` | numeric(14,3) |  |  | saldo berjalan untuk kartu stok |
| `ref_type` | text | ✓ |  | 'sales_order', 'stock_transfer', ... |
| `ref_id` | uuid | ✓ |  |  |
| `note` | text | ✓ |  |  |
| `created_by` | uuid | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (qty <> 0)`
- PK: `PRIMARY KEY (id, created_at)`
- INDEX `idx_movements_card`: `(variant_id, location_id, created_at)`
- INDEX `idx_movements_ref`: `(ref_type, ref_id)`
- INDEX `idx_movements_tenant_time`: `(tenant_id, created_at)`

### stock_reservations

Stok yang ditahan untuk pesanan online yang belum dikirim. Diselesaikan oleh `consume_reservation` / `release_reservation`.

Migrasi: `0005_sales.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `order_id` | uuid |  |  | → `sales_orders.id` |
| `order_item_id` | uuid | ✓ |  | → `order_items.id` |
| `location_id` | uuid |  |  |  |
| `variant_id` | uuid |  |  |  |
| `qty` | numeric(14,3) |  |  |  |
| `status` | text |  | `'active'` | Nilai: `active`, `consumed`, `released` |
| `expires_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `resolved_at` | timestamptz | ✓ |  |  |

**Constraint & index**

- CHECK: `CHECK (qty > 0)`
- FK: `FOREIGN KEY (location_id, variant_id) REFERENCES stock_levels(location_id, variant_id)`
- PK: `PRIMARY KEY (id)`
- INDEX `idx_reservations_expiry`: `(expires_at) WHERE (status = 'active')`
- INDEX `idx_reservations_order`: `(order_id)`
- INDEX `idx_reservations_stock`: `(location_id, variant_id) WHERE (status = 'active')`

### stock_opnames

Sesi stok opname per lokasi (draft → counting → review → posted).

Migrasi: `0003_inventory.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `opname_no` | text |  |  |  |
| `location_id` | uuid |  |  | → `locations.id` |
| `scope` | text |  | `'full'` | Nilai: `full`, `category`, `selected` |
| `category_id` | uuid | ✓ |  | → `categories.id` |
| `status` | text |  | `'draft'` | Nilai: `draft`, `counting`, `review`, `posted`, `cancelled` |
| `freeze_sales` | boolean |  | `false` |  |
| `started_at` | timestamptz | ✓ |  |  |
| `posted_at` | timestamptz | ✓ |  |  |
| `created_by` | uuid | ✓ |  | → `users.id` |
| `approved_by` | uuid | ✓ |  | → `users.id` |
| `note` | text | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (tenant_id, opname_no)`

### stock_opname_lines

Hasil hitung per varian. `variance` dihitung otomatis (generated column).

Migrasi: `0003_inventory.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `opname_id` | uuid |  |  | → `stock_opnames.id` |
| `variant_id` | uuid |  |  | → `product_variants.id` |
| `system_qty` | numeric(14,3) |  |  | snapshot saat mulai hitung |
| `counted_qty` | numeric(14,3) | ✓ |  |  |
| `variance` | numeric(14,3) | ✓ |  | Generated: `(counted_qty - system_qty)` |
| `counted_by` | uuid | ✓ |  | → `users.id` |
| `counted_at` | timestamptz | ✓ |  |  |
| `note` | text | ✓ |  |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (opname_id, variant_id)`

### stock_transfers

Transfer stok antar lokasi/cabang (draft → in_transit → received).

Migrasi: `0003_inventory.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `transfer_no` | text |  |  |  |
| `from_location_id` | uuid |  |  | → `locations.id` |
| `to_location_id` | uuid |  |  | → `locations.id` |
| `status` | text |  | `'draft'` | Nilai: `draft`, `in_transit`, `received`, `cancelled` |
| `sent_at` | timestamptz | ✓ |  |  |
| `received_at` | timestamptz | ✓ |  |  |
| `created_by` | uuid | ✓ |  | → `users.id` |
| `received_by` | uuid | ✓ |  | → `users.id` |
| `note` | text | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (from_location_id <> to_location_id)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (tenant_id, transfer_no)`

### stock_transfer_lines

Item transfer: qty dikirim vs qty diterima.

Migrasi: `0003_inventory.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `transfer_id` | uuid |  |  | → `stock_transfers.id` |
| `variant_id` | uuid |  |  | → `product_variants.id` |
| `qty_sent` | numeric(14,3) |  |  |  |
| `qty_received` | numeric(14,3) | ✓ |  |  |
| `unit_cost` | numeric(14,4) |  | `0` |  |
| `note` | text | ✓ |  |  |

**Constraint & index**

- CHECK: `CHECK (qty_received >= 0)`
- CHECK: `CHECK (qty_sent > 0)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (transfer_id, variant_id)`

---

## Pembelian

### suppliers

Data pemasok.

Migrasi: `0003_inventory.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `name` | text |  |  |  |
| `contact_name` | text | ✓ |  |  |
| `phone` | text | ✓ |  |  |
| `email` | citext | ✓ |  |  |
| `address` | text | ✓ |  |  |
| `payment_terms_days` | integer |  | `0` |  |
| `archived_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`

### purchase_orders

Pesanan pembelian ke pemasok (Fase 3).

Migrasi: `0003_inventory.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `po_no` | text |  |  |  |
| `supplier_id` | uuid |  |  | → `suppliers.id` |
| `location_id` | uuid |  |  | → `locations.id` |
| `status` | text |  | `'draft'` | Nilai: `draft`, `sent`, `partially_received`, `received`, `cancelled` |
| `expected_at` | date | ✓ |  |  |
| `total` | numeric(14,2) |  | `0` |  |
| `note` | text | ✓ |  |  |
| `created_by` | uuid | ✓ |  | → `users.id` |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (tenant_id, po_no)`

### purchase_order_lines

Item PO beserta qty yang sudah diterima.

Migrasi: `0003_inventory.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `po_id` | uuid |  |  | → `purchase_orders.id` |
| `variant_id` | uuid |  |  | → `product_variants.id` |
| `uom` | text |  |  |  |
| `qty` | numeric(14,3) |  |  |  |
| `unit_price` | numeric(14,2) |  |  |  |
| `qty_received` | numeric(14,3) |  | `0` |  |

**Constraint & index**

- CHECK: `CHECK (qty > 0)`
- CHECK: `CHECK (unit_price >= 0)`
- PK: `PRIMARY KEY (id)`
- INDEX `idx_po_lines_po`: `(po_id)`

### goods_receipts

Penerimaan barang (dengan atau tanpa PO). Saat diposting menambah stok & memperbarui HPP.

Migrasi: `0003_inventory.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `receipt_no` | text |  |  |  |
| `po_id` | uuid | ✓ |  | → `purchase_orders.id`. NULL = penerimaan tanpa PO |
| `supplier_id` | uuid | ✓ |  | → `suppliers.id` |
| `location_id` | uuid |  |  | → `locations.id` |
| `status` | text |  | `'draft'` | Nilai: `draft`, `posted`, `cancelled` |
| `invoice_no` | text | ✓ |  |  |
| `received_at` | timestamptz |  | `now()` |  |
| `posted_at` | timestamptz | ✓ |  |  |
| `created_by` | uuid | ✓ |  | → `users.id` |
| `created_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (tenant_id, receipt_no)`

### goods_receipt_lines

Item penerimaan. `qty_stock_uom` & `unit_cost` sudah dalam satuan stok.

Migrasi: `0003_inventory.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `receipt_id` | uuid |  |  | → `goods_receipts.id` |
| `po_line_id` | uuid | ✓ |  | → `purchase_order_lines.id` |
| `variant_id` | uuid |  |  | → `product_variants.id` |
| `uom` | text |  |  |  |
| `qty` | numeric(14,3) |  |  |  |
| `qty_stock_uom` | numeric(14,3) |  |  | setelah konversi |
| `unit_cost` | numeric(14,4) |  |  | per satuan stok |
| `expiry_date` | date | ✓ |  |  |

**Constraint & index**

- CHECK: `CHECK (qty > 0)`
- CHECK: `CHECK (qty_stock_uom > 0)`
- CHECK: `CHECK (unit_cost >= 0)`
- PK: `PRIMARY KEY (id)`
- INDEX `idx_gr_lines_receipt`: `(receipt_id)`

---

## Kasir & Penjualan

### cashier_shifts

Shift kasir per perangkat. Maksimal 1 shift `open` per perangkat. `variance` = kas dihitung − kas seharusnya.

Migrasi: `0005_sales.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `outlet_id` | uuid |  |  | → `outlets.id` |
| `device_id` | uuid |  |  | → `devices.id` |
| `cashier_id` | uuid |  |  | → `users.id` |
| `client_shift_id` | uuid |  |  | dibuat di perangkat (offline-safe) |
| `status` | text |  | `'open'` | Nilai: `open`, `closed` |
| `opened_at` | timestamptz |  | `now()` |  |
| `opening_cash` | numeric(14,2) |  | `0` |  |
| `closed_at` | timestamptz | ✓ |  |  |
| `closed_by` | uuid | ✓ |  | → `users.id` |
| `expected_cash` | numeric(14,2) | ✓ |  |  |
| `counted_cash` | numeric(14,2) | ✓ |  |  |
| `cash_denominations` | jsonb | ✓ |  | {"100000": 3, "50000": 2, ...} |
| `variance` | numeric(14,2) | ✓ |  | Generated: `(counted_cash - expected_cash)` |
| `close_note` | text | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK ((status = 'closed') = (closed_at IS NOT NULL))`
- CHECK: `CHECK (opening_cash >= 0)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (device_id, client_shift_id)`
- INDEX `idx_shifts_outlet_time`: `(outlet_id, opened_at DESC)`
- INDEX `uq_shift_open_per_device`: UNIQUE `(device_id) WHERE (status = 'open')`

### cash_movements

Kas masuk/keluar selama shift (beli es batu, setor ke owner).

Migrasi: `0005_sales.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `shift_id` | uuid |  |  | → `cashier_shifts.id` |
| `client_id` | uuid |  |  | idempotensi dari perangkat |
| `type` | text |  |  | Nilai: `in`, `out` |
| `amount` | numeric(14,2) |  |  |  |
| `reason_code` | text |  |  | 'petty_cash', 'deposit_owner', 'supplies', ... |
| `note` | text | ✓ |  |  |
| `created_by` | uuid |  |  | → `users.id` |
| `created_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (amount > 0)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (shift_id, client_id)`

### customers

Data pelanggan minimal (nama, no. HP untuk struk WA) dengan flag consent marketing (UU PDP).

Migrasi: `0005_sales.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `name` | text | ✓ |  |  |
| `phone` | text | ✓ |  |  |
| `email` | citext | ✓ |  |  |
| `marketing_consent` | boolean |  | `false` |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `uq_customers_phone`: UNIQUE `(tenant_id, phone) WHERE (phone IS NOT NULL)`

### sales_orders

**Satu tabel untuk pesanan semua channel** (POS, marketplace, food delivery). Memuat kunci idempotensi, total, komponen biaya platform, dan payload mentah.

Migrasi: `0005_sales.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `outlet_id` | uuid |  |  | → `outlets.id` |
| `channel_account_id` | uuid |  |  | → `channel_accounts.id` |
| `order_no` | text |  |  | nomor tampil, contoh 'KMG-A-000123' |
| `external_order_id` | text | ✓ |  | ID pesanan di platform (NULL untuk POS) |
| `external_order_no` | text | ✓ |  | nomor pendek yang ditunjukkan driver |
| `device_id` | uuid | ✓ |  | → `devices.id` |
| `client_txn_id` | uuid | ✓ |  | idempotensi POS offline |
| `shift_id` | uuid | ✓ |  | → `cashier_shifts.id` |
| `cashier_id` | uuid | ✓ |  | → `users.id` |
| `customer_id` | uuid | ✓ |  | → `customers.id` |
| `order_type` | text |  |  | Nilai: `dine_in`, `takeaway`, `delivery`, `marketplace` |
| `status` | text |  | `'open'` | Nilai: `open` (POS: keranjang aktif / hold), `pending_payment` (online: belum dibayar pembeli), `confirmed` (diterima / siap diproses), `preparing`, `ready`, `shipped` (marketplace: dikirim / food: diambil driver), `completed`, `cancelled`, `returned`, `voided` |
| `payment_status` | text |  | `'unpaid'` | Nilai: `unpaid`, `partial`, `paid`, `refunded`, `partially_refunded` |
| `table_no` | text | ✓ |  |  |
| `guest_count` | smallint | ✓ |  |  |
| `held_at` | timestamptz | ✓ |  | non-NULL = hold order |
| `hold_label` | text | ✓ |  |  |
| `subtotal` | numeric(14,2) |  | `0` |  |
| `discount_total` | numeric(14,2) |  | `0` |  |
| `service_charge` | numeric(14,2) |  | `0` |  |
| `tax_total` | numeric(14,2) |  | `0` |  |
| `rounding` | numeric(14,2) |  | `0` |  |
| `total` | numeric(14,2) |  | `0` |  |
| `platform_commission` | numeric(14,2) |  | `0` |  |
| `platform_other_fees` | numeric(14,2) |  | `0` |  |
| `shipping_fee` | numeric(14,2) |  | `0` |  |
| `merchant_promo` | numeric(14,2) |  | `0` | promo ditanggung merchant |
| `platform_promo` | numeric(14,2) |  | `0` | promo ditanggung platform |
| `expected_payout` | numeric(14,2) | ✓ |  | perkiraan dana cair |
| `customer_name` | text | ✓ |  |  |
| `customer_phone` | text | ✓ |  |  |
| `note` | text | ✓ |  |  |
| `pickup_eta` | timestamptz | ✓ |  | food delivery |
| `ship_by` | timestamptz | ✓ |  | marketplace: batas kirim |
| `external_status` | text | ✓ |  | status mentah dari platform |
| `external_updated_at` | timestamptz | ✓ |  | untuk menolak event usang |
| `raw_payload` | jsonb | ✓ |  |  |
| `accepted_at` | timestamptz | ✓ |  |  |
| `completed_at` | timestamptz | ✓ |  |  |
| `cancelled_at` | timestamptz | ✓ |  |  |
| `cancel_reason` | text | ✓ |  |  |
| `voided_by` | uuid | ✓ |  | → `users.id` |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (channel_account_id, external_order_id)`
- UNIQUE: `UNIQUE (device_id, client_txn_id)`
- UNIQUE: `UNIQUE (tenant_id, order_no)`
- INDEX `idx_orders_active_online`: `(outlet_id, status) WHERE status IN ('pending_payment', 'confirmed', 'preparing', 'ready')`
- INDEX `idx_orders_channel_status`: `(channel_account_id, status)`
- INDEX `idx_orders_held`: `(outlet_id) WHERE ((held_at IS NOT NULL) AND (status = 'open'))`
- INDEX `idx_orders_outlet_time`: `(outlet_id, created_at DESC)`
- INDEX `idx_orders_shift`: `(shift_id) WHERE (shift_id IS NOT NULL)`

### order_items

Baris pesanan. Menyimpan snapshot harga & HPP saat terjual. Item channel yang belum dipetakan ditandai `is_unmapped`.

Migrasi: `0005_sales.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `order_id` | uuid |  |  | → `sales_orders.id` |
| `line_no` | smallint |  |  |  |
| `variant_id` | uuid | ✓ |  | → `product_variants.id`. NULL jika item channel belum terpetakan |
| `channel_listing_id` | uuid | ✓ |  | → `channel_listings.id` |
| `name_snapshot` | text |  |  |  |
| `qty` | numeric(14,3) |  |  |  |
| `unit_price` | numeric(14,2) |  |  |  |
| `modifier_total` | numeric(14,2) |  | `0` |  |
| `discount` | numeric(14,2) |  | `0` |  |
| `line_total` | numeric(14,2) |  |  |  |
| `unit_cost_snapshot` | numeric(14,4) |  | `0` | HPP saat terjual |
| `is_unmapped` | boolean |  | `false` |  |
| `kitchen_status` | text | ✓ |  | Nilai: `queued`, `cooking`, `done` |
| `note` | text | ✓ |  |  |

**Constraint & index**

- CHECK: `CHECK (discount >= 0)`
- CHECK: `CHECK (qty > 0)`
- CHECK: `CHECK (unit_price >= 0)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (order_id, line_no)`
- INDEX `idx_order_items_variant`: `(variant_id)`

### order_item_modifiers

Modifier yang dipilih per item pesanan (snapshot nama & harga).

Migrasi: `0005_sales.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `order_item_id` | uuid |  |  | → `order_items.id` |
| `modifier_id` | uuid | ✓ |  | → `modifiers.id` |
| `name_snapshot` | text |  |  |  |
| `qty` | smallint |  | `1` |  |
| `price_delta` | numeric(14,2) |  | `0` |  |

**Constraint & index**

- CHECK: `CHECK (qty > 0)`
- PK: `PRIMARY KEY (id)`
- INDEX `idx_oim_item`: `(order_item_id)`

### bill_splits

Pembagian tagihan (per item, rata, atau per nominal).

Migrasi: `0005_sales.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `order_id` | uuid |  |  | → `sales_orders.id` |
| `label` | text |  |  | "Bill 1", "Andi" |
| `split_type` | text |  |  | Nilai: `by_item`, `equal`, `by_amount` |
| `amount` | numeric(14,2) |  |  |  |
| `status` | text |  | `'open'` | Nilai: `open`, `paid` |
| `created_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (amount >= 0)`
- PK: `PRIMARY KEY (id)`
- INDEX `idx_bill_splits_order`: `(order_id)`

### bill_split_items

Item pesanan yang masuk ke suatu bill split.

Migrasi: `0005_sales.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `bill_split_id` | uuid |  |  | → `bill_splits.id` |
| `order_item_id` | uuid |  |  | → `order_items.id` |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `qty` | numeric(14,3) |  |  |  |

**Constraint & index**

- CHECK: `CHECK (qty > 0)`
- PK: `PRIMARY KEY (bill_split_id, order_item_id)`

### payments

Pembayaran per pesanan/split: tunai, QRIS dinamis/statis, EDC, e-wallet, transfer, atau dibayar platform.

Migrasi: `0005_sales.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `order_id` | uuid |  |  | → `sales_orders.id` |
| `bill_split_id` | uuid | ✓ |  | → `bill_splits.id` |
| `shift_id` | uuid | ✓ |  | → `cashier_shifts.id` |
| `client_payment_id` | uuid | ✓ |  | idempotensi dari perangkat |
| `method` | text |  |  | Nilai: `cash`, `qris_dynamic`, `qris_static`, `edc`, `ewallet`, `bank_transfer`, `platform` |
| `provider` | text | ✓ |  | 'xendit', 'midtrans', 'bca_edc', 'ovo', ... |
| `amount` | numeric(14,2) |  |  |  |
| `tendered` | numeric(14,2) | ✓ |  | tunai diterima |
| `change_amount` | numeric(14,2) | ✓ |  |  |
| `mdr_fee` | numeric(14,2) |  | `0` |  |
| `pg_reference` | text | ✓ |  | id transaksi payment gateway |
| `qr_string` | text | ✓ |  | payload QRIS dinamis |
| `card_last4` | character(4) | ✓ |  |  |
| `approval_code` | text | ✓ |  |  |
| `status` | text |  | `'pending'` | Nilai: `pending`, `paid`, `failed`, `expired`, `cancelled`, `refunded` |
| `expires_at` | timestamptz | ✓ |  |  |
| `paid_at` | timestamptz | ✓ |  |  |
| `raw_callback` | jsonb | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (amount > 0)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (order_id, client_payment_id)`
- UNIQUE: `UNIQUE (provider, pg_reference)`
- INDEX `idx_payments_order`: `(order_id)`
- INDEX `idx_payments_pending`: `(expires_at) WHERE (status = 'pending')`
- INDEX `idx_payments_shift_method`: `(shift_id, method) WHERE (status = 'paid')`

### refunds

Refund/void yang disetujui supervisor, opsional mengembalikan stok.

Migrasi: `0005_sales.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `order_id` | uuid |  |  | → `sales_orders.id` |
| `payment_id` | uuid | ✓ |  | → `payments.id` |
| `shift_id` | uuid | ✓ |  | → `cashier_shifts.id` |
| `amount` | numeric(14,2) |  |  |  |
| `method` | text |  |  |  |
| `restock` | boolean |  | `true` |  |
| `reason` | text |  |  |  |
| `approved_by` | uuid |  |  | → `users.id`. PIN supervisor |
| `created_by` | uuid |  |  | → `users.id` |
| `created_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (amount > 0)`
- PK: `PRIMARY KEY (id)`

### refund_lines

Item & nominal yang direfund.

Migrasi: `0005_sales.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `refund_id` | uuid |  |  | → `refunds.id` |
| `order_item_id` | uuid |  |  | → `order_items.id` |
| `qty` | numeric(14,3) |  |  |  |
| `amount` | numeric(14,2) |  |  |  |

**Constraint & index**

- CHECK: `CHECK (amount >= 0)`
- CHECK: `CHECK (qty > 0)`
- PK: `PRIMARY KEY (id)`

### shipments

Pengiriman pesanan marketplace: kurir, resi, label, status.

Migrasi: `0005_sales.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `order_id` | uuid |  |  | → `sales_orders.id` |
| `courier` | text | ✓ |  |  |
| `service_type` | text | ✓ |  |  |
| `tracking_no` | text | ✓ |  |  |
| `external_package_id` | text | ✓ |  |  |
| `label_url` | text | ✓ |  |  |
| `label_printed_at` | timestamptz | ✓ |  |  |
| `status` | text |  | `'pending'` | Nilai: `pending`, `arranged`, `label_ready`, `picked_up`, `in_transit`, `delivered`, `failed`, `returned` |
| `pickup_mode` | text | ✓ |  | Nilai: `pickup`, `dropoff` |
| `shipped_at` | timestamptz | ✓ |  |  |
| `delivered_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (order_id)`
- INDEX `idx_shipments_tracking`: `(tracking_no) WHERE (tracking_no IS NOT NULL)`

---

## Channel

### channel_accounts

Satu akun toko di satu channel, terikat ke satu outlet. Setiap outlet punya tepat satu akun `pos`. Menyimpan markup, pembulatan harga, buffer default, dan lokasi sumber stok.

Migrasi: `0004_channels.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `outlet_id` | uuid |  |  | → `outlets.id` |
| `channel` | text |  |  | Nilai: `pos`, `shopee`, `tiktokshop`, `gofood`, `grabfood`, `shopeefood`, `aggregator` |
| `channel_kind` | text |  |  | Nilai: `pos`, `marketplace`, `food_delivery` |
| `display_name` | text |  |  |  |
| `external_shop_id` | text | ✓ |  | shop_id / merchant_id di platform |
| `aggregator_provider` | text | ✓ |  | isi jika channel='aggregator' (jubelio, ginee, ...) |
| `credentials_ref` | text | ✓ |  | pointer ke Secret Manager, BUKAN token mentah |
| `token_expires_at` | timestamptz | ✓ |  |  |
| `stock_location_id` | uuid | ✓ |  | → `locations.id`. lokasi sumber stok untuk channel ini |
| `markup_pct` | numeric(6,2) |  | `0` |  |
| `price_rounding` | numeric(10,2) |  | `0` | 0 = tanpa pembulatan, 500 = ke atas per Rp500 |
| `default_buffer` | numeric(14,3) |  | `0` |  |
| `auto_accept` | boolean |  | `false` | food delivery: terima otomatis |
| `sync_stock` | boolean |  | `true` |  |
| `sync_price` | boolean |  | `false` |  |
| `status` | text |  | `'pending'` | Nilai: `pending`, `active`, `paused`, `disconnected`, `error` |
| `last_error` | text | ✓ |  |  |
| `last_order_cursor` | text | ✓ |  | cursor polling pesanan |
| `last_order_pull_at` | timestamptz | ✓ |  |  |
| `connected_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK ((channel = 'pos') = (channel_kind = 'pos'))`
- CHECK: `CHECK (default_buffer >= 0)`
- CHECK: `CHECK (markup_pct > ('-100'))`
- PK: `PRIMARY KEY (id)`
- INDEX `idx_channel_accounts_tenant`: `(tenant_id, channel)`
- INDEX `uq_channel_accounts_pos_per_outlet`: UNIQUE `(outlet_id) WHERE (channel = 'pos')`
- INDEX `uq_channel_accounts_shop`: UNIQUE `(channel, external_shop_id) WHERE (external_shop_id IS NOT NULL)`

### channel_listings

Pemetaan varian internal ↔ item/model di channel. `variant_id` NULL = belum terpetakan. Menyimpan nilai terakhir yang di-push dan versinya.

Migrasi: `0004_channels.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `channel_account_id` | uuid |  |  | → `channel_accounts.id` |
| `variant_id` | uuid | ✓ |  | → `product_variants.id`. NULL = belum terpetakan |
| `external_item_id` | text |  |  | item/product id |
| `external_model_id` | text |  | `''` | model/sku id varian; '' jika tanpa varian |
| `external_sku` | text | ✓ |  |  |
| `external_name` | text | ✓ |  |  |
| `price_override` | numeric(14,2) | ✓ |  |  |
| `safety_buffer` | numeric(14,3) | ✓ |  | NULL = pakai default akun |
| `is_available` | boolean |  | `true` |  |
| `sync_enabled` | boolean |  | `true` |  |
| `last_pushed_qty` | numeric(14,3) | ✓ |  |  |
| `last_pushed_price` | numeric(14,2) | ✓ |  |  |
| `last_pushed_version` | bigint |  | `0` |  |
| `last_synced_at` | timestamptz | ✓ |  |  |
| `last_error` | text | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (price_override >= 0)`
- CHECK: `CHECK (safety_buffer >= 0)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (channel_account_id, external_item_id, external_model_id)`
- INDEX `idx_listings_unmapped`: `(channel_account_id) WHERE (variant_id IS NULL)`
- INDEX `idx_listings_variant`: `(variant_id) WHERE (variant_id IS NOT NULL)`

---

## Integrasi & Sistem

### webhook_inbox

Payload webhook mentah dari platform. Dedupe per `(channel, dedupe_key)` dan bisa di-replay. Tanpa RLS (diproses worker lintas tenant).

Migrasi: `0006_integration_finance.sql` · RLS: ❌ (tabel sistem)

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | bigint |  |  |  |
| `tenant_id` | uuid | ✓ |  | diisi setelah channel account teridentifikasi |
| `channel` | text |  |  |  |
| `channel_account_id` | uuid | ✓ |  | → `channel_accounts.id` |
| `event_type` | text | ✓ |  |  |
| `external_event_id` | text | ✓ |  | jika platform menyediakan ID event |
| `dedupe_key` | text |  |  | external_event_id atau sha256(body) |
| `raw_headers` | jsonb |  |  |  |
| `raw_payload` | jsonb |  |  |  |
| `signature_valid` | boolean |  |  |  |
| `status` | text |  | `'received'` | Nilai: `received`, `processing`, `processed`, `failed`, `ignored` |
| `attempts` | integer |  | `0` |  |
| `last_error` | text | ✓ |  |  |
| `received_at` | timestamptz |  | `now()` |  |
| `processed_at` | timestamptz | ✓ |  |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (channel, dedupe_key)`
- INDEX `idx_inbox_account`: `(channel_account_id, received_at DESC)`
- INDEX `idx_inbox_pending`: `(received_at) WHERE status IN ('received', 'failed')`

### outbox_events

Transactional outbox: event ditulis dalam transaksi yang sama dengan perubahan data, lalu dipublikasikan ke antrean. Tanpa RLS.

Migrasi: `0006_integration_finance.sql` · RLS: ❌ (tabel sistem)

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | bigint |  |  |  |
| `tenant_id` | uuid |  |  |  |
| `aggregate_type` | text |  |  | 'stock', 'order', 'catalog', 'menu' |
| `aggregate_id` | uuid |  |  |  |
| `event_type` | text |  |  | 'stock.changed', 'order.created', ... |
| `payload` | jsonb |  | `'{}'` |  |
| `created_at` | timestamptz |  | `now()` |  |
| `published_at` | timestamptz | ✓ |  |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `idx_outbox_unpublished`: `(id) WHERE (published_at IS NULL)`

### sync_jobs

Jejak setiap push/pull ke channel beserta request/response, retry, dan status DLQ (`dead`). Tanpa RLS.

Migrasi: `0006_integration_finance.sql` · RLS: ❌ (tabel sistem)

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | bigint |  |  |  |
| `tenant_id` | uuid |  |  |  |
| `channel_account_id` | uuid |  |  | → `channel_accounts.id` |
| `channel_listing_id` | uuid | ✓ |  | → `channel_listings.id` |
| `order_id` | uuid | ✓ |  | → `sales_orders.id` |
| `job_type` | text |  |  | Nilai: `stock`, `price`, `availability`, `order_status`, `shipment`, `catalog`, `order_pull`, `stock_reconcile`, `settlement_pull` |
| `priority` | smallint |  | `5` | 1 tertinggi |
| `payload` | jsonb |  | `'{}'` |  |
| `source_version` | bigint | ✓ |  |  |
| `status` | text |  | `'queued'` | Nilai: `queued`, `running`, `succeeded`, `failed`, `skipped`, `dead` |
| `attempts` | integer |  | `0` |  |
| `next_attempt_at` | timestamptz |  | `now()` |  |
| `request_body` | jsonb | ✓ |  |  |
| `response_body` | jsonb | ✓ |  |  |
| `http_status` | integer | ✓ |  |  |
| `last_error` | text | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `finished_at` | timestamptz | ✓ |  |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `idx_sync_jobs_dead`: `(channel_account_id) WHERE (status = 'dead')`
- INDEX `idx_sync_jobs_listing`: `(channel_listing_id, created_at DESC)`
- INDEX `idx_sync_jobs_queue`: `(priority, next_attempt_at) WHERE status IN ('queued', 'failed')`

### notifications

Notifikasi in-app/push/WA/email: stok menipis, error sinkron, selisih kas, token kedaluwarsa.

Migrasi: `0006_integration_finance.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `outlet_id` | uuid | ✓ |  | → `outlets.id` |
| `user_id` | uuid | ✓ |  | → `users.id`. NULL = semua yang berhak |
| `type` | text |  |  | 'stock.low', 'sync.error', 'shift.variance', ... |
| `severity` | text |  | `'info'` | Nilai: `info`, `warning`, `critical` |
| `title` | text |  |  |  |
| `body` | text | ✓ |  |  |
| `entity_type` | text | ✓ |  |  |
| `entity_id` | uuid | ✓ |  |  |
| `channels` | text[] |  | `'{in_app}'[]` | in_app, push, whatsapp, email |
| `read_at` | timestamptz | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `idx_notifications_inbox`: `(tenant_id, user_id, created_at DESC)`

### receipt_deliveries

Pengiriman struk digital via WhatsApp/Email dengan token link publik.

Migrasi: `0006_integration_finance.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `order_id` | uuid |  |  | → `sales_orders.id` |
| `medium` | text |  |  | Nilai: `whatsapp`, `email` |
| `destination` | text |  |  |  |
| `public_token` | text |  |  | untuk link struk publik |
| `provider_msg_id` | text | ✓ |  |  |
| `status` | text |  | `'queued'` | Nilai: `queued`, `sent`, `delivered`, `read`, `failed` |
| `error` | text | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (public_token)`

---

## Keuangan

### settlements

Pencairan dana dari platform per periode: bruto, komisi, biaya, payout bersih, dan dana yang diterima bank.

Migrasi: `0006_integration_finance.sql` · RLS: ✅ · auto updated_at

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `channel_account_id` | uuid |  |  | → `channel_accounts.id` |
| `external_settlement_id` | text |  |  |  |
| `period_start` | date |  |  |  |
| `period_end` | date |  |  |  |
| `gross_amount` | numeric(14,2) |  | `0` |  |
| `commission` | numeric(14,2) |  | `0` |  |
| `shipping_fee` | numeric(14,2) |  | `0` |  |
| `ads_fee` | numeric(14,2) |  | `0` |  |
| `promo_cost` | numeric(14,2) |  | `0` |  |
| `other_fees` | numeric(14,2) |  | `0` |  |
| `adjustments` | numeric(14,2) |  | `0` |  |
| `net_payout` | numeric(14,2) |  |  |  |
| `payout_date` | date | ✓ |  |  |
| `bank_received_amount` | numeric(14,2) | ✓ |  |  |
| `bank_received_at` | date | ✓ |  |  |
| `bank_reference` | text | ✓ |  |  |
| `match_status` | text |  | `'pending'` | Nilai: `pending`, `matched`, `partial`, `mismatch`, `reviewed` |
| `reviewed_by` | uuid | ✓ |  | → `users.id` |
| `reviewed_at` | timestamptz | ✓ |  |  |
| `note` | text | ✓ |  |  |
| `raw_payload` | jsonb | ✓ |  |  |
| `created_at` | timestamptz |  | `now()` |  |
| `updated_at` | timestamptz |  | `now()` |  |

**Constraint & index**

- CHECK: `CHECK (period_end >= period_start)`
- PK: `PRIMARY KEY (id)`
- UNIQUE: `UNIQUE (channel_account_id, external_settlement_id)`
- INDEX `idx_settlements_status`: `(tenant_id, match_status)`

### settlement_lines

Rincian settlement per pesanan/biaya. `difference` = net aktual − net yang diharapkan.

Migrasi: `0006_integration_finance.sql` · RLS: ✅

| Kolom | Tipe | Null | Default | Keterangan |
|---|---|---|---|---|
| `id` | uuid |  | `gen_random_uuid()` |  |
| `tenant_id` | uuid |  | `current_tenant_id()` | → `tenants.id` |
| `settlement_id` | uuid |  |  | → `settlements.id` |
| `external_order_id` | text | ✓ |  |  |
| `order_id` | uuid | ✓ |  | → `sales_orders.id` |
| `line_type` | text |  | `'order'` | Nilai: `order`, `refund`, `adjustment`, `fee`, `ads` |
| `gross_amount` | numeric(14,2) |  | `0` |  |
| `fees` | numeric(14,2) |  | `0` |  |
| `net_amount` | numeric(14,2) |  |  |  |
| `expected_net` | numeric(14,2) | ✓ |  | dari sales_orders.expected_payout |
| `difference` | numeric(14,2) | ✓ |  | Generated: `(net_amount - expected_net)` |
| `match_status` | text |  | `'pending'` | Nilai: `pending`, `matched`, `mismatch`, `unmatched`, `reviewed` |
| `note` | text | ✓ |  |  |

**Constraint & index**

- PK: `PRIMARY KEY (id)`
- INDEX `idx_settlement_lines_ext`: `(external_order_id)`
- INDEX `idx_settlement_lines_order`: `(order_id)`
- INDEX `idx_settlement_lines_settlement`: `(settlement_id)`

---

## Fungsi

Didefinisikan di `0001_foundation.sql`, `0003_inventory.sql`, dan `0007_stock_functions.sql`.

| Fungsi | Argumen | Mengembalikan | Keterangan |
|---|---|---|---|
| `auth_find_login` | `p_email citext` | `TABLE(tenant_id uuid, user_id uuid)` | Mencari tenant dan user dari email sebelum tenant diketahui. `SECURITY DEFINER`, hanya mengembalikan ID, hanya untuk `app_rw`. |
| `auth_find_pairing_tenant` | `p_code_hash bytea` | `uuid` | Mencari tenant dari hash kode pairing. `SECURITY DEFINER`, hanya untuk `app_rw`. |
| `consume_recipe` | `p_order_item_id uuid, p_location_id uuid, p_user_id uuid DEFAULT NULL::uuid` | `integer` | Memotong bahan baku untuk satu `order_item` menu, termasuk efek modifier. Mengembalikan jumlah bahan yang dipotong. |
| `consume_reservation` | `p_reservation_id uuid, p_user_id uuid DEFAULT NULL::uuid` | `boolean` | Pesanan dikirim/diambil: reservasi → `consumed`, potong `reserved` & `on_hand`, catat ledger `sale`. Idempoten (false jika sudah diproses). |
| `create_stock_movement_partition` | `p_month date` | `void` | Membuat partisi bulanan `stock_movements_YYYYMM`. Jalankan terjadwal sebelum bulan baru. |
| `current_tenant_id` | `` | `uuid` | Tenant aktif dari setting sesi `app.tenant_id`. Dipakai sebagai default `tenant_id` dan oleh policy RLS. |
| `record_stock_movement` | `p_location_id uuid, p_variant_id uuid, p_qty numeric, p_type text, p_unit_cost numeric DEFAULT NULL::numeric, p_ref_type text DEFAULT NULL::text, p_ref_id uuid DEFAULT NULL::uuid, p_note text DEFAULT NULL::text, p_user_id uuid DEFAULT NULL::uuid` | `numeric` | **Satu-satunya pintu untuk mengubah `on_hand`.** Mengunci varian, memperbarui HPP rata-rata untuk pemasukan berbiaya, menulis ledger (dengan saldo berjalan) dan outbox `stock.changed`. Mengembalikan `on_hand` setelah pergerakan. |
| `release_expired_reservations` | `p_limit integer DEFAULT 500` | `integer` | Job berkala: melepas reservasi yang lewat `expires_at` (`FOR UPDATE SKIP LOCKED`). Mengembalikan jumlah yang dilepas. |
| `release_reservation` | `p_reservation_id uuid` | `boolean` | Pesanan batal/kedaluwarsa: reservasi → `released`, kembalikan `reserved`. Idempoten. |
| `reserve_stock` | `p_order_id uuid, p_location_id uuid, p_variant_id uuid, p_qty numeric, p_ttl interval DEFAULT NULL::interval, p_order_item_id uuid DEFAULT NULL::uuid` | `uuid` | Reservasi atomik lewat conditional UPDATE `on_hand − reserved ≥ qty`. Mengembalikan id reservasi, atau NULL jika stok tidak cukup. |
| `sellable_qty` | `p_variant_id uuid, p_location_id uuid` | `numeric` | Qty yang bisa dijual untuk varian di satu lokasi: stok biasa, min komponen untuk bundle, min bahan ÷ resep untuk menu. NULL = tidak dilacak (tak terbatas). |
| `set_updated_at` | `` | `trigger` | Trigger: mengisi `updated_at = now()` pada setiap UPDATE. |

## View

### v_channel_listing_targets

Qty & harga yang **seharusnya** dipublikasikan ke tiap listing aktif (sellable − buffer, harga × markup dengan pembulatan), dibandingkan dengan nilai terakhir yang di-push. Dipakai sync worker & rekonsiliasi.

| Kolom | Tipe |
|---|---|
| `channel_listing_id` | uuid |
| `tenant_id` | uuid |
| `channel_account_id` | uuid |
| `channel` | text |
| `variant_id` | uuid |
| `external_item_id` | text |
| `external_model_id` | text |
| `sellable` | numeric |
| `target_qty` | numeric |
| `target_price` | numeric |
| `last_pushed_qty` | numeric(14,3) |
| `last_pushed_price` | numeric(14,2) |

### v_stock_available

Stok tersedia per lokasi × varian beserta flag stok menipis, stok negatif, dan nilai persediaan.

| Kolom | Tipe |
|---|---|
| `tenant_id` | uuid |
| `location_id` | uuid |
| `variant_id` | uuid |
| `sku` | text |
| `item_name` | text |
| `on_hand` | numeric(14,3) |
| `reserved` | numeric(14,3) |
| `available` | numeric |
| `reorder_point` | numeric(14,3) |
| `is_low` | boolean |
| `is_negative` | boolean |
| `stock_value` | numeric |
| `version` | bigint |
