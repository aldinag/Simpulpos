# Backlog Sprint MVP

Urutan mengikuti ketergantungan dan cakupan [Fase 1 di roadmap](../../docs/05-roadmap/roadmap.md). Owner boleh mengubah urutannya kapan saja. Sprint tidak dibatasi tanggal: selesai saat semua gerbang lolos.

| # | Sprint | Backend | Frontend / UI | Fokus QA | Status |
|---|---|---|---|---|---|
| 1 | **Perangkat dan kasir** ([rencana auth](../../docs/10-implementation-plans/auth.md) tahap 3–6) | Pairing, daftar dan cabut perangkat, PIN, daftar kasir | Login dan halaman Perangkat di web; pairing, PIN, dan login offline di POS | Kode dipakai dua tablet bersamaan, kasir outlet lain, mode pesawat | [Selesai](sprint-01.md) |
| 2 | **Organisasi dan katalog** | Outlet, user, peran, kategori, produk, varian, modifier, impor CSV | Halaman katalog dan pengguna; katalog lokal di POS (Drift) | Izin per outlet, SKU ganda, perubahan harga saat POS offline | Belum |
| 3 | **Stok** | Stok, kartu stok, penyesuaian, penerimaan barang, stok menipis | Halaman stok Admin Gudang | HPP rata-rata, penyesuaian bersamaan | Belum |
| 4 | **Penjualan offline** | Shift, sinkron transaksi, kas masuk/keluar, hold order | Layar kasir, keranjang, tunai, buka/tutup shift, antrean offline | 500 transaksi offline, tanpa duplikat, selisih kas | Belum |
| 5 | **Pembayaran dan struk** | QRIS statis, EDC manual, e-wallet, struk digital | Layar bayar, cetak ESC/POS, buka laci | Pembulatan, bayar ganda, printer putus | Belum |
| 6 | **Laporan** | Penjualan harian, produk terlaris, laporan shift, ekspor | Dashboard Owner | Angka laporan sama dengan transaksi, zona waktu | Belum |
| 7 | **Shopee** | Adapter, webhook, reservasi, sinkron stok, rekonsiliasi | Koneksi channel, mapping produk, log sinkron | Overselling, webhook ganda dan tidak berurutan | Belum |

## Yang butuh Owner

| Kebutuhan | Menghalangi |
|---|---|
| Akses partner Shopee Open Platform, atau pilihan aggregator | Sprint 7 terhadap Shopee asli. Sebelum ada, hanya bisa diuji dengan server tiruan |
| Akun payment gateway | QRIS dinamis, setelah sprint 5 |
| Akun pengirim WhatsApp | Struk lewat WhatsApp |
| Printer thermal dan tablet uji | Pengujian cetak sesungguhnya di sprint 5 |
| Domain dan pilihan cloud | Staging, ID aplikasi Android, pilot |
