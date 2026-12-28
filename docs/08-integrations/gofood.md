# Adapter: GoFood (Food Delivery)

| Atribut | Nilai |
|---|---|
| Jalur akses | Program integrasi partner **GoBiz / GoTo** untuk POS. Butuh kemitraan resmi dan onboarding teknis |
| Kapabilitas | `webhookPush` ✅ ⚠️ · `availabilityToggle` ✅ ⚠️ · `acceptReject` ✅ ⚠️ · `priceUpdate` (via catalog) ⚠️ · `orderPull` ⚠️ · `settlementApi` ⚠️ |
| Fase | Fase 2 (bergantung pada approval) |

> ⚠️ **Verifikasi (tingkat ketidakpastian tinggi):** dokumentasi API GoFood untuk POS tidak terbuka untuk umum. Semua detail di bawah adalah **asumsi desain** berdasarkan pola industri, yang harus diganti dengan spesifikasi resmi setelah kemitraan disetujui. Lead time approval bisa berbulan-bulan, jadi ajukan di Fase 0.

## 1. Autentikasi (asumsi) ⚠️

- Kita → GoFood: OAuth 2.0 client credentials per partner, plus identitas outlet (`outlet_id` GoBiz) di setiap request.
- GoFood → Kita: webhook dengan **signature header** (HMAC dengan secret yang didaftarkan) atau token statis.
- Onboarding merchant: outlet GoBiz dihubungkan ke partner, dengan `external_shop_id` = ID outlet GoBiz.

## 2. Webhook & Event (asumsi) ⚠️

| Event | Aksi |
|---|---|
| Pesanan baru (menunggu konfirmasi merchant) | upsert `confirmed` + reservasi + `order.incoming` |
| Pesanan dibatalkan (pelanggan/driver/sistem) | `cancelled` + release atau `waste` (lihat aturan GrabFood) |
| Driver tiba / pesanan diambil | `shipped` |
| Pesanan selesai | `completed` |
| Perubahan status menu dari dashboard GoBiz | Rekonsiliasi availability |

URL: `POST /webhooks/gofood/{account_id}` jika platform mengizinkan URL per outlet. Jika tidak, gunakan `/webhooks/gofood` dengan identifikasi dari payload.

## 3. Aksi Outbound (asumsi) ⚠️

| Aksi | Kapan |
|---|---|
| Accept + estimasi siap | Kasir menerima / auto-accept |
| Reject + alasan | `OUT_OF_STOCK`, `STORE_BUSY`, `CLOSED` |
| Mark ready (food ready) | Tombol "Siap Diambil" di POS |
| Update ketersediaan item | `menu.availability.changed` |
| Update harga/katalog | Perubahan harga atau markup |

## 4. Mapping Status (kerangka)

Status internal mengikuti pola yang sama dengan [GrabFood](grabfood.md#4-mapping-status-) (`confirmed → preparing → ready → shipped → completed / cancelled`). Isi kolom status GoFood setelah spesifikasi resmi tersedia. Status yang tidak dikenal masuk `anomaly` dan dicatat tanpa crash.

## 5. Harga & Markup

- Markup akun GoFood (contoh 20%) + pembulatan Rp500.
- ⚠️ Pastikan aturan platform terkait **paritas harga** (beberapa platform mensyaratkan harga tidak melebihi harga toko dengan selisih tertentu, atau mewajibkan pengungkapan). Konfirmasi di kontrak merchant.

## 6. Rate Limit

⚠️ Belum diketahui. Konfigurasi awal yang konservatif: **3 request/detik per outlet**.

## 7. Settlement

Kemungkinan besar melalui laporan di GoBiz (unduh). Gunakan `POST /settlements/import` sampai API tersedia ⚠️.

## 8. Fallback (default sampai API tersedia)

Sama dengan [GrabFood §9](grabfood.md#9-fallback-tanpa-api--api-down): input manual cepat di POS dengan harga markup otomatis, plus daftar menu yang harus dimatikan manual di aplikasi GoBiz.
