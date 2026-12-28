# API Examples: Alur Kritis

Contoh request/response lengkap untuk alur yang paling sensitif terhadap konsistensi data. Konvensi umum ada di [api-spec.md](api-spec.md).

---

## 1. Sinkronisasi Transaksi POS (offline)

POS menyimpan setiap transaksi di SQLite lokal, lalu mengirimnya dalam batch saat online. ID dibuat di perangkat sehingga request aman diulang.

```http
POST /api/v1/pos/sync/orders
Authorization: Bearer <kasir_jwt>
X-Device-Id: 60000000-0000-0000-0000-000000000001
Idempotency-Key: 0193c2a1-7f00-7aaa-9c1e-5b3a0d1e2f10
Content-Type: application/json
```

```json
{
  "device_id": "60000000-0000-0000-0000-000000000001",
  "orders": [
    {
      "client_txn_id": "0193c29f-1a2b-7c3d-8e4f-001122334455",
      "client_shift_id": "0193c200-0000-7000-8000-000000000001",
      "order_no": "KMG-A-000123",
      "order_type": "takeaway",
      "created_at": "2026-12-15T03:12:44Z",
      "cashier_id": "50000000-0000-0000-0000-000000000003",
      "items": [
        {
          "line_no": 1,
          "variant_id": "a0000000-0000-0000-0000-000000000005",
          "qty": "2.000",
          "unit_price": "22000.00",
          "modifiers": [
            { "modifier_id": "c1000000-0000-0000-0000-000000000001", "qty": 1, "price_delta": "5000.00" }
          ],
          "discount": "0.00",
          "line_total": "54000.00"
        },
        {
          "line_no": 2,
          "variant_id": "a0000000-0000-0000-0000-000000000003",
          "qty": "1.000",
          "unit_price": "79000.00",
          "discount": "4000.00",
          "line_total": "75000.00"
        }
      ],
      "subtotal": "129000.00",
      "discount_total": "4000.00",
      "service_charge": "0.00",
      "tax_total": "12900.00",
      "rounding": "100.00",
      "total": "142000.00",
      "payments": [
        { "client_payment_id": "0193c29f-1a2b-7c3d-8e4f-0000000000a1", "method": "cash",
          "amount": "142000.00", "tendered": "150000.00", "change_amount": "8000.00" }
      ],
      "customer_phone": "6281200000000"
    }
  ]
}
```

**Response `200`.** Hasil diberikan per pesanan, sehingga satu pesanan yang gagal tidak menggagalkan seluruh batch.

```json
{
  "results": [
    {
      "client_txn_id": "0193c29f-1a2b-7c3d-8e4f-001122334455",
      "status": "created",
      "order_id": "6a1d3c0e-2b8f-4f0a-9d41-7d3f7a0c9e11",
      "warnings": [
        { "code": "NEGATIVE_STOCK", "variant_id": "a0000000-0000-0000-0000-000000000003",
          "on_hand_after": "-1.000",
          "detail": "Stok Kaos L negatif setelah sinkron offline; channel online diset 0" }
      ]
    }
  ],
  "stock_snapshot": [
    { "variant_id": "a0000000-0000-0000-0000-000000000003", "available": "0.000", "version": 41 },
    { "variant_id": "a0000000-0000-0000-0000-000000000005", "sellable": "18.000" }
  ],
  "server_cursor": "c_2026-12-15T03:12:50.112Z_0042"
}
```

| `status` per pesanan | Arti | Aksi POS |
|---|---|---|
| `created` | Baru disimpan | Tandai tersinkron |
| `duplicate` | `client_txn_id` sudah ada | Tandai tersinkron (idempoten) |
| `rejected` | Validasi gagal (shift tidak dikenal, varian dihapus) | Tampilkan di antrean "perlu perhatian", jangan diulang otomatis |

Aturan server:
- Penjualan offline **tidak pernah ditolak karena stok**, karena barang sudah diserahkan. Stok boleh menjadi negatif. Server memicu alert dan mendorong stok 0 ke channel online.
- `created_at` dari perangkat dipakai sebagai waktu transaksi untuk laporan. Waktu server disimpan terpisah.
- Shift yang dibuat offline dikirim lebih dulu via `POST /shifts` dengan `client_shift_id` yang sama.

