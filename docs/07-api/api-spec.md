# API Specification v1

| Atribut | Nilai |
|---|---|
| Base URL | `https://api.<domain>/api/v1` |
| Format | JSON (UTF-8), `snake_case` |
| Auth | Bearer JWT |
| Versi | Major di path (`/v1`). Perubahan non-breaking tidak menaikkan versi |

Dokumen terkait: [Contoh alur detail](examples.md) · [Event realtime](realtime-events.md) · [Skema database](../../database/README.md)

---

## 1. Konvensi

### 1.1 Autentikasi

| Klien | Alur | Token |
|---|---|---|
| Back office (Owner/Admin) | `POST /auth/login` (email + password) | Access JWT 15 menit + refresh token 30 hari (httpOnly cookie) |
| Perangkat POS | Sekali: `POST /devices/register` (kode pairing dari back office), lalu `device_token` jangka panjang disimpan di secure storage | `device_token` |
| Kasir di POS | `POST /auth/pin-login` (`device_token` + `user_id` + PIN) | Access JWT 12 jam, terikat ke `device_id` + `outlet_id` |
| Supervisor override | `POST /auth/pin-verify` | `override_token` sekali pakai, 60 detik, berisi scope izin (misalnya `order.void`) |

Klaim JWT: `sub` (user), `tid` (tenant), `sid` (sesi), `oid` (outlet, opsional), `did` (device, opsional), `exp`.
API mengeset `app.tenant_id` dari klaim `tid` di setiap transaksi database. Izin tidak disimpan di token: izin, status user, sesi, dan perangkat dibaca dari database di setiap request, sehingga pencabutan berlaku seketika. Klien membaca izin dari `GET /me`.

Device token hanya diterima di endpoint berizin `device_token`, dan access token ditolak di sana. Token yang salah, perangkat yang dicabut, atau bisnis yang tidak aktif dijawab `401 DEVICE_REVOKED`: tablet kembali ke layar pairing. Satu perangkat hanya punya satu sesi kasir aktif, jadi login PIN berikutnya mencabut yang sebelumnya.

Batas percobaan gagal: pairing 10 kali per 15 menit per IP. PIN 5 kali per kasir per perangkat, lalu terkunci 5 menit. Keduanya dijawab `429` dengan `Retry-After`. Alamat IPv6 dihitung per blok /64.

Jika PostgreSQL atau Redis tidak terjangkau, jawabannya `503 SERVICE_UNAVAILABLE`, dan POS beralih ke login offline. `pin_version` di daftar kasir berubah setiap PIN diatur ulang, lalu tablet membuang verifier offline yang lama.

Refresh token diganti setiap dipakai. Token lama yang dipakai lagi setelah 10 detik mencabut sesinya; dalam 10 detik itu token penggantinya dikirim ulang. `POST /auth/refresh` mewajibkan header `Origin` back office.

### 1.2 Header Standar

| Header | Wajib | Keterangan |
|---|---|---|
| `Authorization: Bearer <jwt>` | Ya (kecuali webhook & callback) | |
| `Idempotency-Key: <uuid>` | Ya untuk semua `POST` yang membuat transaksi atau memicu efek eksternal | Disimpan 24 jam. Request ulang dengan key yang sama mengembalikan respons pertama. Key sama dengan body berbeda menghasilkan `409` |
| `X-Device-Id` | POS | Dicocokkan dengan klaim `did` |
| `X-Request-Id` | Opsional | Diteruskan ke log. Dibuat server jika kosong |
| `If-Match: <version>` | Untuk update master data | Optimistic locking. Jika tidak cocok, server mengembalikan `412` |

### 1.3 Pagination (cursor)

```
GET /orders?limit=50&cursor=eyJjIjoiMjAyNi0xMi0xNVQwODowMDowMFoiLCJpZCI6Ii4uLiJ9
```

```json
{
  "data": [ ... ],
  "page": { "next_cursor": "eyJ...", "has_more": true }
}
```

`limit` default 50, maksimum 200. Cursor bersifat opaque (base64 dari `created_at` + `id`).

### 1.4 Filter & Sort

`?status=confirmed,preparing&channel=grabfood&outlet_id=...&from=2026-12-01&to=2026-12-15&sort=-created_at`

