# Adapter: Shopee (Marketplace)

| Atribut | Nilai |
|---|---|
| Jalur akses | Shopee Open Platform: daftar sebagai developer, lalu buat app (tipe ISV/ERP) |
| Kapabilitas | `webhookPush` ✅ · `orderPull` ✅ · `stockQty` ✅ · `priceUpdate` ✅ · `shippingLabel` ✅ · `settlementApi` ✅ · `acceptReject` ❌ |
| Fase | MVP (langsung, atau via [aggregator](aggregator.md) jika approval belum keluar) |

> ⚠️ **Verifikasi:** nama endpoint, parameter, dan header di bawah mengacu ke pola Shopee Open Platform v2 secara umum. Cocokkan dengan dokumentasi resmi saat implementasi.

## 1. Autentikasi

1. Back office memanggil `POST /channels/shopee/connect`. Server membuat URL otorisasi toko dengan `partner_id`, `redirect`, `timestamp`, dan `sign`.
2. Penjual login di Shopee dan menyetujui akses. Shopee me-redirect dengan `code` dan `shop_id`.
3. Server menukar `code` dengan `access_token` + `refresh_token`.
4. Access token berumur pendek (sekitar beberapa jam) dan refresh token lebih panjang ⚠️. Job `token-refresh` berjalan setiap jam.
5. Setiap panggilan API ditandatangani dengan **HMAC-SHA256** memakai `partner_key` terhadap gabungan `partner_id + path + timestamp (+ access_token + shop_id)` ⚠️.

## 2. Webhook (Push Mechanism)

- URL push diatur di console app. Shopee memakai **satu URL per app**, jadi gunakan `POST /webhooks/shopee` dan identifikasi akun dari `shop_id` di payload.
- Verifikasi: header `Authorization` berisi HMAC-SHA256 dari `url|raw_body` dengan `partner_key` ⚠️.
- `dedupe_key`: `sha256(raw_body)`, karena payload tidak selalu membawa ID event.

| Event (contoh) ⚠️ | Aksi adapter |
|---|---|
| Order status update | `fetchOrder()` untuk detail lengkap, lalu upsert |
| Tracking number / AWB ready | Update `shipments.tracking_no`, tandai label siap dicetak |
| Item/stok berubah di Seller Center | Jalankan `stock_reconcile` untuk SKU tersebut (perubahan manual penjual = drift) |
| Penonaktifan otorisasi toko | `channel_accounts.status='disconnected'` + notifikasi Owner |

## 3. Mapping Status Pesanan ⚠️

| Status Shopee | Internal | Efek stok |
|---|---|---|
| `UNPAID` | `pending_payment` | `reserve_stock` (TTL mengikuti batas bayar, fallback 24 jam untuk COD/transfer) |
| `READY_TO_SHIP` | `confirmed` | Reservasi aktif |
| `PROCESSED` | `ready` | Resi sudah diatur |
| `SHIPPED` | `shipped` | `consume_reservation` |
| `TO_CONFIRM_RECEIVE` | `shipped` | – |
| `COMPLETED` | `completed` | – |
| `IN_CANCEL` | `confirmed` + flag `cancel_requested` | Tahan, jangan kirim |
| `CANCELLED` | `cancelled` | `release_reservation` |
| `TO_RETURN` | `returned` | Stok masuk kembali setelah QC (manual) |

## 4. Push Stok & Harga

- Granularitas: per `item_id` + `model_id` (varian). Listing tanpa varian memakai `model_id` kosong. Ini sesuai `channel_listings.external_model_id`.
- Update stok bersifat **absolut** (set nilai), bukan delta. Ini aman untuk *latest-value-wins*.
- Batch: beberapa model per panggilan ⚠️ (`maxBatchSize` dikonfigurasi, mulai 50).
- Shopee bisa memiliki **stok promo/flash sale** terpisah yang terkunci. Push stok normal tidak boleh membuat total < stok promo yang terkunci. Tangani error `validation` dengan notifikasi Admin.
- Harga: `target_price` dari `v_channel_listing_targets`. Harga promo diatur di Shopee dan tidak di-override.

## 5. Pengiriman & Cetak Resi Massal

1. `arrangeShipment(order, 'pickup' | 'dropoff')`: ambil parameter pengiriman, lalu atur pengiriman.
2. Tunggu nomor resi (bisa asinkron, datang via webhook atau polling).
3. `getShippingLabels([...orderIds])`: minta dokumen resi massal, lalu unduh PDF ⚠️ (biasanya proses 2 langkah: create job, lalu download).
4. Simpan URL label di `shipments.label_url` dan set `label_printed_at` saat dicetak.

## 6. Rate Limit

⚠️ Batas pasti per endpoint tidak dipublikasikan secara konsisten. Konfigurasi awal yang konservatif: **10 request/detik per shop**, burst 20. Turunkan otomatis saat menerima error limit.

## 7. Settlement

`listSettlements()` memakai API escrow/income per pesanan ⚠️. Field yang dipetakan: harga jual, komisi, biaya layanan, biaya transaksi, subsidi ongkir, voucher penjual, dan dana diterima. Hasilnya masuk ke `settlement_lines` per `external_order_id`.

## 8. Quirks & Catatan

- Webhook bisa datang **sebelum** detail pesanan tersedia di API. Retry `fetchOrder` dengan backoff singkat (1s, 3s, 10s).
- Pesanan COD bisa langsung `READY_TO_SHIP` tanpa `UNPAID`.
- Perubahan stok manual di Seller Center tidak memicu ledger kita. Rekonsiliasi 15 menit mendeteksinya, dan **sistem kita yang menang** (stok channel ditimpa). Tampilkan peringatan di dashboard.
- Bundle deal Shopee berbeda dengan bundle produk kita. Bundle internal dipetakan sebagai listing sendiri.

## 9. Fallback

API down → pesanan tetap masuk lewat polling saat API pulih. Selama gangguan lebih dari 15 menit, opsi "set semua stok Shopee = buffer aman" dijalankan manual oleh Admin.
