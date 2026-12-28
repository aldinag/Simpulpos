# Adapter: GrabFood (Food Delivery)

| Atribut | Nilai |
|---|---|
| Jalur akses | **Grab Partner / GrabFood POS Integration**: butuh pengajuan dan approval sebagai integration partner |
| Kapabilitas | `webhookPush` ✅ · `menuPullByPlatform` ✅ ⚠️ · `availabilityToggle` ✅ · `acceptReject` ✅ · `priceUpdate` (via menu) · `orderPull` terbatas ⚠️ · `settlementApi` ⚠️ |
| Fase | Fase 2 |

> ⚠️ **Verifikasi:** model integrasi GrabFood untuk POS umumnya **dua arah**. Grab memanggil endpoint milik partner (menu, pesanan) dan partner memanggil API Grab (status, notifikasi update menu). Detail endpoint, scope, dan SLA hanya tersedia setelah onboarding partner.

## 1. Autentikasi (dua arah) ⚠️

| Arah | Mekanisme |
|---|---|
| Kita → Grab | OAuth 2.0 **client credentials** (`client_id`, `client_secret` dari Grab), token bearer berumur pendek, di-cache sampai mendekati kedaluwarsa |
| Grab → Kita | Grab memanggil endpoint partner dengan kredensial yang **kita** terbitkan, misalnya bearer token dari endpoint token partner atau secret bersama. Verifikasi setiap request |

Pemetaan merchant: `merchantID` Grab ↔ `channel_accounts.external_shop_id`. Onboarding merchant dilakukan dengan menghubungkan outlet di dashboard Grab dan partner ⚠️.

## 2. Endpoint yang Kita Sediakan (dipanggil Grab) ⚠️

| Path (internal) | Fungsi |
|---|---|
| `POST /partner/grabfood/oauth/token` | Menerbitkan token untuk Grab (jika model ini dipakai) |
| `GET /partner/grabfood/merchants/{merchantID}/menu` | **Grab menarik menu**: `adapter.renderMenu(NormalizedMenu)` dari katalog + harga markup + availability |
| `POST /partner/grabfood/orders` | Pesanan baru (submit order) → `webhook_inbox` → antrean |
| `PUT /partner/grabfood/orders/{orderID}/state` | Perubahan state pesanan (driver ditugaskan, dibatalkan, selesai) |
| `POST /partner/grabfood/menu-sync-webhook` | Hasil sinkron menu (sukses/gagal per item) |

Semua endpoint ini diproses seperti webhook: verifikasi, simpan ke inbox, balas cepat.

## 3. Alur Pesanan

```mermaid
sequenceDiagram
  participant G as Grab
  participant W as Webhook/Partner API
  participant O as Order Module
  participant P as POS
  G->>W: Submit order
  W-->>G: 200
  W->>O: upsert + reserve bahan/stock
  O->>P: WS order.incoming (accept_deadline)
  alt auto_accept = true
    O->>G: Accept (prep time default)
  else kasir menerima
    P->>O: POST /orders/{id}/accept {prep_minutes}
    O->>G: Accept + estimasi
  end
  P->>O: mark-ready
  O->>G: Mark order ready ⚠️
  G->>W: State: COLLECTED / DELIVERED
  W->>O: shipped → completed
```

**Batas waktu terima:** ada SLA singkat untuk accept ⚠️. Jika kasir tidak merespons, platform bisa membatalkan otomatis. Untuk outlet sibuk, rekomendasikan `auto_accept=true` dan tetap tampilkan pesanan dengan bunyi notifikasi.

## 4. Mapping Status ⚠️

| State Grab (contoh) | Internal | Efek stok |
|---|---|---|
| Order submitted / pending acceptance | `confirmed` | Reservasi stok/bahan |
| Accepted / driver allocated | `preparing` | `consume_recipe` per item |
| Ready / driver arrived | `ready` | – |
| Collected | `shipped` | – |
| Delivered | `completed` | – |
| Cancelled (oleh pelanggan, driver, atau sistem) | `cancelled` | Jika sebelum `preparing`: release. Jika sesudah: **tidak** dikembalikan (bahan sudah terpakai) dan dicatat sebagai `waste` |
| Rejected by merchant | `cancelled` | release |

## 5. Ketersediaan Menu & Harga

- **Toggle item:** saat `menu.availability.changed`, panggil API update ketersediaan item (out of stock / available) ⚠️. Prioritas antrean 2 untuk `available=false`.
- **Perubahan menu struktural** (harga, item baru, modifier): panggil "notify menu update", lalu Grab menarik ulang menu dari endpoint kita ⚠️. Debounce 60 detik agar tidak memicu tarikan menu berulang.
- **Harga:** `target_price` dari `v_channel_listing_targets` (markup akun + pembulatan, misalnya ke Rp500). Harga modifier juga di-markup dengan aturan yang sama.
- Modifier groups dipetakan ke struktur modifier Grab (min/max select).

## 6. Rate Limit

⚠️ Konfigurasi awal: **5 request/detik per merchant** untuk update item, 1 notify menu update per menit per merchant.

## 7. Settlement

Laporan pencairan GrabFood umumnya tersedia di portal merchant ⚠️. Jika API tidak tersedia, gunakan `POST /settlements/import` (upload CSV/Excel laporan) dan cocokkan per nomor pesanan.

## 8. Quirks

- Nama dan qty item di pesanan bisa berbeda dari menu kita jika merchant mengubah menu langsung di dashboard Grab. Gunakan `external_item_id` sebagai kunci utama, jangan nama.
- Pesanan **scheduled/pre-order** memiliki waktu pickup di masa depan. Reservasi tetap dibuat, sedangkan `consume_recipe` baru dijalankan mendekati waktu masak.
- Promo yang didanai merchant memotong payout. Simpan di `merchant_promo`.

## 9. Fallback (tanpa API / API down)

1. Kasir menerima pesanan di tablet GrabMerchant seperti biasa.
2. Di POS: tab **Pesanan Online → Input Manual → GrabFood**. Harga markup otomatis terisi, dan stok/bahan tetap terpotong.
3. POS menampilkan daftar "menu yang harus dimatikan manual di GrabMerchant" saat bahan habis.
