# Adapter: TikTok Shop / Tokopedia (Marketplace)

| Atribut | Nilai |
|---|---|
| Jalur akses | **TikTok Shop Partner Center**: daftar sebagai developer/ISV, buat app, dan minta scope (product, order, logistics, finance) |
| Kapabilitas | `webhookPush` ✅ · `orderPull` ✅ · `stockQty` ✅ · `priceUpdate` ✅ · `shippingLabel` ✅ · `settlementApi` ✅ |
| Fase | Fase 2 |

> ⚠️ **Verifikasi (penting):** setelah Tokopedia bergabung dengan TikTok Shop, integrasi seller Tokopedia diarahkan ke TikTok Shop Partner API. Pastikan (1) toko Tokopedia merchant sudah termigrasi dan bisa diotorisasi lewat Partner API, dan (2) API Tokopedia lama (Tokopedia Open API) tidak lagi menerima integrasi baru. Konfirmasi ke partner manager sebelum estimasi.

## 1. Autentikasi

1. Server membuat URL otorisasi dengan `app_key` + `state`.
2. Penjual menyetujui akses, lalu callback mengembalikan `code`.
3. Server menukar `code` dengan `access_token` + `refresh_token` + daftar **shop cipher** / shop id ⚠️.
4. Satu otorisasi bisa mencakup beberapa toko. Buat satu `channel_accounts` per toko.
5. Setiap request ditandatangani **HMAC-SHA256** dengan `app_secret` atas path + parameter terurut + body ⚠️.

## 2. Webhook

- URL webhook didaftarkan per app. Gunakan `POST /webhooks/tiktokshop` dan identifikasi akun dari `shop_id` di payload.
- Verifikasi: header `Authorization` = HMAC-SHA256(`app_key + raw_body`, `app_secret`) ⚠️.
- `dedupe_key`: ID event jika ada, jika tidak `sha256(raw_body)`.

| Event (contoh) ⚠️ | Aksi adapter |
|---|---|
| Order status change | `fetchOrder()` lalu upsert |
| Cancellation / return request | Upsert + flag `cancel_requested` / `return_requested` |
| Package / tracking update | Update `shipments` |
| Product status change (dibekukan, ditolak QC) | `channel_listings.sync_enabled=false` + notifikasi |
| Seller deauthorization | `disconnected` |

## 3. Mapping Status Pesanan ⚠️

| Status TikTok Shop | Internal | Efek stok |
|---|---|---|
| `UNPAID` | `pending_payment` | `reserve_stock` |
| `ON_HOLD` | `pending_payment` | Reservasi aktif (masa tunggu verifikasi/pembatalan) |
| `AWAITING_SHIPMENT` | `confirmed` | Reservasi aktif |
| `AWAITING_COLLECTION` | `ready` | – |
| `IN_TRANSIT` | `shipped` | `consume_reservation` |
| `DELIVERED` | `shipped` | – |
| `COMPLETED` | `completed` | – |
| `CANCELLED` | `cancelled` | `release_reservation` (atau restock jika sudah dikirim) |

## 4. Push Stok & Harga

- Granularitas: `product_id` + `sku_id`, dipetakan ke `external_item_id` + `external_model_id`.
- Stok bisa **per gudang** penjual ⚠️. Petakan gudang TikTok ke `channel_accounts.stock_location_id` (satu akun = satu gudang sumber). Multi-gudang menjadi Fase 3.
- Update bersifat absolut. Batch beberapa SKU per produk dalam satu panggilan.
- Produk yang sedang dalam review/QC platform bisa menolak update. Klasifikasikan sebagai `validation` dan coba lagi saat status aktif.

## 5. Pengiriman & Resi

- Sebagian besar pesanan memakai logistik platform: `arrangeShipment` mengatur pickup/drop-off, lalu label diambil per package ⚠️.
- Satu pesanan bisa terpecah menjadi **beberapa package**. Model `shipments` 1:1 saat ini cukup untuk MVP Fase 2. Perluas menjadi 1:N jika split package sering terjadi.

## 6. Rate Limit

⚠️ Konfigurasi awal: **20 request/detik per app**, dibagi rata per toko aktif. Hormati header/kode limit jika tersedia.

## 7. Settlement

Finance API menyediakan statement/transaksi per pesanan ⚠️. Petakan ke `settlements` (per statement) dan `settlement_lines` (per pesanan, termasuk biaya affiliate/komisi kreator jika ada, yang masuk ke `other_fees`).

## 8. Quirks

- Pesanan dari **live/affiliate** mengandung komisi kreator. Simpan di `platform_other_fees` agar laba kotor akurat.
- Promo/voucher bisa ditanggung platform, penjual, atau co-funded. Pisahkan `merchant_promo` dan `platform_promo`.
- Event bisa datang tidak berurutan. Wajib cek `update_time` (`external_updated_at`).

## 9. Migrasi dari aggregator

Jika MVP memakai aggregator untuk Tokopedia: jalankan dry-run perbandingan stok, nonaktifkan sync di aggregator, aktifkan adapter langsung, lalu pantau 48 jam.
