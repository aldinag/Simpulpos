# Executive Summary

## Masalah

Pelaku usaha retail dan F&B di Indonesia berjualan sekaligus di toko fisik, marketplace (TikTok Shop/Tokopedia, Shopee), dan aplikasi pesan-antar makanan (GoFood, GrabFood, ShopeeFood). Akibatnya:

- **Overselling:** stok di satu channel habis, tetapi channel lain masih menerima pesanan.
- **Banyak tablet di kasir:** satu perangkat per aplikasi food delivery, dan pesanan sering terlewat.
- **Update menu manual:** saat bahan baku habis, menu harus dimatikan satu per satu di setiap aplikasi.
- **Laporan terpecah:** omzet, HPP, komisi platform, dan pencairan dana sulit direkonsiliasi.

## Solusi

Satu platform yang terdiri dari:

1. **Aplikasi POS** yang cepat dan tetap bisa dipakai saat offline, dengan dukungan multi-metode pembayaran (tunai, QRIS, EDC, e-wallet).
2. **Manajemen stok terpusat** berbasis ledger, termasuk varian, bundling, dan resep/bahan baku F&B.
3. **Integrasi omnichannel:** semua pesanan online masuk ke satu layar kasir, dengan stok dan ketersediaan menu tersinkron otomatis.
4. **Laporan & analitik:** penjualan per channel, laba kotor, produk terlaris, dan rekonsiliasi pencairan dana.

## Pembeda Utama

| Pembeda | Dampak |
|---|---|
| Ledger stok + reservasi atomik | Overselling ditekan hingga < 0,5% pesanan online |
| Resep → auto-unavailable menu di semua aplikasi food delivery | Tidak ada lagi pesanan untuk menu yang bahannya habis |
| Inbox pesanan terpadu di POS | Satu perangkat menggantikan 3–4 tablet |
| Rekonsiliasi settlement otomatis | Selisih pencairan dana dari platform langsung terlihat |

## Rencana Rilis (ringkas)

| Fase | Waktu | Hasil |
|---|---|---|
| Fase 0 | Minggu 0–2 | Pengajuan akses API partner, merchant pilot, payment gateway |
| MVP | Bulan 1–3 | POS + stok + 1 channel marketplace (Shopee) |
| Fase 2 | Bulan 4–6 | Food delivery, TikTok Shop/Tokopedia, resep/HPP, multi-outlet |
| Fase 3 | Bulan 7–12 | Rekonsiliasi otomatis, PO/supplier, KDS, analitik lanjutan |

Detail: [`../05-roadmap/roadmap.md`](../05-roadmap/roadmap.md)

## Risiko Terbesar

Akses API food delivery memerlukan **kemitraan resmi** yang prosesnya bisa memakan waktu berbulan-bulan. Pengajuan harus dimulai sejak hari pertama. Detail: [`../05-roadmap/risks-and-mitigation.md`](../05-roadmap/risks-and-mitigation.md)
