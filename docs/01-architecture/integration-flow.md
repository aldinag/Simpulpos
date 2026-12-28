# Integration Flow: Webhook & Sinkronisasi

## 1. Alur Pesanan Masuk (Inbound Order)

Sumber: [`diagrams/order-ingestion-sequence.mmd`](../../diagrams/order-ingestion-sequence.mmd)

```mermaid
sequenceDiagram
  participant P as Platform (Shopee/GrabFood)
  participant W as Webhook Ingestor
  participant Q as Queue
  participant A as Channel Adapter
  participant O as Order Module
  participant I as Inventory Module
  participant S as Sync Worker
  participant K as POS (Kasir)

  P->>W: POST /webhooks/shopee (order.created)
  W->>W: Verifikasi signature, simpan raw ke webhook_inbox
  W-->>P: 200 OK (< 1 detik)
  W->>Q: enqueue(inbox_id)
  Q->>A: proses event
  A->>P: GET order detail (payload webhook sering parsial)
  A->>O: upsert order (UNIQUE channel_account_id + external_order_id)
  O->>I: reserve stock (transaksi atomik)
  alt stok cukup
    I-->>O: reserved
    O->>K: push notifikasi pesanan (WebSocket/FCM)
  else stok tidak cukup
    I-->>O: insufficient
    O->>K: alert "perlu tindakan" (tolak/ganti/out-of-stock)
  end
  I->>Q: outbox: stock.changed(variant_id)
  Q->>S: debounce 2–5 detik per SKU
  S->>P: update stok/availability ke SEMUA channel kecuali sumber
```

### Langkah demi langkah

1. **Terima.** Endpoint `/webhooks/{channel}` memverifikasi signature, menyimpan payload mentah ke `webhook_inbox`, lalu langsung menjawab `200 OK`.
2. **Antrekan.** ID inbox dimasukkan ke antrean. Ingestor tidak melakukan logika bisnis apa pun.
3. **Normalisasi.** Adapter mengambil detail pesanan lengkap dari API platform, lalu memetakannya ke model `SalesOrder` internal (status, item, biaya, kurir).
4. **Upsert idempoten.** Order dibuat atau diperbarui dengan kunci unik `(channel_account_id, external_order_id)`.
5. **Reservasi stok.** Lihat [anti-overselling.md](anti-overselling.md).
6. **Notifikasi.** Pesanan food delivery dikirim ke POS outlet terkait via WebSocket, dengan FCM sebagai fallback.
7. **Propagasi stok.** Event outbox `stock.changed` memicu sync worker untuk memperbarui channel lain.

## 2. Pemetaan Status Pesanan

| Status internal | Marketplace (contoh) | Food delivery (contoh) | Efek stok |
|---|---|---|---|
| `pending_payment` | UNPAID | – | Reservasi (TTL sesuai batas bayar) |
| `confirmed` | READY_TO_SHIP / AWAITING_SHIPMENT | ACCEPTED | Reservasi aktif |
| `preparing` | – | PREPARING / DRIVER_ALLOCATED | Reservasi aktif (F&B: bahan dipotong di sini) |
| `ready` | PROCESSED (resi dicetak) | READY_FOR_PICKUP | – |
| `shipped` / `picked_up` | SHIPPED | PICKED_UP | `on_hand` dipotong, reservasi → consumed |
| `completed` | COMPLETED | DELIVERED | – |
| `cancelled` | CANCELLED | CANCELLED / REJECTED | Reservasi dilepas atau stok dikembalikan |
| `returned` | RETURN/REFUND | – | Stok masuk kembali setelah QC |

> ⚠️ **Verifikasi:** nama status persis berbeda per platform dan bisa berubah. Simpan tabel mapping per adapter, jangan di-hardcode di modul Order.

## 3. Alur Outbound (Stok, Harga, Ketersediaan)

```mermaid
flowchart LR
  E[stock.changed / price.changed /<br/>menu.availability.changed] --> D{Debounce per<br/>channel_listing<br/>2–5 detik}
  D --> C[Hitung nilai final:<br/>available − buffer<br/>harga × markup]
  C --> V{version > last_pushed_version?}
  V -- tidak --> X[Buang job]
  V -- ya --> R[Rate limiter<br/>token bucket per shop]
  R --> API[Panggil API platform]
  API -- sukses --> U[Simpan last_pushed_version]
  API -- gagal --> B[Retry backoff eksponensial<br/>→ DLQ setelah N kali]
```

**Prioritas antrean:** penerimaan pesanan > update status > update stok > update harga > update katalog.

## 4. Job Rekonsiliasi (Polling Fallback)

| Job | Frekuensi | Fungsi |
|---|---|---|
| `order-pull` | 2–5 menit | Tarik pesanan yang dibuat/diperbarui sejak cursor terakhir, untuk menutup webhook yang hilang |
| `stock-reconcile` | 10–15 menit | Bandingkan stok di channel dengan stok sistem, koreksi selisih |
| `token-refresh` | Per jam | Perbarui token OAuth sebelum kedaluwarsa |
| `reservation-expiry` | 1 menit | Lepas reservasi yang lewat TTL |
| `settlement-pull` | Harian | Tarik data pencairan & biaya untuk rekonsiliasi |

## 5. Penanganan Kegagalan

| Skenario | Penanganan |
|---|---|
| Webhook duplikat | Upsert idempoten, tidak ada efek ganda |
| Webhook datang tidak berurutan | Bandingkan `update_time` platform, abaikan event yang lebih tua dari state saat ini |
| API platform down | Retry dengan backoff, DLQ, alert ke tim ops. POS tetap jalan |
| Token kedaluwarsa | Refresh otomatis. Jika gagal, notifikasi Owner untuk hubungkan ulang akun |
| SKU tidak terpetakan | Pesanan tetap masuk dengan flag `unmapped_item`, lalu muncul di halaman Mapping Channel |
| Replay manual | Admin dapat memproses ulang event dari `webhook_inbox` |