### 1.5 Error: RFC 7807 (`application/problem+json`)

```json
{
  "type": "https://docs.<domain>/errors/insufficient-stock",
  "title": "Stok tidak cukup",
  "status": 409,
  "code": "INSUFFICIENT_STOCK",
  "detail": "Kaos Basic Hitam - L: tersedia 2, diminta 3",
  "instance": "/api/v1/orders/9b1.../accept",
  "request_id": "req_01JF...",
  "errors": [
    { "field": "items[0].qty", "code": "INSUFFICIENT_STOCK", "available": 2, "requested": 3 }
  ]
}
```

| HTTP | `code` (contoh) | Kapan |
|---|---|---|
| 400 | `VALIDATION_FAILED`, `PAIRING_CODE_INVALID` | Body tidak valid. Kode pairing yang salah, kedaluwarsa, dan sudah dipakai tidak dibedakan |
| 401 | `UNAUTHENTICATED`, `TOKEN_EXPIRED`, `INVALID_CREDENTIALS`, `INVALID_PIN`, `DEVICE_REVOKED` | `TOKEN_EXPIRED`: panggil `/auth/refresh`. `INVALID_PIN` juga untuk kasir yang tidak berhak di outlet itu |
| 403 | `FORBIDDEN`, `OVERRIDE_REQUIRED` | Butuh PIN supervisor |
| 404 | `NOT_FOUND` | |
| 409 | `INSUFFICIENT_STOCK`, `IDEMPOTENCY_CONFLICT`, `SHIFT_ALREADY_OPEN`, `INVALID_STATE_TRANSITION` | |
| 412 | `VERSION_MISMATCH` | `If-Match` tidak cocok |
| 422 | `BUSINESS_RULE_VIOLATION` | Contoh: tutup shift saat masih ada hold order |
| 429 | `RATE_LIMITED` | Sertakan `Retry-After` |
| 502/503 | `SERVICE_UNAVAILABLE`, `CHANNEL_UNAVAILABLE`, `PAYMENT_GATEWAY_UNAVAILABLE` | Ketergantungan eksternal gagal |

### 1.6 Tipe Data

- Uang: **string desimal** (`"22000.00"`) agar tidak kehilangan presisi di klien.
- Qty: string desimal (`"1.000"`).
- Waktu: ISO-8601 UTC (`2026-12-15T07:30:00Z`).
- ID: UUID. Untuk transaksi offline, ID dibuat oleh klien (UUIDv7).

### 1.7 Rate Limit

Per token: 600 request/menit (POS), 300 request/menit (back office). Header `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset`.

---

## 2. Katalog Endpoint

Kolom **Izin** merujuk ke `roles.permissions`. Kolom **Fase** mengikuti [roadmap](../05-roadmap/roadmap.md).

### 2.1 Auth & Perangkat

| Method | Path | Izin | Keterangan | Fase |
|---|---|---|---|---|
| POST | `/auth/login` | publik | Login back office | MVP |
| POST | `/auth/refresh` | publik (refresh cookie) | | MVP |
| POST | `/auth/logout` | login | | MVP |
| POST | `/auth/pin-login` | device_token | Login kasir di POS, sesi 12 jam | MVP |
| POST | `/auth/pin-verify` | device_token | PIN supervisor, mengembalikan `override_token` | Fase 2 |
| POST | `/devices/pairing-codes` | `device.manage` | Buat kode pairing 8 karakter, sekali pakai, berlaku 10 menit. Prefiks struk dipilih server dan tidak pernah dipakai ulang di outlet yang sama | MVP |
| POST | `/devices/register` | kode pairing | Daftarkan tablet, mengembalikan `device_token` | MVP |
| GET | `/devices` · PATCH `/devices/{id}` · POST `/devices/{id}/revoke` | `device.manage` | Izin per outlet hanya berlaku untuk perangkat outlet itu, dan daftar hanya memuat outlet yang diizinkan. Pencabutan berlaku seketika dan aman diulang | MVP |
| GET | `/devices/me/cashiers` | device_token | Identitas perangkat dan kasir yang boleh login di outletnya | MVP |
| GET | `/me` | login | Profil, izin, outlet | MVP |

### 2.2 Organisasi & Pengguna

