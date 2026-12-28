# Daftar Halaman: Owner

**Platform:** back office web + tampilan mobile (responsive, dengan aplikasi mobile di Fase 3).

| # | Halaman | Komponen utama | Fase |
|---|---|---|---|
| O-01 | **Dashboard Eksekutif** | Omzet hari ini vs kemarin, per channel & outlet, laba kotor, top produk, pesanan pending, alert | MVP |
| O-02 | Laporan Penjualan | Harian/bulanan, filter channel & outlet, gabungan/terpisah, export Excel/PDF | MVP |
| O-03 | Laba Rugi Kotor | Penjualan − diskon − HPP − komisi platform per channel | Fase 2 |
| O-04 | Produk Terlaris & Menu Engineering | Ranking, matriks popularitas × margin | MVP (ranking), Fase 3 (matriks) |
| O-05 | **Rekonsiliasi Pencairan** | Pesanan vs settlement vs dana masuk, status cocok/selisih/belum cair | Fase 3 |
| O-06 | Laporan Shift & Kas | Selisih kas per kasir, void/refund | MVP |
| O-07 | Pengaturan Harga Channel | Markup % per channel, override per item, aturan pembulatan, preview harga | Fase 2 |
| O-08 | Koneksi Channel | Hubungkan akun, status token, putuskan koneksi | MVP |
| O-09 | Outlet & Pengguna | Cabang, karyawan, role & permission, perangkat terdaftar | MVP |
| O-10 | Pajak & Struk | PB1/PPN, service charge, template struk, logo, footer | MVP |
| O-11 | Audit Log | Perubahan harga, stok manual, void, pengaturan | Fase 2 |
| O-12 | Langganan & Billing | Paket, tagihan, metode bayar (jika SaaS) | Fase 2 |

## Wireframe Kasar: Dashboard Eksekutif

```
┌──────────────────────────────────────────────────────────────────┐
│ Dashboard   [Semua outlet ▾]  [Hari ini ▾]                       │
├────────────────┬────────────────┬────────────────┬───────────────┤
│ Omzet          │ Transaksi      │ Laba kotor     │ Pending online│
│ Rp 12,4 jt     │ 318            │ Rp 6,1 jt      │ 4             │
│ ▲ 8% vs kemarin│ ▲ 5%           │ 49%            │ ⚠️ 1 > 10 mnt │
├────────────────┴────────────────┴────────────────┴───────────────┤
│ Omzet per channel (bar)          │ Top 5 produk                  │
│ POS        ████████████ 6,2 jt   │ 1. Es Kopi Susu      142      │
│ GoFood     ██████ 2,9 jt         │ 2. Croissant          61      │
│ GrabFood   ████ 1,8 jt           │ 3. Latte              54      │
│ Shopee     ██ 1,0 jt             │ ...                           │
│ ShopeeFood █ 0,5 jt              │                               │
├──────────────────────────────────┴───────────────────────────────┤
│ Alert: 3 SKU stok menipis · 1 error sinkron Shopee · selisih kas │
└──────────────────────────────────────────────────────────────────┘
```
