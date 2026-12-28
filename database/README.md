# Database

Skema PostgreSQL untuk POS Omnichannel. Target: **PostgreSQL 14+**.
Konsep & relasi: [`docs/02-database/erd.md`](../docs/02-database/erd.md) · [`data-dictionary.md`](../docs/02-database/data-dictionary.md) · [`anti-overselling.md`](../docs/01-architecture/anti-overselling.md)

## Isi Folder

```
database/
├── migrations/                       ← jalankan berurutan, sekali per environment
│   ├── 0001_foundation.sql           tenants, outlets, locations, users, roles, devices, audit_logs
│   ├── 0002_catalog.sql              categories, products, opsi & varian, bundle, resep, modifier, konversi satuan
│   ├── 0003_inventory.sql            stock_levels, stock_movements (partisi bulanan), supplier, PO,
│   │                                 penerimaan barang, opname, transfer
│   ├── 0004_channels.sql             channel_accounts, channel_listings
│   ├── 0005_sales.sql                shift, kas, customers, sales_orders, items, split bill,
│   │                                 payments, refunds, shipments, stock_reservations
│   ├── 0006_integration_finance.sql  webhook_inbox, outbox_events, sync_jobs, notifications,
│   │                                 receipt_deliveries, settlements
│   ├── 0007_stock_functions.sql      fungsi stok + view v_stock_available, v_channel_listing_targets
│   ├── 0008_row_level_security.sql   isolasi tenant (RLS)
│   └── 0009_auth.sql                 sesi login, pairing perangkat, pencarian sebelum tenant diketahui
├── seeds/
│   └── 0001_dev_seed.sql             data demo (JANGAN di production)
├── tests/
│   ├── 0001_stock_and_rls_test.sql   13 uji fungsional (auto-rollback)
│   ├── 0002_concurrent_reservation.sql  uji race condition 2 sesi
│   └── 0003_auth_test.sql            4 uji auth (auto-rollback)
└── tools/
    ├── migrate.mjs                   penerap migrasi (pnpm db:migrate)
    ├── test.sh                       penjalan semua uji (pnpm db:test)
    └── gen_data_dictionary.py        generator docs/02-database/data-dictionary.md
```

Ringkasan: **57 tabel** (ditambah 1 partisi default ledger), 12 fungsi (8 fungsi stok, 2 utilitas, 2 pencarian login), 2 view.

## Menjalankan Secara Lokal

Langkah setup ada di [README root](../README.md). `pnpm db:migrate` menerapkan migrasi yang belum dijalankan dan menolak file yang berubah setelah diterapkan. Setiap file migrasi harus berisi satu blok `BEGIN; ... COMMIT;`.

`pnpm db:test` menjalankan semua uji di database sementara. Output yang diharapkan: `T1 OK` sampai `T13 OK`, `A1 OK` sampai `A4 OK`, lalu `Uji race OK`.

> Status verifikasi: semua migrasi, seed, dan kedua file uji lolos di PostgreSQL 14 (15 Des 2026).

Jangan mengubah migrasi yang sudah dijalankan. Buat file baru dengan nomor berikutnya.

## Memperbarui Data Dictionary

[`docs/02-database/data-dictionary.md`](../docs/02-database/data-dictionary.md) dibuat otomatis dari skema. Setelah menambah migrasi, jalankan dari folder root repo `simpul-platform/`:

```bash
python3 database/tools/gen_data_dictionary.py --fresh
```

`--fresh` membuat database sementara di server PostgreSQL lokal, menjalankan semua migrasi, menulis dokumen, lalu menghapus database itu. Syaratnya `psql` ada di PATH dan user Anda boleh membuat database. Jika sudah punya database yang dimigrasi, pakai `--db <nama>`. Untuk koneksi lain, tambahkan argumen psql setelah `--`, misalnya `--fresh -- -h localhost -U postgres`.

Tipe, default, constraint, index, dan RLS diambil dari katalog PostgreSQL. Kolom Keterangan diambil dari komentar inline `-- ...` di file migrasi. Tabel baru wajib didaftarkan ke `DOMAINS` di script (beserta deskripsinya), karena script sengaja gagal jika ada tabel yang belum dipetakan. Dengan begitu dokumen tidak bisa diam-diam tertinggal dari skema.

## Konvensi

| Hal | Konvensi |
|---|---|
| Primary key | `uuid` (`gen_random_uuid()`). Tabel log volume tinggi memakai `bigint identity` |
| Uang | `numeric(14,2)`. HPP `numeric(14,4)` |
| Qty | `numeric(14,3)`, mendukung gram/ml |
| Enum | `text` + `CHECK`, mudah ditambah lewat migrasi baru |
| Waktu | `timestamptz`, disimpan dalam UTC dan ditampilkan sesuai `tenants.timezone` |
| Tenant | Setiap tabel bisnis punya `tenant_id` dengan default `current_tenant_id()` |
| Soft delete | `archived_at` untuk master data. Data transaksi tidak pernah dihapus |
| Idempotensi | `UNIQUE(channel_account_id, external_order_id)`, `UNIQUE(device_id, client_txn_id)`, `UNIQUE(provider, pg_reference)`, `UNIQUE(channel, dedupe_key)` |

## Peran Database & Multi-tenancy

RLS aktif untuk semua tabel yang punya `tenant_id`, kecuali tabel sistem worker (`webhook_inbox`, `outbox_events`, `sync_jobs`). Peran dibuat oleh DBA/Terraform, bukan oleh migrasi:

