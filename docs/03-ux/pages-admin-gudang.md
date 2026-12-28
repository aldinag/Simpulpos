# Daftar Halaman: Admin Gudang

**Platform:** back office web (desktop) + aplikasi mobile untuk opname dan penerimaan barang.

| # | Halaman | Komponen utama | Fase |
|---|---|---|---|
| G-01 | Dashboard Stok | Stok menipis, stok negatif, nilai persediaan, selisih sinkron channel | MVP |
| G-02 | Master Produk | Produk, matriks varian (ukuran × warna), barcode, harga dasar, foto, import/export Excel | MVP |
| G-03 | Bundling / Paket | Komposisi paket, stok paket terhitung otomatis | Fase 2 |
| G-04 | Bahan Baku & Resep | Daftar bahan, satuan & konversi, resep per menu, simulasi HPP, modifier yang memengaruhi bahan | Fase 2 |
| G-05 | Penerimaan Barang | Input dari supplier (manual / dari PO), update HPP rata-rata | MVP (manual), Fase 3 (dari PO) |
| G-06 | Transfer Stok | Draft → Kirim → Terima, selisih penerimaan | Fase 2 |
| G-07 | Stok Opname | Buat sesi, hitung via scan di HP, review selisih, posting | Fase 2 |
| G-08 | Penyesuaian / Waste | Rusak, expired, sampel, alasan wajib | MVP |
| G-09 | Kartu Stok | Riwayat pergerakan per SKU per lokasi, filter tipe & tanggal | MVP |
| G-10 | **Mapping Channel** | SKU internal ↔ item channel, auto-match, daftar item tak terpetakan | MVP |
| G-11 | Log Sinkronisasi | Status push stok/harga per channel, error, retry manual, replay webhook | MVP |
| G-12 | Pengaturan Notifikasi | Reorder point per SKU, penerima (WA/email/push) | MVP |
| G-13 | Supplier & Purchase Order | Daftar supplier, PO, status penerimaan | Fase 3 |

## Wireframe Kasar: Mapping Channel

```
┌──────────────────────────────────────────────────────────────────┐
│ Mapping Channel   [Shopee ▾] [Toko: Kopi Kemang ▾]  [Auto-match] │
├──────────────────────────────────────────────────────────────────┤
│ Filter: ○ Semua  ● Belum terpetakan (4)  ○ Error sinkron (1)     │
├────────────────────────┬────────────────────────┬────────┬───────┤
│ Item di Shopee         │ SKU Internal           │ Buffer │ Status│
├────────────────────────┼────────────────────────┼────────┼───────┤
│ Kaos Basic Hitam - L   │ [ KB-HTM-L        ▾ ]  │   1    │ ✅    │
│ Kaos Basic Hitam - XL  │ [ Pilih SKU...    ▾ ]  │   –    │ ⚠️    │
│ Paket Hemat 3 Kaos     │ [ BND-HEMAT3      ▾ ]  │   0    │ ✅    │
└────────────────────────┴────────────────────────┴────────┴───────┘
```
