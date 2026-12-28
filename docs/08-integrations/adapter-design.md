# Channel Adapter Design

Desain lapisan integrasi yang dipakai bersama oleh semua channel. Detail per platform:
[Shopee](shopee.md) · [TikTok Shop / Tokopedia](tiktokshop-tokopedia.md) · [GrabFood](grabfood.md) · [GoFood](gofood.md) · [ShopeeFood](shopeefood.md) · [Aggregator](aggregator.md)

Konteks: [integration-flow.md](../01-architecture/integration-flow.md) · [anti-overselling.md](../01-architecture/anti-overselling.md) · [ADR-0003](../06-decisions/ADR-0003-aggregator-first-for-marketplace.md)

> ⚠️ **Verifikasi:** semua detail API pihak ketiga di folder ini (nama endpoint, header, status, limit) disusun dari pemahaman umum dan **wajib dicocokkan dengan dokumentasi partner resmi** saat akses diberikan. Bagian yang paling tidak pasti diberi label ⚠️.

---

## 1. Posisi Adapter dalam Sistem

```mermaid
flowchart LR
  subgraph Inbound
    WH[Webhook Controller<br/>/webhooks/:channel/:account] -->|verify + simpan| IN[(webhook_inbox)]
    IN --> QI[[queue: inbound]]
    POLL[Poller<br/>order_pull] --> QI
    QI --> ADP1[Adapter.parseWebhook<br/>Adapter.fetchOrder]
    ADP1 --> NORM[NormalizedOrder]
    NORM --> ORD[Order Module<br/>upsert + reserve_stock]
  end
  subgraph Outbound
    OB[(outbox_events)] --> PUB[Outbox Publisher]
    PUB --> PLAN[Sync Planner<br/>v_channel_listing_targets]
    PLAN --> SJ[(sync_jobs)]
    SJ --> QO[[queue: outbound<br/>per channel_account]]
    QO --> RL{Rate limiter<br/>token bucket}
    RL --> ADP2[Adapter.pushStock / setAvailability /<br/>pushPrice / updateOrderStatus]
  end
  ADP2 -->|gagal| RETRY[Backoff → DLQ]
```

**Prinsip:** modul Order dan Inventory tidak pernah tahu channel mana yang dipakai. Mereka hanya mengenal `NormalizedOrder` dan `ChannelCapability`.

---

## 2. Interface `ChannelAdapter`

```ts
export type ChannelCode =
  | 'shopee' | 'tiktokshop' | 'gofood' | 'grabfood' | 'shopeefood' | 'aggregator';

export interface ChannelCapabilities {
  webhookPush: boolean;          // platform mengirim webhook?
  orderPull: boolean;            // ada API list order (untuk rekonsiliasi)?
  stockQty: boolean;             // bisa set qty (marketplace)
  availabilityToggle: boolean;   // bisa set tersedia/habis (food)
  priceUpdate: boolean;
  menuPullByPlatform: boolean;   // platform MENARIK menu dari kita (model GrabFood)
  acceptReject: boolean;         // merchant harus menerima/menolak pesanan
  shippingLabel: boolean;        // cetak resi
  settlementApi: boolean;
  maxBatchSize: number;          // jumlah item per panggilan update stok
}

export interface ChannelAdapter {
  readonly code: ChannelCode;
  readonly capabilities: ChannelCapabilities;

  // ---- Auth -----------------------------------------------------------------
  buildAuthorizeUrl(state: string, redirectUri: string): string;
  exchangeCode(code: string, ctx: AuthContext): Promise<TokenSet>;
  refreshToken(account: ChannelAccountRef): Promise<TokenSet>;

  // ---- Inbound --------------------------------------------------------------
  /** Wajib murni & cepat: dipanggil di controller webhook sebelum 200 OK. */
  verifyWebhook(req: RawWebhook, account: ChannelAccountRef | null): VerifyResult;
  /** Ekstrak identitas akun & dedupe key tanpa memanggil API eksternal. */
  identify(req: RawWebhook): { externalShopId?: string; eventType: string; dedupeKey: string };
  parseWebhook(req: RawWebhook): ChannelEvent;
  fetchOrder(account: ChannelAccountRef, externalOrderId: string): Promise<NormalizedOrder>;
  listOrdersSince(account: ChannelAccountRef, cursor: string | null): Promise<OrderPage>;

  // ---- Outbound -------------------------------------------------------------
  pushStock?(account: ChannelAccountRef, updates: StockUpdate[]): Promise<PushResult[]>;
  setAvailability?(account: ChannelAccountRef, updates: AvailabilityUpdate[]): Promise<PushResult[]>;
  pushPrice?(account: ChannelAccountRef, updates: PriceUpdate[]): Promise<PushResult[]>;
  acceptOrder?(account: ChannelAccountRef, externalOrderId: string, prepMinutes: number): Promise<void>;
  rejectOrder?(account: ChannelAccountRef, externalOrderId: string, reason: RejectReason): Promise<void>;
  markReady?(account: ChannelAccountRef, externalOrderId: string): Promise<void>;
  arrangeShipment?(account: ChannelAccountRef, externalOrderId: string, mode: 'pickup' | 'dropoff'): Promise<ShipmentInfo>;
  getShippingLabels?(account: ChannelAccountRef, externalOrderIds: string[]): Promise<LabelDocument>;

  // ---- Catalog --------------------------------------------------------------
  listItems(account: ChannelAccountRef, cursor: string | null): Promise<ItemPage>;
  /** Untuk platform model pull (GrabFood): render menu dalam format platform. */
  renderMenu?(menu: NormalizedMenu): unknown;

  // ---- Finance --------------------------------------------------------------
  listSettlements?(account: ChannelAccountRef, from: Date, to: Date): Promise<NormalizedSettlement[]>;

  // ---- Error mapping --------------------------------------------------------
  classifyError(err: unknown): AdapterError;   // lihat §5
}
```