---

## 2. Pembayaran QRIS Dinamis

```mermaid
sequenceDiagram
  participant POS
  participant API
  participant PG as Payment Gateway
  POS->>API: POST /orders/{id}/payments (qris_dynamic)
  API->>PG: Create QR (amount, external_id=payment_id)
  PG-->>API: qr_string, expires_at
  API-->>POS: 201 {status: pending, qr_string}
  POS->>POS: Tampilkan QR
  PG->>API: POST /callbacks/payments/xendit (paid)
  API->>API: Verifikasi signature, update payment → paid
  API-->>POS: WS event payment.updated
  POS->>POS: Cetak struk
```

### 2.1 Buat pembayaran

```http
POST /api/v1/orders/6a1d3c0e-2b8f-4f0a-9d41-7d3f7a0c9e11/payments
Idempotency-Key: 0193c2b0-0000-7000-8000-00000000qr01
```

```json
{
  "client_payment_id": "0193c2b0-0000-7000-8000-0000000000b2",
  "method": "qris_dynamic",
  "amount": "142000.00",
  "bill_split_id": null
}
```

**Response `201`**

```json
{
  "id": "f3b1e9a2-6c7d-4e8f-9a0b-1c2d3e4f5a6b",
  "order_id": "6a1d3c0e-2b8f-4f0a-9d41-7d3f7a0c9e11",
  "method": "qris_dynamic",
  "provider": "xendit",
  "amount": "142000.00",
  "status": "pending",
  "qr_string": "00020101021226...6304ABCD",
  "expires_at": "2026-12-15T03:28:00Z",
  "pg_reference": "qr_6f1e..."
}
```

### 2.2 Callback dari payment gateway

```http
POST /api/v1/callbacks/payments/xendit
X-Callback-Token: <token verifikasi dari dashboard PG>
```

Server memverifikasi token atau signature sesuai provider, mencari `payments` berdasarkan `(provider, pg_reference)`, lalu:
- `pending → paid`: set `paid_at`, hitung ulang `sales_orders.payment_status`, dan kirim event WebSocket `payment.updated`.
- Status sudah `paid`: abaikan dan tetap kembalikan `200` (callback duplikat).
- Nominal tidak sama dengan `amount`: tandai `failed` dan buat notifikasi `critical`.

> ⚠️ **Verifikasi:** format callback, header verifikasi, dan masa berlaku QR berbeda antara Xendit, Midtrans, dan DOKU.

### 2.3 Polling fallback

Jika WebSocket terputus, POS melakukan polling `GET /payments/{id}` setiap 2 detik selama maksimal 5 menit. Tombol "Cek status" juga tersedia untuk kasir.

---

## 3. Terima Pesanan Online (Food Delivery)

### 3.1 Pesanan masuk → event ke POS

