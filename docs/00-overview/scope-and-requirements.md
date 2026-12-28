# Scope & Requirements

Kebutuhan fitur per modul. Kolom **Fase** merujuk ke [`roadmap.md`](../05-roadmap/roadmap.md).

## 1. Modul Kasir (POS)

| ID | Kebutuhan | Fase |
|---|---|---|
| POS-01 | Transaksi cepat: grid produk, pencarian, keranjang, diskon | MVP |
| POS-02 | Dukungan barcode scanner (USB/Bluetooth/kamera) | MVP |
| POS-03 | Cetak struk ke thermal printer Bluetooth/LAN (ESC/POS) | MVP |
| POS-04 | Struk digital via WhatsApp (link) | MVP |
| POS-05 | Struk digital via Email | Fase 2 |
| POS-06 | Pembayaran tunai dengan kembalian | MVP |
| POS-07 | QRIS dinamis (callback otomatis dari payment gateway) | MVP |
| POS-08 | QRIS statis (konfirmasi manual) | MVP |
| POS-09 | EDC/Kartu (input manual, integrasi SDK di fase lanjut) | MVP / Fase 3 |
| POS-10 | E-Wallet & pembayaran campuran (split tender) | MVP |
| POS-11 | Buka/tutup shift kasir, hitung kas & selisih | MVP |
| POS-12 | Pencatatan kas masuk/keluar | MVP |
| POS-13 | Hold order | MVP |
| POS-14 | Split bill (per item, per orang, per nominal) | Fase 2 |
| POS-15 | Mode offline + sinkronisasi otomatis | MVP |
| POS-16 | Refund/void dengan PIN supervisor | Fase 2 |

## 2. Modul Manajemen Stok & Inventaris

| ID | Kebutuhan | Fase |
|---|---|---|
| INV-01 | Ledger stok per lokasi (append-only) | MVP |
| INV-02 | Sinkronisasi stok real-time ke semua channel | MVP |
| INV-03 | Produk varian (ukuran, warna, rasa) | MVP |
| INV-04 | Produk bundling/paket (stok dihitung dari komponen) | Fase 2 |
| INV-05 | Bahan baku & resep, perhitungan HPP/COGS | Fase 2 |
| INV-06 | Stok opname (termasuk via HP) | Fase 2 |
| INV-07 | Transfer stok antar cabang | Fase 2 |
| INV-08 | Notifikasi stok menipis | MVP |
| INV-09 | Penyesuaian & pencatatan waste | MVP |
| INV-10 | Purchase order & supplier | Fase 3 |

## 3. Modul Integrasi Omnichannel

| ID | Kebutuhan | Fase |
|---|---|---|
| OMN-01 | Shopee: tarik pesanan, sinkron stok & harga, update status | MVP |
| OMN-02 | TikTok Shop/Tokopedia: idem OMN-01 | Fase 2 |
| OMN-03 | Cetak resi massal | Fase 2 |
| OMN-04 | GrabFood & GoFood: pesanan masuk di layar POS | Fase 2 |
| OMN-05 | Auto-update ketersediaan menu saat bahan/stok habis | Fase 2 |
| OMN-06 | Harga markup khusus per aplikasi online | Fase 2 |
| OMN-07 | ShopeeFood (bergantung akses partner) | Fase 3 |

## 4. Modul Laporan & Analitik

| ID | Kebutuhan | Fase |
|---|---|---|
| RPT-01 | Laporan penjualan harian/bulanan per channel & gabungan | MVP |
| RPT-02 | Produk terlaris | MVP |
| RPT-03 | Laporan shift & kas | MVP |
| RPT-04 | Laba rugi kotor (penjualan − HPP − komisi platform) | Fase 2 |
| RPT-05 | Rekonsiliasi pencairan dana per platform | Fase 3 |
| RPT-06 | Menu engineering (popularitas × margin) | Fase 3 |

## Kebutuhan Non-Fungsional

| ID | Kebutuhan | Target |
|---|---|---|
| NFR-01 | Latensi sinkronisasi stok ke channel | p95 < 30 detik |
| NFR-02 | Notifikasi pesanan food delivery ke POS | p95 < 5 detik |
| NFR-03 | Pesanan ganda akibat webhook berulang | 0 |
| NFR-04 | Tingkat overselling pesanan online | < 0,5% |
| NFR-05 | POS tetap bisa bertransaksi saat offline | 100% fitur inti penjualan |
| NFR-06 | Lokasi data | Region Indonesia (PP 71/2019, UU PDP) |
| NFR-07 | Ketersediaan backend | ≥ 99,5% per bulan |