Setiap adapter didaftarkan di `AdapterRegistry`. Worker memilih adapter berdasarkan `channel_accounts.channel`.

---

## 3. Model Ternormalisasi

```ts
export interface NormalizedOrder {
  channel: ChannelCode;
  externalOrderId: string;
  externalOrderNo?: string;               // nomor pendek untuk driver
  externalStatus: string;                 // status mentah
  status: InternalOrderStatus;            // hasil mapping (lihat file per channel)
  externalUpdatedAt: Date;                // menolak event usang
  orderType: 'delivery' | 'marketplace';
  items: Array<{
    externalItemId: string;
    externalModelId: string;              // '' jika tanpa varian
    externalSku?: string;
    name: string;
    qty: number;
    unitPrice: Money;                     // harga yang dibayar pembeli per unit
    modifiers: Array<{ externalId: string; name: string; qty: number; priceDelta: Money }>;
    note?: string;
  }>;
  amounts: {
    subtotal: Money;
    merchantPromo: Money;                 // ditanggung merchant
    platformPromo: Money;                 // ditanggung platform
    commission: Money;
    otherFees: Money;
    shippingFee: Money;
    total: Money;                         // dibayar pembeli
    expectedPayout?: Money;
  };
  customer?: { name?: string; phoneMasked?: string };
  shipping?: { courier?: string; serviceType?: string; trackingNo?: string; shipBy?: Date };
  pickupEta?: Date;
  acceptDeadline?: Date;
  raw: unknown;                           // disimpan ke sales_orders.raw_payload
}

export type InternalOrderStatus =
  | 'pending_payment' | 'confirmed' | 'preparing' | 'ready'
  | 'shipped' | 'completed' | 'cancelled' | 'returned';

export interface StockUpdate {
  listingId: string; externalItemId: string; externalModelId: string;
  qty: number; version: number;
}
export interface AvailabilityUpdate {
  listingId: string; externalItemId: string; available: boolean; version: number;
}
export interface PriceUpdate {
  listingId: string; externalItemId: string; externalModelId: string;
  price: Money; version: number;
}
export interface PushResult {
  listingId: string; ok: boolean; error?: AdapterError;
}
```

### Aturan upsert pesanan (Order Module)

