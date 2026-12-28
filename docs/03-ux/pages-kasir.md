# Daftar Halaman: Kasir

**Platform:** aplikasi POS (tablet Android sebagai prioritas, Windows sebagai opsi).
**Prinsip UX:** target ≤ 3 tap untuk transaksi umum, tombol besar, kontras tinggi, dan bisa dipakai offline.

| # | Halaman | Komponen utama | Catatan UX | Fase |
|---|---|---|---|---|
| K-01 | Login PIN | Pilih kasir, keypad PIN | Login < 3 detik | MVP |
| K-02 | Buka Shift | Input kas awal, info perangkat & outlet | Wajib sebelum transaksi | MVP |
| K-03 | **Layar Penjualan** | Grid kategori & produk, search, scan, keranjang, varian/modifier, diskon, catatan, tipe pesanan, nomor meja | Layar inti. Keranjang di kanan (tablet landscape) | MVP |
| K-04 | Daftar Hold Order | Daftar pesanan ditahan: lanjutkan, gabung, hapus | Badge jumlah di header | MVP |
| K-05 | Split Bill | Split per item, per jumlah orang, per nominal | Drag item ke bill | Fase 2 |
| K-06 | Pembayaran | Tunai (nominal cepat + kembalian), QRIS dinamis (QR + status), QRIS statis, EDC, e-wallet, pembayaran campuran | QRIS otomatis selesai saat callback diterima | MVP |
| K-07 | Struk | Cetak, kirim WA/Email, cetak ulang | Input no. HP opsional | MVP |
| K-08 | **Inbox Pesanan Online** | Tab per channel, suara notifikasi, Terima/Tolak, estimasi siap, tiket dapur, Siap Diambil | Bunyi berulang sampai ditindaklanjuti | Fase 2 |
| K-09 | Ketersediaan Menu | Toggle habis/tersedia per menu, daftar menu yang otomatis dimatikan | Sinkron ke semua aplikasi | Fase 2 |
| K-10 | Riwayat Transaksi | Cari, detail, refund/void (PIN supervisor) | | MVP (lihat), Fase 2 (refund) |
| K-11 | Kas Masuk/Keluar | Nominal, alasan (pilihan + teks) | | MVP |
| K-12 | Tutup Shift | Hitung kas per pecahan, ringkasan per metode bayar, selisih, cetak laporan | Selisih di atas ambang wajib diberi catatan | MVP |
| K-13 | Pengaturan Perangkat | Printer (Bluetooth/LAN, tes cetak), scanner, laci kas, status sinkron & antrean offline | Indikator online/offline di header semua halaman | MVP |

## Wireframe Kasar: Layar Penjualan (Tablet Landscape)

```
┌───────────────────────────────────────────────────────────────────┐
│ ☰ Outlet Kemang │ Shift: Rina │ 🟢 Online │ 🔔 Online(3) │ Hold(2) │
├──────────┬───────────────────────────────┬────────────────────────┤
│ Kategori │ 🔍 Cari / scan barcode        │ Pesanan #A-0123        │
│ ▸ Kopi   │ ┌──────┐┌──────┐┌──────┐      │ Dine-in · Meja 5       │
│   Teh    │ │Es Kopi││Latte ││Ameri-│      │ ───────────────────    │
│   Snack  │ │Susu   ││      ││cano  │      │ 2× Es Kopi Susu 44.000 │
│   Paket  │ │22.000 ││28.000││20.000│      │   + extra shot         │
│          │ └──────┘└──────┘└──────┘      │ 1× Croissant    25.000 │
│          │ ┌──────┐┌──────┐┌──────┐      │ ───────────────────    │
│          │ │ ...  ││ ...  ││HABIS │      │ Subtotal        69.000 │
│          │ └──────┘└──────┘└──────┘      │ PB1 10%          6.900 │
│          │                               │ TOTAL           75.900 │
│          │                               │ [Hold] [Split] [BAYAR] │
└──────────┴───────────────────────────────┴────────────────────────┘
```