| Method | Path | Izin | Fase |
|---|---|---|---|
| GET/POST | `/outlets` | `outlet.manage` | MVP |
| GET/PATCH | `/outlets/{id}` | `outlet.manage` | MVP |
| GET/POST | `/outlets/{id}/locations` | `outlet.manage` | MVP |
| GET/POST | `/users` · PATCH `/users/{id}` | `user.manage` | MVP |
| PUT | `/users/{id}/pin` | `user.manage` di semua outlet, lewat back office. Mencabut sesi kasir user itu | MVP |
| GET/POST/PATCH | `/roles`, `/roles/{id}` | `user.manage` | MVP |
| GET | `/audit-logs` | `audit.read` | Fase 2 |

### 2.3 Katalog

| Method | Path | Izin | Keterangan | Fase |
|---|---|---|---|---|
| GET/POST | `/categories` · PATCH/DELETE `/categories/{id}` | `catalog.write` | | MVP |
| GET | `/products` | `catalog.read` | Filter `q`, `category_id`, `type`, `barcode` | MVP |
| POST | `/products` | `catalog.write` | Produk + opsi + matriks varian dalam satu request | MVP |
| GET/PATCH | `/products/{id}` | `catalog.write` | | MVP |
| POST | `/products/{id}/archive` | `catalog.write` | | MVP |
| GET/PATCH | `/variants/{id}` | `catalog.write` | | MVP |
| GET | `/variants/lookup?barcode=` | `pos.sell` | Scan barcode | MVP |
| PUT | `/variants/{id}/bundle-components` | `catalog.write` | | Fase 2 |
| PUT | `/variants/{id}/recipe` | `catalog.write` | | Fase 2 |
| GET | `/variants/{id}/recipe/cost` | `catalog.read` | Simulasi HPP | Fase 2 |
| GET/POST/PATCH | `/modifier-groups`, `/modifier-groups/{id}` | `catalog.write` | | MVP |
| PUT | `/variants/{id}/outlet-prices/{outlet_id}` | `catalog.write` | | Fase 2 |
| POST | `/catalog/import` · GET `/catalog/export` | `catalog.write` | Excel/CSV, diproses async (`202` + job id) | MVP |

### 2.4 Inventaris

| Method | Path | Izin | Keterangan | Fase |
|---|---|---|---|---|
| GET | `/stock-levels` | `stock.read` | Filter `location_id`, `low=true`, `negative=true` | MVP |
| GET | `/stock-levels/{variant_id}/card` | `stock.read` | Kartu stok (ledger) | MVP |
| POST | `/stock-adjustments` | `stock.adjust` | Penyesuaian / waste, alasan wajib | MVP |
| GET/POST | `/goods-receipts` · POST `/goods-receipts/{id}/post` | `stock.receive` | | MVP |
| GET/POST | `/stock-transfers` | `stock.transfer` | | Fase 2 |
| POST | `/stock-transfers/{id}/send` · `/receive` · `/cancel` | `stock.transfer` | | Fase 2 |
| GET/POST | `/stock-opnames` | `stock.opname` | | Fase 2 |
| POST | `/stock-opnames/{id}/start` | `stock.opname` | Snapshot `system_qty` | Fase 2 |
| PUT | `/stock-opnames/{id}/lines/{variant_id}` | `stock.opname` | Input hitungan (bisa batch via PATCH `/lines`) | Fase 2 |
| POST | `/stock-opnames/{id}/submit` · `/post` · `/cancel` | `stock.opname` (+ `stock.approve` untuk post) | | Fase 2 |
| GET/POST | `/suppliers`, `/purchase-orders` | `purchase.manage` | | Fase 3 |

### 2.5 POS: Sinkronisasi & Penjualan

