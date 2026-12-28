# Anti-Overselling Strategy

Tujuan: tingkat overselling pada pesanan online **< 0,5%**, dan **0** pesanan ganda.

## 1. Model Stok

```
available          = on_hand − reserved
published_to_channel = max(0, available − safety_buffer)   // per channel_listing
```

## 2. Mekanisme

| # | Mekanisme | Implementasi |
|---|---|---|
| 1 | **Decrement atomik** | Conditional update tanpa lock eksplisit (lihat §3). Jika `rowCount = 0`, stok tidak cukup |
| 2 | **Reservasi, bukan potong langsung** | Pesanan online yang belum dikirim membuat reservasi. `on_hand` baru dipotong saat dikirim/diambil. Reservasi dilepas saat batal atau lewat TTL |
| 3 | **Safety buffer per channel** | Contoh: stok 10 dengan buffer 2, maka Shopee melihat 8. Ini meredam latensi sinkronisasi |
| 4 | **Alokasi kuota (opsional)** | Untuk flash sale, stok dialokasikan per channel |
| 5 | **Coalescing push** | 20 transaksi dalam 3 detik pada SKU sama hanya menghasilkan 1 push berisi nilai terakhir |
| 6 | **Versioning** | Setiap push membawa `version`. Job yang usang dibuang (*latest-value-wins*) |
| 7 | **Idempotensi** | `UNIQUE(channel_account_id, external_order_id)` dan `UNIQUE(device_id, client_txn_id)` |
| 8 | **Rekonsiliasi berkala** | Setiap 10–15 menit stok channel dibandingkan dengan stok sistem, lalu dikoreksi |
| 9 | **Konflik POS offline** | Penjualan offline tetap diterima. Jika stok menjadi negatif, sistem membuat alert dan mendorong stok 0 ke semua channel online |

## 3. Contoh SQL

### Reservasi atomik

```sql
UPDATE stock_levels
SET    reserved   = reserved + :qty,
       version    = version + 1,
       updated_at = now()
WHERE  location_id = :location_id
  AND  variant_id  = :variant_id
  AND  (on_hand - reserved) >= :qty
RETURNING on_hand, reserved, version;
-- rowCount = 0  →  stok tidak cukup
```

### Konsumsi reservasi saat pesanan dikirim

```sql
BEGIN;
UPDATE stock_reservations
SET    status = 'consumed'
WHERE  id = :reservation_id AND status = 'active';

UPDATE stock_levels
SET    on_hand  = on_hand - :qty,
       reserved = reserved - :qty,
       version  = version + 1
WHERE  location_id = :location_id AND variant_id = :variant_id;

INSERT INTO stock_movements (location_id, variant_id, qty, type, unit_cost, ref_type, ref_id)
VALUES (:location_id, :variant_id, -:qty, 'sale', :avg_cost, 'sales_order', :order_id);

INSERT INTO outbox_events (aggregate, event_type, payload)
VALUES ('stock', 'stock.changed', jsonb_build_object('variant_id', :variant_id));
COMMIT;
```

### Penjualan POS langsung (tanpa reservasi)

Penjualan di kasir langsung memotong `on_hand` dalam satu transaksi, karena barang diserahkan saat itu juga.

## 4. Produk Bundle & Menu Berbasis Resep

- **Bundle** tidak memiliki baris `stock_levels` sendiri. Saat dipesan, sistem mereservasi setiap komponen dalam **satu transaksi** (semua atau tidak sama sekali). Stok yang dipublikasikan = `min(available_komponen / qty_komponen)`.
- **Menu F&B** dihitung dari bahan baku. Lihat [fnb-recipe-flow.md](fnb-recipe-flow.md).
- Perubahan stok komponen atau bahan memicu perhitungan ulang semua bundle/menu yang memakainya. Gunakan indeks terbalik `component → [bundles]`.

## 5. Parameter yang Bisa Dikonfigurasi

| Parameter | Default | Level |
|---|---|---|
| `safety_buffer` | 0 (retail), 1 (barang laris) | Per channel_listing |
| `reservation_ttl` | Mengikuti batas bayar platform, fallback 60 menit | Per channel |
| `push_debounce_ms` | 3000 | Global |
| `reconcile_interval` | 15 menit | Per channel |
| `menu_unavailable_threshold` | 0 porsi | Per outlet |
