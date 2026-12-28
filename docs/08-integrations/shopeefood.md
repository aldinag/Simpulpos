# Adapter: ShopeeFood (Food Delivery)

| Atribut | Nilai |
|---|---|
| Jalur akses | Program partner ShopeeFood merchant (akses terbatas) ⚠️ |
| Kapabilitas | Belum diketahui. Diasumsikan setara GoFood/GrabFood setelah akses diberikan |
| Fase | Fase 3 (bergantung pada akses) |

> ⚠️ **Verifikasi (tingkat ketidakpastian sangat tinggi):** ketersediaan API integrasi POS untuk ShopeeFood di Indonesia belum dapat dipastikan dan tidak sama dengan Shopee Open Platform (marketplace). Jangan memasukkan ShopeeFood ke komitmen rilis sebelum ada konfirmasi tertulis dari Shopee.

## 1. Strategi

| Kondisi | Strategi |
|---|---|
| API partner tersedia | Implementasikan adapter mengikuti [adapter-design.md](adapter-design.md) dan pola [GrabFood](grabfood.md). Isi auth, webhook, dan mapping status dari dokumentasi resmi |
| API tidak tersedia (default) | **Mode manual-assisted** (lihat §2) |
| Tersedia via pihak ketiga resmi | Evaluasi sebagai [aggregator](aggregator.md) |

## 2. Mode Manual-Assisted (default)

Tujuan: stok, bahan baku, dan laporan tetap akurat meski tanpa API.

1. `channel_accounts` dibuat dengan `channel='shopeefood'`, `status='active'`, `credentials_ref=NULL`, dan semua flag sync `false`.
2. **Input cepat di POS:** tab Pesanan Online → ShopeeFood menampilkan grid menu dengan harga markup ShopeeFood. Kasir memasukkan nomor pesanan ShopeeFood ke `external_order_id`, sehingga duplikat input ditolak oleh constraint unik.
3. Pesanan langsung berstatus `preparing`, lalu `consume_recipe` dijalankan dan `completed` saat diambil driver.
4. **Daftar "matikan manual":** saat `menu.availability.changed` menjadi `false`, POS menampilkan menu yang harus dimatikan di aplikasi ShopeeFood Merchant, lengkap dengan tombol "Sudah dimatikan" yang tercatat di audit log.
5. **Settlement:** upload laporan pencairan dari portal merchant lewat `POST /settlements/import`.

## 3. Metrik untuk Keputusan Integrasi

Pantau pangsa pesanan ShopeeFood per merchant. Jika lebih dari 15% pesanan online dan volume input manual mengganggu operasional, naikkan prioritas negosiasi akses API.