| Peran | Dipakai oleh | Hak |
|---|---|---|
| `app_migrator` | Pipeline migrasi | Pemilik semua objek |
| `app_rw` | API (NestJS) | `SELECT/INSERT/UPDATE/DELETE` dan `EXECUTE` fungsi. **Bukan pemilik**, sehingga tunduk pada RLS |
| `app_worker` | Worker webhook, sync, dan rekonsiliasi | `BYPASSRLS`, karena memproses lintas tenant |
| `app_readonly` | BI / replica laporan | `SELECT` saja, tetap tunduk pada RLS |

```sql
CREATE ROLE app_rw LOGIN PASSWORD :'app_rw_password';
CREATE ROLE app_worker LOGIN BYPASSRLS PASSWORD :'app_worker_password';
GRANT USAGE ON SCHEMA public TO app_rw, app_worker;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO app_rw, app_worker;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA public TO app_rw, app_worker;
```

Di setiap request, API mengeset tenant **di dalam transaksi**:

```sql
BEGIN;
SELECT set_config('app.tenant_id', '<tenant uuid dari JWT>', true);  -- true = lokal transaksi
-- ... query ...
COMMIT;
```

Tanpa `app.tenant_id`, `app_rw` melihat **0 baris** (diuji di T13).

> ⚠️ Karena `set_config(..., true)` berlaku per transaksi, pastikan connection pooler (PgBouncer mode `transaction`) dan ORM selalu membungkus query dalam transaksi.

## Fungsi Stok

**Semua perubahan stok wajib lewat fungsi ini.** Jangan `UPDATE stock_levels.on_hand` langsung. Setiap fungsi juga menulis `outbox_events (stock.changed)` dalam transaksi yang sama.

| Fungsi | Kegunaan | Return |
|---|---|---|
| `record_stock_movement(location, variant, qty, type, unit_cost?, ref_type?, ref_id?, note?, user?)` | Satu-satunya pintu untuk mengubah `on_hand`: menulis ledger, memperbarui HPP rata-rata untuk `purchase/opening/transfer_in`, dan menulis outbox | `on_hand` baru |
| `reserve_stock(order, location, variant, qty, ttl?, order_item?)` | Reservasi atomik pesanan online | `uuid` reservasi, atau **`NULL` jika stok tidak cukup** |
| `consume_reservation(reservation, user?)` | Pesanan dikirim/diambil: potong `on_hand` dan `reserved` | `true`, atau `false` jika sudah diproses |
| `release_reservation(reservation)` | Pesanan batal | `true` / `false` |
| `release_expired_reservations(limit?)` | Job setiap 1 menit | Jumlah reservasi yang dilepas |
| `consume_recipe(order_item, location, user?)` | Potong bahan baku menu F&B, termasuk modifier | Jumlah baris bahan |
| `sellable_qty(variant, location)` | Qty yang bisa dijual: barang, bundle (dari komponen), atau menu (dari resep) | `numeric`, atau `NULL` jika tidak dilacak |
| `create_stock_movement_partition(month)` | Membuat partisi ledger bulanan | – |

### Contoh: Pesanan Shopee masuk

```sql
BEGIN;
SELECT set_config('app.tenant_id', :tenant, true);

INSERT INTO sales_orders (...) VALUES (...)
ON CONFLICT (channel_account_id, external_order_id) DO NOTHING   -- webhook duplikat
RETURNING id;

SELECT reserve_stock(:order_id, :location_id, :variant_id, :qty, interval '60 minutes');
-- NULL → tandai pesanan "perlu tindakan" + push stok 0 ke channel
COMMIT;
```

### Contoh: Penjualan POS (tanpa reservasi)

```sql
SELECT record_stock_movement(:location_id, :variant_id, -2, 'sale', NULL, 'sales_order', :order_id, NULL, :cashier_id);
SELECT consume_recipe(:order_item_id, :location_id, :cashier_id);   -- untuk menu F&B
```

### Contoh: Qty dan harga target untuk sync worker

```sql
SELECT channel_listing_id, channel, external_item_id, external_model_id, target_qty, target_price
FROM v_channel_listing_targets
WHERE variant_id = :variant_id
  AND (target_qty IS DISTINCT FROM last_pushed_qty OR target_price IS DISTINCT FROM last_pushed_price);
```

## Job Terjadwal

| Job | Jadwal | Perintah |
|---|---|---|
| Partisi ledger bulan depan | Harian (idempoten) | `SELECT create_stock_movement_partition((now() + interval '1 month')::date);` |
| Lepas reservasi kedaluwarsa | Setiap 1 menit | `SELECT release_expired_reservations();` |
| Publish outbox | Terus-menerus (worker) | `SELECT ... FROM outbox_events WHERE published_at IS NULL ORDER BY id LIMIT 500 FOR UPDATE SKIP LOCKED` lalu publish dan isi `published_at` |
| Verifikasi ledger vs snapshot | Harian | Bandingkan `stock_levels.on_hand` dengan `SUM(stock_movements.qty)` per lokasi × varian, dan alert jika ada selisih |

> Saat migrasi pertama, semua ledger masuk ke `stock_movements_default`. Buat partisi bulan berjalan dan bulan depan **sebelum** go-live, karena PostgreSQL tidak bisa membuat partisi yang rentangnya tumpang-tindih dengan baris di partisi default.
