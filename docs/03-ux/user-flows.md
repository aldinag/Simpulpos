# User Flows

Daftar halaman per peran: [Kasir](pages-kasir.md) · [Admin Gudang](pages-admin-gudang.md) · [Owner](pages-owner.md)

## 1. Kasir: Siklus Shift

```mermaid
flowchart LR
  A[Login PIN] --> B{Shift aktif?}
  B -- tidak --> C[Buka Shift<br/>input kas awal]
  B -- ya --> D[Layar Penjualan]
  C --> D
  D --> E[Transaksi]
  E --> D
  D --> F[Kas Masuk/Keluar]
  F --> D
  D --> G[Tutup Shift<br/>hitung kas fisik]
  G --> H[Laporan Shift<br/>selisih kas]
  H --> I[Logout]
```

## 2. Kasir: Transaksi Dine-in / Takeaway

```mermaid
flowchart TD
  A[Layar Penjualan] --> B[Scan barcode / tap produk]
  B --> C{Ada varian/modifier?}
  C -- ya --> D[Pilih varian & modifier]
  C -- tidak --> E[Masuk keranjang]
  D --> E
  E --> F{Aksi}
  F -- tambah item --> B
  F -- hold --> G[Simpan ke Hold Order]
  F -- split --> H[Split Bill]
  F -- bayar --> I[Pilih metode bayar]
  H --> I
  I --> J{Metode}
  J -- Tunai --> K[Input nominal → kembalian]
  J -- QRIS dinamis --> L[Tampilkan QR → tunggu callback]
  J -- EDC/E-wallet --> M[Input referensi]
  K & L & M --> N[Transaksi selesai]
  N --> O[Cetak struk / kirim WA / Email]
  O --> A
```

## 3. Kasir: Pesanan Food Delivery

```mermaid
flowchart TD
  A[Notifikasi bunyi + badge<br/>di tab Pesanan Online] --> B[Buka detail pesanan]
  B --> C{Stok cukup?}
  C -- ya --> D[Terima + set estimasi siap]
  C -- tidak --> E[Tolak / tandai item habis]
  D --> F[Cetak tiket dapur]
  F --> G[Tandai Siap Diambil]
  G --> H[Driver ambil → selesai otomatis via webhook]
```

## 4. Admin Gudang: Stok Opname

```mermaid
flowchart LR
  A[Buat opname<br/>pilih lokasi/kategori] --> B[Snapshot stok sistem]
  B --> C[Hitung via HP<br/>scan + input qty]
  C --> D[Review selisih]
  D --> E{Setuju?}
  E -- tidak --> C
  E -- ya --> F[Posting → stock_movements type=opname]
  F --> G[Stok channel tersinkron otomatis]
```

## 5. Admin Gudang: Transfer Stok

```mermaid
flowchart LR
  A[Draft transfer<br/>cabang asal → tujuan] --> B[Kirim<br/>stok asal berkurang, status in_transit]
  B --> C[Cabang tujuan terima<br/>input qty diterima]
  C --> D{Ada selisih?}
  D -- ya --> E[Catat selisih + alasan]
  D -- tidak --> F[Selesai]
  E --> F
```

## 6. Owner: Rekonsiliasi Pencairan

```mermaid
flowchart LR
  A[Pilih platform & periode] --> B[Sistem tarik settlement]
  B --> C[Auto-match ke pesanan]
  C --> D[Tampilkan: cocok / selisih / belum cair]
  D --> E[Drill-down pesanan selisih]
  E --> F[Tandai sudah diperiksa / ekspor]
```

## 7. Owner: Hubungkan Channel Baru

```mermaid
flowchart LR
  A[Pilih platform] --> B[Login & otorisasi di platform]
  B --> C[Tarik daftar item]
  C --> D[Auto-match SKU]
  D --> E[Review item tak terpetakan]
  E --> F[Set markup & buffer]
  F --> G[Dry-run perbandingan stok]
  G --> H[Aktifkan sinkronisasi]
```