1. Cari `(channel_account_id, external_order_id)`. Jika belum ada, insert. Jika sudah ada, lanjut ke langkah 2.
2. Jika `externalUpdatedAt <= sales_orders.external_updated_at`, **abaikan** (event usang atau duplikat).
3. Jalankan transisi status yang valid saja (state machine). Transisi mundur dicatat sebagai anomali.
4. Efek stok mengikuti tabel status di [integration-flow.md](../01-architecture/integration-flow.md#2-pemetaan-status-pesanan).
5. Item yang tidak terpetakan disimpan dengan `is_unmapped=true` dan memicu `order.needs_action`.

---

## 4. Outbound: Debounce, Batch, Versi

1. Outbox `stock.changed(variant_id)` diterima Sync Planner.
2. Planner mencari semua listing yang terdampak. Satu variant bisa memengaruhi bundle dan menu lewat `bundle_components` / `recipe_lines` (indeks terbalik).
3. Untuk setiap listing, job di-*upsert* ke antrean dengan **job id deterministik** `stock:{listing_id}`. BullMQ akan menolak duplikat, sehingga pesan-pesan otomatis tergabung (*coalesce*).
4. Job ditunda 3 detik (`delay`). Saat dieksekusi, worker membaca ulang `v_channel_listing_targets` sehingga **selalu mengirim nilai terbaru**.
5. Worker mengelompokkan listing per akun hingga `capabilities.maxBatchSize`.
6. Jika sukses, worker mengisi `last_pushed_qty`, `last_pushed_version`, dan `last_synced_at`.
7. Jika `target_qty == last_pushed_qty`, job dilewati (`skipped`).

### Prioritas antrean (1 = tertinggi)

| Prioritas | Job |
|---|---|
| 1 | `order_status` (accept/reject/ready), karena platform memberi batas waktu |
| 2 | `stock` dengan target 0 / `availability=false`, karena mencegah overselling |
| 3 | `stock` lainnya, `availability=true` |
| 4 | `shipment`, `order_pull` |
| 5 | `price`, `catalog` |
| 6 | `stock_reconcile`, `settlement_pull` |

---

## 5. Klasifikasi Error, Retry & DLQ

| Kelas (`AdapterError.kind`) | Contoh | Retry? | Aksi |
|---|---|---|---|
| `rate_limited` | HTTP 429, kode limit platform | Ya, setelah `Retry-After` atau backoff | Kurangi rate token bucket akun selama 5 menit |
| `transient` | 5xx, timeout, koneksi putus | Ya, backoff eksponensial | |
| `auth_expired` | Token kedaluwarsa | Ya, 1 kali setelah `refreshToken()` | Jika refresh gagal: `channel_accounts.status='disconnected'` + notifikasi Owner |
| `not_found` | Item dihapus di platform | Tidak | `channel_listings.sync_enabled=false`, tampil di Mapping Channel |
| `validation` | Qty negatif, harga di luar batas platform | Tidak | Simpan `last_error`, notifikasi Admin |
| `state_conflict` | Pesanan sudah dibatalkan pembeli | Tidak | Fetch ulang pesanan, jalankan rekonsiliasi |
| `unknown` | | Ya, maksimal 3 kali | Lalu DLQ |

**Backoff:** `min(2^attempt × 1s + jitter, 5 menit)`, maksimal 8 percobaan, lalu status `dead` (DLQ) dan event `sync.failed`.
**Circuit breaker** per akun channel: setelah 20 kegagalan `transient` berturut-turut dalam 2 menit, akun di-*pause* 60 detik. Job tetap mengantre dan tidak hilang.

### Rate limiter

Token bucket di Redis dengan key `rl:{channel}:{external_shop_id}`. Kapasitas dan refill dikonfigurasi per channel (lihat file per channel) dan dapat diubah tanpa deploy, misalnya melalui tabel konfigurasi atau env.

---

## 6. Keamanan

- Token OAuth disimpan di Secret Manager. Database hanya menyimpan `credentials_ref`.
- Refresh token dijalankan oleh job `token-refresh` dengan lock Redis `lock:token:{account_id}`, agar dua worker tidak me-refresh bersamaan (refresh token sering hanya sekali pakai).
- Verifikasi webhook memakai **perbandingan waktu-konstan** (`crypto.timingSafeEqual`) terhadap **raw body**. Jangan memverifikasi body hasil parse ulang JSON.
- Payload mentah di `webhook_inbox` dapat berisi data pribadi pembeli: retensi 90 hari, lalu dihapus atau dimasking.

---

## 7. Strategi Pengujian

| Level | Isi | Alat |
|---|---|---|
| Unit | Mapping status, parsing payload, signature (fixture payload nyata yang dianonimkan) | Jest |
| Contract | Setiap adapter vs **sandbox** platform: auth, list item, push stok, fetch order | Jest + sandbox credentials, dijalankan nightly |
| Fake platform | Server tiruan per channel (WireMock/Prism) untuk mensimulasikan 429, 5xx, webhook duplikat, dan event tidak berurutan | Docker Compose |
| End-to-end | Pesanan dari fake platform → reservasi → POS event → accept → push status | Playwright + fake platform |
| Chaos | Matikan Redis/worker di tengah sync, lalu pastikan tidak ada job hilang dan tidak ada push ganda yang merusak | Skrip manual per rilis |

### Checklist adapter baru

- [ ] Semua method wajib di interface terimplementasi, method opsional sesuai `capabilities`
- [ ] Tabel mapping status lengkap, dan status yang tidak dikenal masuk `anomaly` (bukan crash)
- [ ] `verifyWebhook` diuji dengan signature valid, invalid, dan body yang diubah 1 byte
- [ ] `classifyError` memetakan semua kode error yang terdokumentasi
- [ ] Batas rate limit dikonfigurasi
- [ ] Fixture payload nyata (dianonimkan) ada di `adapters/<channel>/__fixtures__`
- [ ] Contract test lolos di sandbox
- [ ] Runbook: cara reconnect akun, replay webhook, dan menangani DLQ
