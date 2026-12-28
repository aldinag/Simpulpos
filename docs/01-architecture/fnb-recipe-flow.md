# F&B Flow: Bahan Baku → HPP → Ketersediaan Menu

## 1. Alur

```mermaid
flowchart TD
  A[Menu terjual<br/>POS / GoFood / GrabFood] --> B[Pecah resep jadi bahan baku]
  B --> C[stock_movements type=consumption<br/>per bahan]
  C --> D[Event ingredient.changed]
  D --> E[Cari semua menu yang memakai bahan ini]
  E --> F[Hitung porsi tersedia =<br/>min stok_bahan ÷ qty_per_porsi]
  F --> G{porsi ≤ threshold?}
  G -- ya --> H[Set menu UNAVAILABLE<br/>di POS + semua aplikasi]
  G -- tidak --> I[Pastikan menu AVAILABLE]
  J[Restock / Opname / Penerimaan barang] --> D
```

## 2. Contoh Resep

**Es Kopi Susu Gula Aren (1 porsi)**

| Bahan | Qty | Satuan | Avg cost / satuan | Biaya |
|---|---|---|---|---|
| Biji kopi | 18 | gram | Rp 250 | Rp 4.500 |
| Susu segar | 150 | ml | Rp 20 | Rp 3.000 |
| Gula aren cair | 20 | ml | Rp 40 | Rp 800 |
| Es batu | 150 | gram | Rp 2 | Rp 300 |
| Cup + sedotan + seal | 1 | pcs | Rp 1.200 | Rp 1.200 |
| **HPP** | | | | **Rp 9.800** |

Jika harga jual Rp 22.000, maka margin kotor di POS adalah Rp 12.200 (55%).

## 3. Harga Per Channel

```
harga_channel = round_up(harga_dasar × (1 + markup_pct), pembulatan)
```

| Channel | Markup | Harga Es Kopi Susu | Contoh komisi platform* | Net ke merchant |
|---|---|---|---|---|
| POS | 0% | Rp 22.000 | – | Rp 22.000 |
| GoFood | 20% | Rp 26.500 | ~20% | ~Rp 21.200 |
| GrabFood | 20% | Rp 26.500 | ~20% | ~Rp 21.200 |
| ShopeeFood | 15% | Rp 25.500 | ~20% | ~Rp 20.400 |

\* ⚠️ **Verifikasi:** angka komisi hanya ilustrasi. Gunakan kontrak aktual masing-masing merchant.

Harga juga bisa di-*override* per item per channel.

## 4. Konversi Satuan

- Bahan memiliki **satuan stok** (misalnya liter) dan **satuan resep** (misalnya ml), dengan faktor konversi.
- Penerimaan barang bisa memakai **satuan beli** (misalnya karton isi 12 liter).
- Semua konversi disimpan di tabel `uom_conversions` per varian.

## 5. Waste & Yield

- `waste_pct` di `recipe_lines` untuk susut proses. Contoh: sayuran 10%.
- Pencatatan waste harian (basi, tumpah) sebagai `stock_movements type=waste`.
- Laporan **varian teoretis vs aktual**: konsumsi menurut resep dibandingkan dengan selisih hasil opname.

## 6. Modifier yang Memengaruhi Stok

Modifier seperti "extra shot" atau "less sugar" dapat menambah atau mengurangi bahan melalui `modifier_recipe_lines`, sehingga HPP dan stok tetap akurat.
