# Adapter: Aggregator Marketplace (MVP)

| Atribut | Nilai |
|---|---|
| Kandidat | Jubelio, Ginee, Forstok (evaluasi lewat matriks di §4) |
| Kegunaan | Menjangkau Shopee & TikTok Shop/Tokopedia di MVP sebelum approval API langsung keluar |
| Kapabilitas | Bergantung pada API publik vendor. Umumnya order pull/webhook dan update stok, tetapi tidak mencakup food delivery |
| Keputusan | [ADR-0003](../06-decisions/ADR-0003-aggregator-first-for-marketplace.md) |

> ⚠️ **Verifikasi:** ketersediaan API publik/partner, webhook, harga, dan SLA masing-masing vendor harus dikonfirmasi langsung. Sebagian vendor hanya menyediakan API untuk paket tertentu.

## 1. Model Integrasi

```mermaid
flowchart LR
  POS[Sistem kita] <-->|API aggregator| AGG[Aggregator]
  AGG <--> SP[Shopee]
  AGG <--> TT[TikTok Shop / Tokopedia]
```

- **Satu `channel_accounts` per toko marketplace**, dengan `channel='aggregator'` dan `aggregator_provider='jubelio' | 'ginee' | ...`. Toko asal disimpan di `raw_payload`/metadata pesanan (`source_marketplace`) agar laporan per channel tetap terpisah.
- Adapter aggregator mengimplementasikan interface yang sama ([adapter-design.md](adapter-design.md)), sehingga migrasi ke adapter langsung hanya mengganti `channel` akun.

## 2. Aturan Kepemilikan Data (wajib)

| Data | Sumber kebenaran | Catatan |
|---|---|---|
| Stok | **Sistem kita** | Matikan fitur "master stok" di aggregator agar tidak terjadi dua arah yang saling menimpa |
| Katalog & harga dasar | Sistem kita | Push harga hanya jika `sync_price=true` |
| Pesanan | Platform → aggregator → kita | Kita tidak membuat pesanan di aggregator |
| Resi | Aggregator / platform | Ditarik dan disimpan di `shipments` |

## 3. Pemetaan

- Status pesanan aggregator biasanya sudah dinormalisasi oleh vendor. Buat tabel mapping vendor → `InternalOrderStatus`, dengan pola yang sama seperti [shopee.md §3](shopee.md#3-mapping-status-pesanan-).
- SKU: aggregator biasanya memakai SKU internal penjual, sehingga auto-match berdasarkan `sku` biasanya tinggi.
- Latensi tambahan: platform → aggregator → kita bisa menambah detik hingga menit ⚠️. Naikkan `safety_buffer` default untuk akun aggregator (misalnya 1–2 untuk SKU laris).

## 4. Matriks Evaluasi Vendor

| Kriteria | Bobot | Vendor A | Vendor B | Vendor C |
|---|---|---|---|---|
| API publik + dokumentasi | 25% | | | |
| Webhook pesanan (vs polling saja) | 20% | | | |
| Latensi update stok | 15% | | | |
| Bisa menonaktifkan master stok vendor | 15% | | | |
| Biaya per toko/bulan | 15% | | | |
| SLA & dukungan teknis | 10% | | | |

## 5. Exit Plan (migrasi ke integrasi langsung)

1. Approval API langsung didapat, lalu adapter langsung lolos contract test di sandbox.
2. Hubungkan akun langsung dengan status `paused`, lalu tarik item dan auto-match.
3. Dry-run perbandingan stok selama 24 jam.
4. Nonaktifkan sinkron stok di aggregator, set akun aggregator `paused` dan akun langsung `active`.
5. Pantau 48 jam (overselling, latensi, error), lalu putuskan koneksi aggregator.
6. Pesanan lama tetap di akun aggregator untuk histori. Laporan per channel menggabungkan keduanya lewat `source_marketplace`.
