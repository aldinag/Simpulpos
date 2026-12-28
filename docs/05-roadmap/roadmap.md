# Roadmap

```mermaid
gantt
  title Roadmap Pengembangan (estimasi)
  dateFormat  YYYY-MM-DD
  axisFormat  %b %Y
  section Fase 0
  Pengajuan API partner & PG        :f0a, 2027-01-04, 14d
  Rekrut merchant pilot             :f0b, 2027-01-04, 14d
  section MVP
  POS core + offline + shift        :m1, 2027-01-18, 60d
  Ledger stok + reservasi           :m2, 2027-01-18, 45d
  Shopee (langsung/aggregator)      :m3, 2027-02-15, 30d
  Laporan dasar                     :m4, 2027-03-08, 21d
  Pilot MVP                         :milestone, 2027-04-12, 0d
  section Fase 2
  Food delivery (Grab, GoFood)      :p1, 2027-04-12, 75d
  TikTok Shop / Tokopedia           :p2, 2027-04-12, 45d
  Resep, HPP, multi-outlet          :p3, 2027-04-26, 60d
  section Fase 3
  Rekonsiliasi settlement otomatis  :q1, 2027-07-12, 60d
  PO/Supplier, KDS, analitik        :q2, 2027-08-02, 120d
```

> Tanggal di atas adalah ilustrasi berbasis durasi. Sesuaikan dengan tanggal mulai tim dan **status approval API partner**, yang menjadi critical path untuk food delivery.

---

## Fase 0: Persiapan (Minggu 0–2)

- [ ] Ajukan akses partner API: Shopee Open Platform, TikTok Shop Partner, Grab, GoTo/GoBiz, ShopeeFood
- [ ] Daftar merchant di payment gateway (QRIS dinamis)
- [ ] Rekrut 3–5 merchant pilot (campuran retail & F&B, 1–2 outlet)
- [ ] Siapkan perangkat uji: 2 tipe tablet, 3 tipe printer, 2 tipe scanner
- [ ] Setup repo, CI/CD, dan environment staging di region Jakarta

## Fase 1: MVP (Bulan 1–3)

**Tujuan:** merchant pilot bisa berjualan di toko dan di Shopee tanpa overselling.

| Modul | Cakupan |
|---|---|
| POS | Penjualan, barcode, varian & modifier, hold order, diskon sederhana, tunai + QRIS dinamis/statis + EDC manual + e-wallet, struk Bluetooth/LAN, struk WA (link), buka/tutup shift, kas masuk/keluar, **offline mode** |
| Stok | Ledger, stock level per outlet, penyesuaian/waste, kartu stok, notifikasi stok menipis, **reservasi atomik** |
| Integrasi | Shopee (langsung atau via aggregator): pesanan, stok, status. Webhook inbox, rekonsiliasi, mapping channel, log sinkron |
| Laporan | Penjualan harian per channel, produk terlaris, laporan shift |
| Platform | Multi-tenant, RBAC (Owner/Admin/Kasir), koneksi channel |

### Kriteria Lolos Pilot (Exit Criteria)

| Metrik | Target |
|---|---|
| Pesanan ganda | 0 |
| Overselling pesanan online | < 0,5% |
| Latensi sinkron stok p95 | < 30 detik |
| Crash-free sessions POS | ≥ 99,5% |
| Transaksi saat offline | Berjalan tanpa error, tersinkron < 1 menit setelah online |
| Waktu transaksi tunai rata-rata | < 20 detik |
| NPS merchant pilot | ≥ 30 |

## Fase 2: Omnichannel & F&B Penuh (Bulan 4–6)

- Food delivery: **GrabFood & GoFood** (sesuai approval). Inbox pesanan di POS, toggle availability, harga markup, tiket dapur
- **TikTok Shop / Tokopedia**: pesanan, stok, cetak resi massal, update pengiriman
- **Resep & bahan baku**: auto-depletion, HPP per menu, auto-unavailable menu
- Bundling/paket
- **Multi-outlet**: transfer stok, opname via HP
- Split bill, struk via email, refund/void + PIN supervisor
- Laporan laba rugi kotor, audit log

## Fase 3: Skala & Otomasi (Bulan 7–12)

- Rekonsiliasi pencairan otomatis (settlement + mutasi bank)
- ShopeeFood (bergantung akses)
- Purchase order & supplier, saran reorder, forecasting bahan
- Kitchen Display System, self-order QR di meja, loyalti/membership
- Data warehouse + menu engineering, aplikasi mobile Owner
- Integrasi EDC via SDK
- Pemecahan modul Channel Integration menjadi service terpisah jika volume menuntut

## Rencana Pilot

1. **Minggu 1:** onboarding (import produk, mapping channel, pelatihan kasir 1 jam)
2. **Minggu 1–2:** **shadow mode**, sistem lama tetap jalan sambil sistem baru mencatat paralel
3. **Minggu 3–6:** sistem baru menjadi sistem utama, dengan check-in mingguan
4. **Minggu 6:** evaluasi terhadap exit criteria, lalu keputusan lanjut ke Fase 2