| Method | Path | Izin | Keterangan | Fase |
|---|---|---|---|---|
| GET | `/pos/bootstrap` | `pos.sell` | Katalog, harga outlet, modifier, metode bayar, pengaturan struk | MVP |
| GET | `/pos/changes?since=<cursor>` | `pos.sell` | Delta katalog, harga, stok, dan ketersediaan menu | MVP |
| POST | `/pos/sync/orders` | `pos.sell` | **Batch upload transaksi offline** (idempoten). Lihat [contoh](examples.md#1-sinkronisasi-transaksi-pos-offline) | MVP |
| POST | `/pos/sync/cash-movements` | `cash.move` | Batch kas masuk/keluar | MVP |
| GET | `/pos/held-orders` | `pos.hold` | Hold order outlet (lintas perangkat) | MVP |

### 2.6 Pesanan (semua channel)

| Method | Path | Izin | Keterangan | Fase |
|---|---|---|---|---|
| GET | `/orders` | `order.read` | Filter `channel`, `status`, `outlet_id`, `from`, `to`, `q` | MVP |
| GET | `/orders/{id}` | `order.read` | | MVP |
| POST | `/orders` | `pos.sell` | Buat pesanan online-mode dari POS (status `open`) | MVP |
| PATCH | `/orders/{id}` | `pos.sell` | Ubah item, meja, catatan (hanya `open`) | MVP |
| POST | `/orders/{id}/hold` · `/resume` | `pos.hold` | | MVP |
| POST | `/orders/{id}/splits` | `pos.split` | Buat split bill | Fase 2 |
| POST | `/orders/{id}/void` | `order.void` + `override_token` | | Fase 2 |
| POST | `/orders/{id}/refunds` | `order.refund` + `override_token` | Opsi `restock` | Fase 2 |
| POST | `/orders/{id}/accept` | `order.online.accept` | Food delivery: terima + `prep_minutes`. Lihat [contoh](examples.md#3-terima-pesanan-online-food-delivery) | Fase 2 |
| POST | `/orders/{id}/reject` | `order.online.accept` | Alasan wajib (`OUT_OF_STOCK`, `STORE_BUSY`, `CLOSED`, ...) | Fase 2 |
| POST | `/orders/{id}/mark-ready` | `order.online.accept` | | Fase 2 |
| POST | `/orders/{id}/resolve-stock` | `order.online.accept` | Pesanan "perlu tindakan": ganti item / batalkan sebagian | Fase 2 |
| POST | `/orders/{id}/receipts` | `pos.sell` | Kirim struk WA/Email `{medium, destination}` | MVP |
| GET | `/r/{public_token}` | publik | Halaman struk digital | MVP |

### 2.7 Pembayaran

| Method | Path | Izin | Keterangan | Fase |
|---|---|---|---|---|
| POST | `/orders/{id}/payments` | `pos.sell` | Semua metode. QRIS dinamis mengembalikan `qr_string`. Lihat [contoh](examples.md#2-pembayaran-qris-dinamis) | MVP |
| GET | `/payments/{id}` | `pos.sell` | Polling status (fallback jika WebSocket putus) | MVP |
| POST | `/payments/{id}/cancel` | `pos.sell` | Batalkan QR yang belum dibayar | MVP |
| POST | `/callbacks/payments/{provider}` | signature PG | Callback payment gateway, idempoten via `UNIQUE(provider, pg_reference)` | MVP |

### 2.8 Shift & Kas

| Method | Path | Izin | Keterangan | Fase |
|---|---|---|---|---|
| POST | `/shifts` | `shift.open` | Buka shift `{client_shift_id, opening_cash}`. Jika shift masih terbuka, `409 SHIFT_ALREADY_OPEN` | MVP |
| GET | `/shifts/current` | `shift.open` | | MVP |
| GET | `/shifts/{id}/summary` | `shift.close` | Ringkasan per metode bayar & `expected_cash` | MVP |
| POST | `/shifts/{id}/close` | `shift.close` | `{counted_cash, cash_denominations, close_note}` | MVP |
| POST | `/shifts/{id}/cash-movements` | `cash.move` | | MVP |
| GET | `/shifts` | `report.read` | Riwayat & selisih | MVP |

### 2.9 Channel

| Method | Path | Izin | Keterangan | Fase |
|---|---|---|---|---|
| GET | `/channels/accounts` | `channel.manage` | Status koneksi & token | MVP |
| POST | `/channels/{channel}/connect` | `channel.manage` | Mengembalikan `authorize_url` (OAuth) | MVP |
| GET | `/channels/{channel}/oauth/callback` | state token | Redirect dari platform | MVP |
| PATCH | `/channels/accounts/{id}` | `channel.manage` | Markup, pembulatan, buffer, auto-accept, sync flags | MVP |
| POST | `/channels/accounts/{id}/pause` · `/resume` · `/disconnect` | `channel.manage` | | MVP |
| POST | `/channels/accounts/{id}/pull-items` | `channel.mapping` | Tarik daftar item (async) | MVP |
| GET | `/channels/accounts/{id}/listings` | `channel.mapping` | Filter `unmapped=true`, `error=true` | MVP |
| POST | `/channels/accounts/{id}/listings/auto-match` | `channel.mapping` | Cocokkan berdasarkan SKU/barcode | MVP |
| PATCH | `/channels/listings/{id}` | `channel.mapping` | `variant_id`, `price_override`, `safety_buffer`, `sync_enabled` | MVP |
| POST | `/channels/accounts/{id}/dry-run` | `channel.mapping` | Bandingkan stok sistem dan channel tanpa push | MVP |
| POST | `/menu-availability` | `menu.toggle` | `{variant_ids[], available, outlet_id}` ke semua channel food | Fase 2 |
| GET | `/sync-jobs` | `channel.mapping` | Log sinkron, filter `status=failed,dead` | MVP |
| POST | `/sync-jobs/{id}/retry` | `channel.mapping` | | MVP |
| POST | `/webhook-inbox/{id}/replay` | `channel.admin` | | MVP |

### 2.10 Webhook Masuk (dari platform)

| Method | Path | Keterangan |
|---|---|---|
| POST | `/webhooks/{channel}/{account_id}` | Satu URL per akun channel. Verifikasi signature, simpan ke `webhook_inbox`, lalu langsung `200`. **Tanpa JWT** |
| POST | `/webhooks/{channel}` | Varian untuk platform yang hanya mendukung satu URL per aplikasi. Akun diidentifikasi dari `shop_id`/`merchant_id` di payload |
| GET/POST | `/partner/{channel}/...` | Endpoint yang **dipanggil** platform (model pull, misalnya GrabFood mengambil menu). Lihat [grabfood.md](../08-integrations/grabfood.md) |

Aturan respons: selalu `200` dalam < 1 detik setelah payload tersimpan, termasuk untuk event duplikat. Signature yang tidak valid mendapat `401` (tetap dicatat dengan `signature_valid=false`).

### 2.11 Laporan

| Method | Path | Izin | Keterangan | Fase |
|---|---|---|---|---|
| GET | `/reports/dashboard` | `report.read` | KPI hari ini vs kemarin, per channel | MVP |
| GET | `/reports/sales` | `report.read` | `group_by=day|month|channel|outlet|category`, `from`, `to` | MVP |
| GET | `/reports/top-products` | `report.read` | | MVP |
| GET | `/reports/gross-profit` | `report.read` | Penjualan − diskon − HPP − biaya platform | Fase 2 |
| GET | `/reports/menu-engineering` | `report.read` | | Fase 3 |
| GET | `/reports/stock-valuation` | `stock.read` | | Fase 2 |
| POST | `/reports/exports` | `report.read` | Excel/PDF async, mengembalikan `202` + `export_id` | MVP |
| GET | `/reports/exports/{id}` | `report.read` | Status + URL unduh bertanda tangan | MVP |

### 2.12 Settlement & Rekonsiliasi

| Method | Path | Izin | Keterangan | Fase |
|---|---|---|---|---|
| GET | `/settlements` | `finance.read` | Filter `channel`, `match_status`, periode | Fase 3 |
| GET | `/settlements/{id}` | `finance.read` | Dengan `lines` | Fase 3 |
| POST | `/settlements/pull` | `finance.manage` | Tarik ulang dari platform | Fase 3 |
| POST | `/settlements/import` | `finance.manage` | Upload file laporan pencairan (fallback) | Fase 3 |
| POST | `/settlements/{id}/bank-match` | `finance.manage` | `{bank_received_amount, bank_received_at, bank_reference}` | Fase 3 |
| POST | `/settlements/{id}/review` | `finance.manage` | Tandai sudah diperiksa + catatan | Fase 3 |

### 2.13 Notifikasi

| Method | Path | Keterangan |
|---|---|---|
| GET | `/notifications?unread=true` | |
| POST | `/notifications/{id}/read` · `/notifications/read-all` | |
| GET/PUT | `/notification-settings` | Penerima & media per tipe notifikasi |
