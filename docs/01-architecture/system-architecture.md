# System Architecture

## 1. Prinsip Desain

1. **Satu sumber kebenaran untuk stok.** Semua perubahan stok dicatat di `stock_movements` (append-only). Angka di POS, marketplace, dan food delivery adalah salinan turunan. Lihat [ADR-0002](../06-decisions/ADR-0002-stock-ledger-and-reservation.md).
2. **Offline-first di POS.** Kasir tetap bisa berjualan saat internet putus. Transaksi disimpan di SQLite lokal, lalu disinkronkan dengan kunci idempotensi.
3. **Integrasi bersifat asinkron.** Webhook diterima, disimpan, dijawab `200 OK`, lalu diproses lewat antrean. API pihak ketiga tidak dipanggil di dalam request webhook.
4. **Polling sebagai cadangan.** Webhook bisa hilang atau terlambat, jadi job rekonsiliasi berkala menutup celahnya.
5. **Modular monolith dulu.** Batas modul dijaga ketat agar nanti mudah dipecah. Lihat [ADR-0001](../06-decisions/ADR-0001-modular-monolith.md).

## 2. Diagram Komponen

Sumber: [`diagrams/system-architecture.mmd`](../../diagrams/system-architecture.mmd)

```mermaid
flowchart LR
  subgraph Client
    POS[POS App<br/>Android/Windows<br/>SQLite lokal]
    BO[Back Office Web<br/>Admin Gudang & Owner]
  end

  subgraph Core["Core Backend (Modular Monolith)"]
    GW[API Gateway / Auth]
    ORD[Order Module]
    INV[Inventory Module<br/>Ledger + Reservation]
    CAT[Catalog Module<br/>Produk, Varian, Resep, Harga]
    PAY[Payment Module]
    RPT[Reporting Module]
    OUTBOX[(Outbox Table)]
  end

  subgraph Integration["Channel Integration Layer"]
    WH[Webhook Ingestor<br/>verify signature → inbox]
    INBOX[(Webhook Inbox)]
    Q[[Message Queue]]
    ADP[Channel Adapters<br/>TikTokShop/Tokopedia · Shopee<br/>GoFood · GrabFood · ShopeeFood]
    SYNC[Stock/Price Sync Worker<br/>debounce + rate limit]
    REC[Reconciliation Jobs<br/>polling order & settlement]
  end

  DB[(PostgreSQL)]
  RD[(Redis<br/>lock, cache, rate limit)]
  RT[Realtime Push<br/>WebSocket / FCM]

  POS <--> GW
  BO <--> GW
  GW --> ORD & INV & CAT & PAY & RPT
  ORD & INV & CAT --> DB
  ORD & INV --> OUTBOX --> Q
  Platform((Marketplace &<br/>Food Delivery)) -- webhook --> WH --> INBOX --> Q
  Q --> ADP --> ORD
  Q --> SYNC --> Platform
  REC --> Platform
  ORD --> RT --> POS
  PAY <--> PG((Payment Gateway<br/>QRIS/E-wallet))
```

## 3. Tanggung Jawab Modul

| Modul | Tanggung jawab | Data yang dimiliki |
|---|---|---|
| **Auth / Gateway** | Login (PIN kasir, email owner), JWT, RBAC, rate limit per tenant | `users`, `roles`, `devices` |
| **Catalog** | Produk, varian, bundle, resep, modifier, harga dasar & harga per channel | `products`, `product_variants`, `bundle_components`, `recipe_lines`, `modifier_groups` |
| **Inventory** | Ledger, stock level, reservasi, opname, transfer, notifikasi stok menipis | `stock_levels`, `stock_movements`, `stock_reservations`, `stock_opnames`, `stock_transfers` |
| **Order** | Siklus hidup pesanan dari semua channel, hold order, split bill | `sales_orders`, `order_items`, `bill_splits`, `shipments` |
| **Payment** | Integrasi payment gateway, callback QRIS, pembayaran campuran | `payments` |
| **Shift** | Buka/tutup shift, kas masuk/keluar | `cashier_shifts`, `cash_movements` |
| **Channel Integration** | Webhook ingestor, adapter per platform, sync worker, rekonsiliasi | `channel_accounts`, `channel_listings`, `webhook_inbox`, `sync_jobs` |
| **Reporting** | Agregasi penjualan, laba kotor, settlement | `settlements`, `settlement_lines`, tabel agregat |

**Aturan antarmodul:** satu modul tidak boleh menulis tabel milik modul lain. Komunikasi dilakukan lewat interface servis (sinkron) atau event outbox (asinkron).

## 4. Model Sinkronisasi POS Offline

```mermaid
sequenceDiagram
  participant POS as POS (SQLite)
  participant API as Backend
  POS->>POS: Simpan transaksi lokal (client_txn_id = UUIDv7)
  POS->>POS: Kurangi stok cache lokal
  loop setiap koneksi tersedia
    POS->>API: POST /sync/orders (batch, idempotent)
    API-->>POS: ack + stok terbaru per SKU
    API->>API: Decrement ledger; jika negatif → alert & set 0 di channel online
  end
  API-->>POS: Push perubahan katalog/harga/stok (delta sejak cursor)
```

- Katalog, harga, dan stok di-cache di perangkat, lalu diperbarui dengan **delta sync** berbasis cursor `updated_at`.
- Transaksi offline memakai `client_txn_id` unik per perangkat, dengan constraint `UNIQUE(device_id, client_txn_id)`.
- QRIS dinamis butuh internet. Saat offline, POS menawarkan QRIS statis atau tunai.

## 5. Multi-tenancy

- Model **shared database, shared schema** dengan kolom `tenant_id` di setiap tabel bisnis.
- **Row-Level Security (RLS)** PostgreSQL sebagai lapisan pengaman tambahan.
- Tenant besar bisa dipindah ke database tersendiri di fase lanjut.

## 6. Keamanan

| Area | Kontrol |
|---|---|
| Token platform (OAuth) | Dienkripsi via KMS / Secret Manager, refresh otomatis sebelum kedaluwarsa |
| Webhook | Verifikasi signature/HMAC sesuai spesifikasi tiap platform. Tolak yang tidak valid, tapi tetap dicatat |
| Akses | RBAC per peran dan per outlet. PIN supervisor untuk void/refund/diskon besar |
| Audit | Audit log untuk perubahan harga, stok manual, void, refund, dan pengaturan |
| Data pribadi pelanggan | Disimpan seminimal mungkin (nama, no. HP untuk struk WA), sesuai UU PDP |