Webhook GrabFood diproses oleh adapter, lalu pesanan disimpan dan stok bahan direservasi per item. POS menerima event [`order.incoming`](realtime-events.md#orderincoming).

### 3.2 Kasir menerima

```http
POST /api/v1/orders/2c7e.../accept
Idempotency-Key: 0193c2c0-...
```

```json
{ "prep_minutes": 12 }
```

**Response `200`**

```json
{
  "id": "2c7e0a51-...",
  "channel": "grabfood",
  "external_order_no": "GF-512",
  "status": "preparing",
  "accepted_at": "2026-12-15T05:01:10Z",
  "pickup_eta": "2026-12-15T05:13:10Z",
  "channel_sync": { "job_id": 98121, "status": "queued" },
  "kitchen_ticket": { "print": true, "copies": 1 }
}
```

Saat pesanan diterima:
1. Status berubah menjadi `preparing`. Untuk F&B, `consume_recipe` dijalankan untuk setiap item, sehingga bahan baku terpotong.
2. Sync job `order_status` (prioritas 1) mengirim konfirmasi ke platform.
3. Jika porsi tersedia mencapai ambang, event `menu.availability.changed` dipicu dan semua channel food diperbarui.

**Response `409` jika stok berubah sejak pesanan masuk**

```json
{
  "type": "https://docs.<domain>/errors/insufficient-stock",
  "title": "Stok tidak cukup",
  "status": 409,
  "code": "INSUFFICIENT_STOCK",
  "detail": "Bahan 'Susu Segar' tersisa 120 ml, dibutuhkan 300 ml",
  "errors": [{ "field": "items[0]", "variant_id": "a0000000-0000-0000-0000-000000000005", "sellable": "0.000" }],
  "suggested_actions": ["reject:OUT_OF_STOCK", "resolve-stock"]
}
```

### 3.3 Pesanan marketplace (reservasi)

Untuk Shopee/TikTok Shop tidak ada aksi "terima". Saat webhook `order.created` masuk:
- `reserve_stock()` berhasil: status `confirmed`, dan pesanan muncul di dashboard "Perlu Dikirim".
- `reserve_stock()` mengembalikan `NULL`: flag `needs_action=true`, stok 0 dipush ke semua channel, dan notifikasi `critical` dikirim ke Admin. Admin memilih restock, membatalkan pesanan dengan alasan stok habis di platform, atau mengganti varian setelah menghubungi pembeli.

---

## 4. Posting Stok Opname

### 4.1 Input hitungan (batch dari HP)

```http
PATCH /api/v1/stock-opnames/5d2a.../lines
Idempotency-Key: ...
```

```json
{
  "lines": [
    { "variant_id": "a0000000-0000-0000-0000-000000000001", "counted_qty": "9.000" },
    { "variant_id": "a0000000-0000-0000-0000-000000000002", "counted_qty": "15.000" },
    { "variant_id": "a0000000-0000-0000-0000-000000000003", "counted_qty": "6.000", "note": "1 pcs di rak display" }
  ]
}
```

### 4.2 Review selisih

```http
GET /api/v1/stock-opnames/5d2a...?include=lines
```

```json
{
  "id": "5d2a...",
  "opname_no": "OPN-KMG-2026-12-001",
  "status": "review",
  "location_id": "30000000-0000-0000-0000-000000000001",
  "summary": { "lines": 3, "counted": 3, "with_variance": 2,
               "variance_value": "1000.00", "variance_qty_abs": "2.000" },
  "lines": [
    { "variant_id": "a0000000-0000-0000-0000-000000000001", "sku": "KB-HTM-S",
      "system_qty": "10.000", "counted_qty": "9.000", "variance": "-1.000", "variance_value": "-35000.00" },
    { "variant_id": "a0000000-0000-0000-0000-000000000003", "sku": "KB-HTM-L",
      "system_qty": "5.000", "counted_qty": "6.000", "variance": "1.000", "variance_value": "36000.00" }
  ]
}
```

### 4.3 Posting

```http
POST /api/v1/stock-opnames/5d2a.../post
Idempotency-Key: ...
```

```json
{ "approval_note": "Disetujui, selisih wajar" }
```

**Response `200`**

```json
{
  "id": "5d2a...",
  "status": "posted",
  "posted_at": "2026-12-15T10:05:00Z",
  "movements_created": 2,
  "adjusted_variants": [
    { "variant_id": "a0000000-0000-0000-0000-000000000001", "on_hand_before": "10.000", "on_hand_after": "9.000" },
    { "variant_id": "a0000000-0000-0000-0000-000000000003", "on_hand_before": "5.000", "on_hand_after": "6.000" }
  ],
  "channel_sync": { "jobs_queued": 2 }
}
```

Aturan server:
- Selisih dihitung terhadap **on_hand saat posting**, bukan `system_qty` snapshot, jika ada penjualan selama proses hitung (`freeze_sales=false`). Rumus: `adjustment = counted_qty − (system_qty + Σ pergerakan sejak snapshot)`.
- Setiap baris dengan selisih mendapat satu `record_stock_movement(..., 'opname', ...)`. Semua baris diposting dalam **satu transaksi**.
- Posting butuh izin `stock.approve` jika nilai selisih melebihi ambang tenant.
