# Deliverable Tim Paralel v1: PRD, Arsitektur, UX, QA

| Atribut | Nilai |
|---|---|
| Versi | 1.0, 15 Desember 2026 |
| Status | Draft, menunggu review Owner |
| Penyusun | PM · System Architect · UI/UX Designer · QA & Integration Specialist |
| Dokumen terkait | [Scope & Requirements](../00-overview/scope-and-requirements.md) · [Arsitektur](../01-architecture/system-architecture.md) · [Roadmap](../05-roadmap/roadmap.md) |

Setiap bagian hanya berisi porsi spesialisnya masing-masing. Detail yang sudah ada di dokumen lain cukup dirujuk, tidak ditulis ulang.

---

## BAGIAN 1: PRODUCT MANAGER (PRD Ringkas)

### 1.1 Tujuan Produk

Satu aplikasi untuk berjualan di toko dan di 5 channel online **tanpa overselling, tanpa banyak tablet, dan dengan laporan terpadu**.

| Sasaran | Metrik keberhasilan (pilot MVP) |
|---|---|
| Transaksi kasir cepat | Rata-rata transaksi tunai < 20 detik |
| Stok akurat lintas channel | Overselling < 0,5% pesanan online, 0 pesanan ganda |
| Operasional tetap jalan saat internet putus | 100% fitur jual inti tersedia offline |
| Owner paham kinerja bisnis | Owner membuka dashboard ≥ 4×/minggu |

### 1.2 Persona

| Persona | Konteks | Kebutuhan utama |
|---|---|---|
| **Kasir** | Berdiri di konter, jam sibuk, layar sentuh, kadang internet putus | Cepat, sedikit tap, tidak salah hitung kembalian, pesanan online tidak terlewat |
| **Admin Gudang** | Mengelola stok di beberapa lokasi, memakai laptop + HP | Data stok benar, mapping SKU mudah, tahu barang yang harus dibeli |
| **Owner** | Sering di luar toko, memakai HP | Omzet & laba real-time, kontrol harga per channel, kas tidak bocor |

### 1.3 User Stories

Format: *Sebagai [peran], saya ingin [tindakan] agar [manfaat].* Fase: **MVP** / **F2** (Fase 2) / **F3** (backlog).

#### Kasir

| ID | User story | Kriteria penerimaan (ringkas) | Fase |
|---|---|---|---|
| US-K01 | Sebagai kasir, saya ingin login dengan PIN dan membuka shift dengan kas awal agar kas tercatat per shift | PIN 4–6 digit. Transaksi terkunci sampai shift dibuka. Maksimal 1 shift aktif per perangkat | MVP |
| US-K02 | Sebagai kasir, saya ingin menambah item dengan scan barcode agar transaksi cepat | Item masuk keranjang < 300 ms. Scan ulang menambah qty. Barcode tidak dikenal memunculkan pesan + pencarian manual | MVP |
| US-K03 | Sebagai kasir, saya ingin memilih varian & modifier agar pesanan sesuai permintaan pelanggan | Modifier wajib (min_select) harus dipilih sebelum item masuk keranjang. Harga modifier langsung terhitung | MVP |
| US-K04 | Sebagai kasir, saya ingin menerima tunai, QRIS, EDC, e-wallet, atau kombinasi agar semua pelanggan bisa membayar | Kembalian dihitung otomatis. QRIS dinamis selesai otomatis saat callback diterima. Pembayaran campuran hingga 3 metode | MVP |
| US-K05 | Sebagai kasir, saya ingin mencetak struk atau mengirimnya via WhatsApp agar pelanggan punya bukti | Cetak < 3 detik. Link struk WA terkirim jika nomor diisi. Cetak ulang dari riwayat | MVP |
| US-K06 | Sebagai kasir, saya ingin menahan (hold) pesanan agar bisa melayani pelanggan berikutnya | Hold dengan label/no. meja. Hold order tersimpan saat aplikasi ditutup | MVP |
| US-K07 | Sebagai kasir, saya ingin tetap berjualan saat internet mati agar antrean tidak berhenti | Banner offline terlihat. Transaksi tunai/QRIS statis/EDC tetap bisa. Sinkron otomatis saat online | MVP |
| US-K08 | Sebagai kasir, saya ingin menerima pesanan GoFood/GrabFood/ShopeeFood di layar POS agar tidak perlu banyak tablet | Notifikasi bunyi < 5 detik. Terima/Tolak dalam 1 tap. Tiket dapur tercetak otomatis | F2 (MVP: input manual cepat per channel) |
| US-K09 | Sebagai kasir, saya ingin menandai menu habis agar tidak ada pesanan online untuk menu itu | Toggle tersinkron ke semua aplikasi < 30 detik | F2 |
| US-K10 | Sebagai kasir, saya ingin membagi tagihan (split bill) agar rombongan bisa bayar terpisah | Split per item / rata / nominal. Total semua bill = total pesanan | F2 |
| US-K11 | Sebagai kasir, saya ingin mencatat kas masuk/keluar agar saldo laci sesuai | Alasan wajib dipilih. Muncul di laporan shift | MVP |
| US-K12 | Sebagai kasir, saya ingin menutup shift dan melihat selisih kas agar serah terima jelas | Input per pecahan. Selisih di atas ambang wajib diberi catatan. Laporan tercetak | MVP |
| US-K13 | Sebagai kasir, saya ingin melakukan void/refund dengan PIN supervisor agar kesalahan bisa dikoreksi secara terkontrol | Tanpa PIN supervisor tidak bisa. Stok kembali jika dipilih "restock". Tercatat di audit log | F2 |

#### Admin Gudang

| ID | User story | Kriteria penerimaan (ringkas) | Fase |
|---|---|---|---|
| US-G01 | Sebagai admin gudang, saya ingin mengelola produk & varian (termasuk import Excel) agar katalog cepat siap | Matriks varian otomatis dari opsi. SKU unik. Import menampilkan baris error | MVP |
| US-G02 | Sebagai admin gudang, saya ingin memetakan SKU internal ke listing channel agar stok tersinkron | Auto-match berdasarkan SKU. Filter "belum terpetakan". Pesanan dengan item tak terpetakan tetap masuk dengan tanda peringatan | MVP |
| US-G03 | Sebagai admin gudang, saya ingin mencatat penerimaan barang agar stok & HPP diperbarui | Konversi satuan beli. HPP rata-rata bergerak ter-update | MVP |
| US-G04 | Sebagai admin gudang, saya ingin mencatat penyesuaian/waste dengan alasan agar selisih bisa dilacak | Alasan wajib. Masuk ledger & kartu stok | MVP |
| US-G05 | Sebagai admin gudang, saya ingin notifikasi stok menipis agar bisa reorder tepat waktu | Reorder point per SKU. Notifikasi in-app + WA/push | MVP |
| US-G06 | Sebagai admin gudang, saya ingin melihat kartu stok per SKU agar tahu asal setiap perubahan | Menampilkan tipe, ref dokumen, user, dan saldo berjalan | MVP |
| US-G07 | Sebagai admin gudang, saya ingin melihat log sinkron & me-retry yang gagal agar stok channel tidak melenceng | Status per listing. Tombol retry. Pesan error dalam bahasa yang dipahami | MVP |
| US-G08 | Sebagai admin gudang, saya ingin mengatur resep & bahan baku agar HPP menu akurat dan menu mati otomatis saat bahan habis | Simulasi HPP. Modifier dapat memengaruhi bahan | F2 |
| US-G09 | Sebagai admin gudang, saya ingin membuat produk paket agar stok paket mengikuti komponennya | Stok paket = min(komponen) | F2 |
| US-G10 | Sebagai admin gudang, saya ingin stok opname via HP agar penghitungan cepat | Scan + input qty. Review selisih sebelum posting | F2 |
| US-G11 | Sebagai admin gudang, saya ingin transfer stok antar cabang agar distribusi tercatat | Status in-transit. Selisih penerimaan dicatat | F2 |

#### Owner

| ID | User story | Kriteria penerimaan (ringkas) | Fase |
|---|---|---|---|
| US-O01 | Sebagai owner, saya ingin dashboard omzet real-time per channel & outlet agar bisa memantau dari mana saja | Data tertunda < 1 menit. Bisa dibuka di HP | MVP |
| US-O02 | Sebagai owner, saya ingin laporan penjualan harian/bulanan (gabungan & per channel) agar bisa evaluasi | Filter tanggal/channel/outlet. Export Excel/PDF | MVP |
| US-O03 | Sebagai owner, saya ingin melihat produk terlaris agar bisa mengatur stok & promo | Ranking qty & omzet | MVP |
| US-O04 | Sebagai owner, saya ingin menghubungkan akun marketplace/food delivery agar pesanan masuk otomatis | Alur OAuth. Status token terlihat. Notifikasi jika koneksi putus | MVP |
| US-O05 | Sebagai owner, saya ingin mengelola karyawan & hak akses agar data aman | Role per outlet. Nonaktifkan user langsung berlaku | MVP |
| US-O06 | Sebagai owner, saya ingin melihat laporan shift & selisih kas agar kebocoran kas terdeteksi | Selisih per kasir per hari | MVP |
| US-O07 | Sebagai owner, saya ingin mengatur markup harga per aplikasi online agar komisi platform tertutup | Markup %, pembulatan, override per item, preview harga | F2 |
| US-O08 | Sebagai owner, saya ingin laporan laba rugi kotor per channel agar tahu channel paling menguntungkan | Penjualan − diskon − HPP − komisi | F2 |
| US-O09 | Sebagai owner, saya ingin rekonsiliasi pencairan dana per platform agar tidak ada dana yang hilang | Status cocok/selisih/belum cair, drill-down per pesanan | F3 |

### 1.4 Matriks Prioritas Fitur

Skor: Nilai bisnis (1–5) dan Effort (S/M/L/XL). Prioritas MoSCoW berlaku **untuk MVP**.

| Fitur | Nilai | Effort | MoSCoW (MVP) | Fase | Catatan PM |
|---|---|---|---|---|---|
| Transaksi POS + barcode + varian/modifier | 5 | M | Must | **MVP** | Inti produk |
| Pembayaran tunai, QRIS, EDC manual, e-wallet | 5 | M | Must | **MVP** | QRIS dinamis via payment gateway |
| Cetak struk Bluetooth/LAN + struk WA (link) | 5 | M | Must | **MVP** | Daftar printer tersertifikasi |
| Shift, kas masuk/keluar, hold order | 5 | S | Must | **MVP** | |
| Offline mode POS | 5 | L | Must | **MVP** | Risiko teknis tertinggi di MVP |
| Ledger stok + reservasi + notifikasi menipis | 5 | M | Must | **MVP** | Fondasi anti-overselling |
| Integrasi Shopee (langsung/aggregator) | 4 | L | Must | **MVP** | Satu channel online untuk validasi |
| Mapping SKU + log sinkron | 4 | M | Must | **MVP** | Wajib ada sebelum sinkron |
| Input manual cepat pesanan food delivery | 3 | S | Should | **MVP** | Jembatan sambil menunggu approval API |
| Dashboard + laporan penjualan + terlaris | 4 | M | Must | **MVP** | |
| Struk via email | 2 | S | Could | F2 | |
| Split bill | 3 | M | Won't (MVP) | F2 | |
| Void/refund + PIN supervisor + audit log | 4 | M | Won't (MVP) | F2 | MVP: void hanya oleh Owner via back office |
| GrabFood & GoFood terintegrasi | 5 | XL | Won't (MVP) | F2 | Bergantung approval partner |
| TikTok Shop / Tokopedia | 4 | L | Won't (MVP) | F2 | |
| Cetak resi massal | 3 | M | Won't (MVP) | F2 | |
| Resep, bahan baku, HPP, auto-unavailable | 5 | L | Won't (MVP) | F2 | Kunci untuk segmen F&B |
| Bundle/paket | 3 | M | Won't (MVP) | F2 | |
| Multi-outlet: transfer & opname HP | 4 | L | Won't (MVP) | F2 | |
| Markup per channel | 4 | S | Won't (MVP) | F2 | Dikerjakan bersama food delivery |
| Laba rugi kotor | 4 | M | Won't (MVP) | F2 | |
| Rekonsiliasi pencairan otomatis | 4 | L | – | F3 | |
| ShopeeFood, PO/supplier, KDS, loyalti | 3 | XL | – | F3 | |

### 1.5 Di Luar Lingkup v1

Akuntansi penuh (jurnal, neraca), payroll, e-faktur pajak, dan marketplace selain yang disebut.

### 1.6 Keputusan yang Dibutuhkan dari Owner

1. Shopee: integrasi **langsung** atau **via aggregator** di MVP? (lihat [ADR-0003](../06-decisions/ADR-0003-aggregator-first-for-marketplace.md))
2. Payment gateway QRIS: Xendit, Midtrans, atau DOKU?
3. Segmen pilot pertama: retail, F&B, atau campuran?

---

## BAGIAN 2: SYSTEM ARCHITECT

### 2.1 ERD (Tabel Teks)

Skema SQL lengkap ada di `database/migrations/`. Tabel di bawah adalah ringkasan relasinya.

| Entitas | PK | Kolom kunci | Relasi |
|---|---|---|---|
| `tenants` | id | name, business_type, timezone | 1–N ke hampir semua tabel (`tenant_id`) |
| `outlets` | id | code, tax_rate, service_charge_rate | N–1 tenants; 1–N locations, devices, channel_accounts |
| `locations` | id | outlet_id, type (store/warehouse/kitchen) | N–1 outlets; 1–N stock_levels |
| `users` | id | email, pin_hash, password_hash | N–N roles via `user_roles` (dengan outlet scope) |
| `devices` | id | outlet_id, receipt_prefix, push_token | 1–N cashier_shifts, sales_orders |
| `products` | id | category_id, product_type | 1–N product_variants, product_options |
| `product_variants` | id | sku (unik/tenant), barcode, item_type, base_price, avg_cost | Pusat: stok, resep, bundle, listing, order_items |
| `bundle_components` | id | bundle_variant_id → component_variant_id, qty | Self-reference varian |
| `recipe_lines` | id | menu_variant_id → ingredient_variant_id, qty, waste_pct | Self-reference varian |
| `modifier_groups` / `modifiers` | id | min/max_select, price_delta | N–N products; modifier → bahan via `modifier_recipe_lines` |
| `stock_levels` | (location_id, variant_id) | on_hand, reserved, safety_buffer, reorder_point, **version** | Snapshot. 1–N stock_reservations |
| `stock_movements` | (id, created_at) | qty ±, type, unit_cost, on_hand_after, ref | **Ledger append-only**, partisi bulanan |
| `stock_reservations` | id | order_id, qty, status, expires_at | N–1 sales_orders, N–1 stock_levels |
| `stock_opnames` / `_lines` | id | status, system_qty, counted_qty, variance | N–1 locations |
| `stock_transfers` / `_lines` | id | from/to location, qty_sent, qty_received | 2× N–1 locations |
| `channel_accounts` | id | channel, external_shop_id, markup_pct, default_buffer, stock_location_id | N–1 outlets; 1–N listings, orders, settlements |
| `channel_listings` | id | external_item_id + model_id, variant_id, last_pushed_version | N–1 channel_accounts, N–1 variants |
| `sales_orders` | id | channel_account_id, **external_order_id**, **client_txn_id**, status, total, platform_commission | Semua channel. 1–N order_items, payments, reservations |
| `order_items` | id | variant_id, qty, unit_price, unit_cost_snapshot | 1–N order_item_modifiers |
| `bill_splits` | id | split_type, amount | N–1 sales_orders; N–N order_items |
| `payments` | id | method, amount, pg_reference, status | N–1 sales_orders, cashier_shifts |
| `cashier_shifts` / `cash_movements` | id | opening/expected/counted_cash, variance | N–1 devices, users |
| `shipments` | id | tracking_no, label_url, status | 1–1 sales_orders |
| `webhook_inbox` | id | channel, dedupe_key, raw_payload, status | Sumber replay event |
| `outbox_events` / `sync_jobs` | id | event_type, payload / job_type, priority, attempts | Antrean keluar ke channel |
| `settlements` / `_lines` | id | net_payout, match_status / expected_net, difference | N–1 channel_accounts; line N–1 sales_orders |

**Kunci idempotensi:** `UNIQUE(channel_account_id, external_order_id)`, `UNIQUE(device_id, client_txn_id)`, `UNIQUE(channel, dedupe_key)` pada inbox, dan `UNIQUE(provider, pg_reference)` pada pembayaran.

### 2.2 Arsitektur Webhook & Queue Anti-Overselling

Prinsip & SQL ada di [anti-overselling.md](../01-architecture/anti-overselling.md). Bagian ini menetapkan **topologi antrean** yang akan diimplementasikan.

```
 Platform ──webhook──▶ [Ingestor] ──insert──▶ webhook_inbox ──▶ Q: inbound.events
                          │ 200 OK < 1 dtk                          │
                          ▼                                         ▼
                    (tanpa logika bisnis)                [Order Processor]
                                                         upsert order (idempoten)
                                                         reserve_stock() atomik
                                                                    │ tx yang sama
                                                                    ▼
 POS ◀──WebSocket/FCM── Q: realtime.pos ◀── [Outbox Relay] ◀── outbox_events
                                                  │
                                                  ▼
                                        Q: outbound.stock (debounce per listing)
                                        Q: outbound.status / outbound.price
                                                  │
                                                  ▼
                                    [Sync Worker] ─rate limit per shop─▶ Platform API
                                                  │ gagal N×
                                                  ▼
                                               DLQ + alert
```

| Antrean | Producer | Consumer | Kunci serialisasi / dedupe | Retry | Prioritas |
|---|---|---|---|---|---|
| `inbound.events` | Ingestor | Order Processor | Serial per `external_order_id` (event satu pesanan diproses berurutan) | 8× eksponensial (1 dtk → 10 mnt) | 1 |
| `realtime.pos` | Outbox Relay | Gateway WebSocket/FCM | – | 3× lalu fallback FCM | 1 |
| `outbound.status` | Outbox Relay | Sync Worker | Serial per pesanan | 8× | 2 |
| `outbound.stock` | Outbox Relay | Sync Worker | **Job ID = listing_id** (job baru menggantikan yang antre = coalescing), delay 3 dtk | 8×, buang jika version usang | 3 |
| `outbound.price` | Outbox Relay | Sync Worker | Job ID = listing_id | 5× | 4 |
| `jobs.reconcile` | Scheduler | Reconciler | Per channel_account | – | 5 |

**Aturan yang mencegah overselling antar-channel:**

1. **Reservasi di database, bukan di antrean.** `reserve_stock()` adalah conditional `UPDATE` atomik. Dua pesanan yang datang bersamaan dari Shopee dan GrabFood untuk unit terakhir akan menghasilkan tepat satu yang berhasil.
2. **Event stok ditulis lewat outbox dalam transaksi yang sama.** Tidak ada kondisi "stok berubah tapi push hilang".
3. **Push selalu membawa nilai absolut terbaru** (bukan delta) dan `version`, sehingga job usang dibuang.
4. **Rate limiter token bucket per `channel_account`** di Redis, agar flash sale tidak membuat akun terblokir.
5. **Rekonsiliasi berkala** menutup webhook yang hilang dan stok channel yang melenceng.
6. **Pesanan yang gagal reservasi tidak ditolak otomatis**, tetapi masuk status *perlu tindakan* di POS dengan opsi tolak, ganti item, atau tandai habis.

### 2.3 Rekomendasi Tech Stack

Detail & alasan: [tech-stack.md](../04-tech-stack/tech-stack.md).

| Layer | Pilihan |
|---|---|
| POS | Flutter + SQLite (Drift), offline-first |
| Back office | Next.js + TypeScript |
| Backend | NestJS modular monolith; worker terpisah (proses) dari codebase yang sama |
| Data | PostgreSQL 16 (RLS, partisi), Redis (rate limit, lock, BullMQ) |
| Antrean | BullMQ (MVP), lalu Pub/Sub atau Kafka |
| Realtime | WebSocket + FCM |
| Cloud | GCP/AWS region Jakarta |
| Pembayaran | Xendit / Midtrans / DOKU (QRIS dinamis) |

---

## BAGIAN 3: UI/UX DESIGNER

### 3.1 Sitemap

```
A. APLIKASI POS (tablet, kasir)
├── Login PIN
├── Buka Shift
├── Penjualan (beranda)
│   ├── Pilih varian/modifier (sheet)
│   ├── Diskon (sheet)
│   ├── Hold Order (daftar)
│   ├── Split Bill
│   └── Pembayaran → Struk
├── Pesanan Online (inbox)
│   ├── Tab: Baru · Diproses · Siap · Selesai
│   └── Detail pesanan → Tiket dapur
├── Ketersediaan Menu
├── Riwayat Transaksi → Detail → Refund/Void (PIN supervisor)
├── Kas Masuk/Keluar
├── Tutup Shift → Laporan Shift
└── Pengaturan Perangkat (printer, scanner, sinkron)

B. BACK OFFICE WEB
├── Dashboard (Owner)
├── Penjualan
│   ├── Daftar Pesanan (semua channel)
│   └── Cetak Resi Massal
├── Katalog
│   ├── Produk & Varian · Kategori · Modifier
│   ├── Bundling/Paket
│   └── Bahan Baku & Resep
├── Inventaris
│   ├── Stok per Lokasi · Kartu Stok
│   ├── Penerimaan Barang · Penyesuaian/Waste
│   ├── Stok Opname · Transfer Stok
│   └── Notifikasi Stok
├── Channel
│   ├── Koneksi Akun · Mapping SKU
│   ├── Harga & Markup
│   └── Log Sinkronisasi
├── Laporan
│   ├── Penjualan · Produk Terlaris · Laba Kotor
│   ├── Shift & Kas
│   └── Rekonsiliasi Pencairan
└── Pengaturan
    ├── Outlet · Pengguna & Role · Perangkat
    └── Pajak & Struk · Langganan

C. APLIKASI MOBILE GUDANG (HP)
├── Opname (scan → hitung)
├── Penerimaan Barang
└── Cek Stok (scan)
```

### 3.2 User Flow: Transaksi Kasir

| Langkah | Layar / state | Interaksi & umpan balik |
|---|---|---|
| 1 | Penjualan, keranjang kosong | Fokus otomatis pada input scan. Empty state "Scan atau pilih produk" |
| 2 | Scan / tap produk | Bunyi "beep" + kartu produk berkedip. Item muncul di keranjang. Jika ada modifier wajib, sheet modifier terbuka |
| 3 | Sheet varian/modifier | Tombol "Tambah" nonaktif sampai pilihan wajib terpenuhi. Harga live di tombol |
| 4 | Keranjang terisi | Swipe kiri pada item untuk hapus. Tap item untuk ubah qty/catatan. Total sticky di bawah |
| 5a | **Hold** | Dialog label/no. meja → toast "Disimpan" → keranjang kosong. Badge Hold bertambah |
| 5b | **Bayar** | Layar pembayaran: metode di kiri, nominal di kanan |
| 6 | Tunai | Tombol nominal cepat (uang pas, 50rb, 100rb) dan kembalian tampil besar |
| 6' | QRIS dinamis | QR full-screen + hitung mundur. Saat callback diterima: centang hijau + bunyi. Timeout → opsi buat ulang / ganti metode |
| 6'' | Offline + QRIS | QRIS dinamis disembunyikan, QRIS statis ditampilkan dengan tombol "Konfirmasi diterima" |
| 7 | Sukses | Struk tercetak otomatis (dapat diatur). Tombol "Kirim WA", "Cetak ulang", "Transaksi baru" |
| E | Error printer | Toast "Printer tidak terhubung". Transaksi **tetap tersimpan**, tombol "Coba lagi" |

### 3.3 User Flow: Terima Order Online

| Langkah | Layar / state | Interaksi & umpan balik |
|---|---|---|
| 1 | Layar apa pun | Banner atas berwarna channel (hijau GoFood, hijau tua GrabFood, oranye ShopeeFood/Shopee) + bunyi berulang. Badge "Pesanan Online" bertambah |
| 2 | Tap banner, buka detail | Item, catatan, nama driver/pelanggan, **hitung mundur batas terima** |
| 3a | Stok cukup | Tombol besar **Terima** + pilih estimasi siap (10/15/20 menit). Tiket dapur tercetak |
| 3b | Stok kurang | Item bermasalah disorot merah. Opsi: **Tolak**, **Tandai habis & tolak**, atau **Hubungi pelanggan** (sesuai kemampuan API platform) |
| 3c | Auto-accept aktif | Pesanan langsung berstatus diterima, banner hanya informasi |
| 4 | Tab Diproses | Kartu pesanan dengan timer SLA (kuning > 80%, merah jika lewat) |
| 5 | Tandai **Siap** | Status terkirim ke platform. Kartu pindah ke tab Siap |
| 6 | Driver mengambil (via webhook) | Kartu pindah ke Selesai otomatis |
| E | Koneksi terputus | Banner "Pesanan online tertunda, periksa koneksi". Tablet platform tetap menjadi cadangan selama masa transisi |

### 3.4 Wireframe: Layar Kasir Utama

**Target:** tablet landscape 1280×800 dp (minimum 1024×600), sentuh. Untuk Windows dengan keyboard tersedia pintasan.

```
┌────────────────────────────── HEADER 56dp ──────────────────────────────┐
│ [☰] Outlet · Kasir · ● Online   [🔍 Scan/cari........]   [🔔3] [⏸ Hold 2] │
├────────┬─────────────────────────────────────────────┬───────────────────┤
│ KATEG. │ GRID PRODUK                                 │ PANEL KERANJANG   │
│ 140dp  │ kartu 120×110dp, 4–5 kolom, scroll vertikal │ 380dp, tetap      │
│        │ ┌────┐┌────┐┌────┐┌────┐┌────┐              │ Tipe: [Dine-in ▾] │
│ Semua  │ │img ││img ││img ││img ││HABIS│             │ Meja: [5]         │
│ Kopi ◀ │ │nama││nama││nama││nama││abu  │             │───────────────────│
│ Teh    │ │harga││harga││...││... ││     │            │ item × qty   harga│
│ Snack  │ └────┘└────┘└────┘└────┘└────┘              │  └ modifier       │
│ Paket  │                                             │ (scroll)          │
│ ★Favorit│                                            │───────────────────│
│        │                                             │ Subtotal          │
│        │                                             │ Diskon     [+]    │
│        │                                             │ Pajak/Service     │
│        │                                             │ TOTAL (24sp bold) │
│        │                                             │[Hold][Split][BAYAR]│
└────────┴─────────────────────────────────────────────┴───────────────────┘
```

| Zona | Spesifikasi |
|---|---|
| **Header** | Status koneksi (● hijau/kuning/merah + jumlah transaksi belum tersinkron), input scan selalu siap menerima input scanner, lonceng pesanan online, badge hold |
| **Rail kategori** | Item 56dp. "Favorit" berisi 12 produk terlaris otomatis. Kategori aktif ditandai bar warna |
| **Grid produk** | Kartu menampilkan nama 2 baris, harga, dan badge stok rendah (≤ 5). Kartu habis tampil abu-abu, tetap bisa ditap dengan konfirmasi (untuk barang yang stoknya belum tercatat) |
| **Panel keranjang** | Selalu terlihat, tidak pernah tertutup modal. Tombol **BAYAR** 64dp, warna primer, menampilkan total |
| **Overlay** | Sheet modifier dari bawah (60% tinggi). Banner pesanan online dari atas, tidak menutupi tombol BAYAR |
| **Mode offline** | Strip kuning di bawah header: "Offline · 4 transaksi menunggu sinkron". Fitur yang butuh internet dinonaktifkan dengan keterangan |
| **Aksesibilitas** | Target sentuh ≥ 48dp, kontras ≥ 4.5:1, angka tabular untuk harga, font min 14sp, warna channel selalu disertai label teks |
| **Pintasan (Windows)** | F2 cari, F4 hold, F8 bayar, Esc batal, Enter konfirmasi |
| **Portrait / HP** | Keranjang menjadi bottom sheet yang bisa ditarik, dan grid menjadi 2 kolom |

---

## BAGIAN 4: QA & INTEGRATION SPECIALIST

### 4.1 Daftar Edge Case

| ID | Kategori | Skenario | Perilaku yang diharapkan | Risiko |
|---|---|---|---|---|
| EC-01 | Konektivitas | Internet mati di tengah transaksi tunai | Transaksi tersimpan lokal, struk tercetak, antre sinkron | Tinggi |
| EC-02 | Konektivitas | Internet mati saat QR dinamis tampil dan pelanggan sudah bayar | Status pending. Setelah online, callback/polling menyelesaikan. Kasir punya opsi "cek status" | Tinggi |
| EC-03 | Konektivitas | Offline lama (> 8 jam), ratusan transaksi | Sinkron batch berurutan tanpa duplikat. Aplikasi tetap responsif | Sedang |
| EC-04 | Konektivitas | Koneksi naik-turun (flapping) saat sinkron | Retry idempoten. Tidak ada transaksi ganda | Tinggi |
| EC-05 | Konkurensi | Unit terakhir dipesan bersamaan dari Shopee dan GrabFood | Tepat satu reservasi berhasil, satunya masuk status *perlu tindakan* | Tinggi |
| EC-06 | Konkurensi | POS offline menjual unit terakhir yang juga dipesan online | Stok menjadi negatif, alert muncul, stok 0 di-push ke semua channel | Tinggi |
| EC-07 | Konkurensi | Dua kasir di outlet sama menjual SKU stok 1 saat online | Satu berhasil. Kasir kedua mendapat peringatan stok, bisa lanjut dengan konfirmasi (barang fisik ada) | Sedang |
| EC-08 | Konkurensi | Bahan baku habis karena pesanan POS, sementara pesanan GoFood menu itu masuk | Reservasi bahan gagal, menu otomatis dimatikan, pesanan masuk status *perlu tindakan* | Tinggi |
| EC-09 | API | API marketplace down 30 menit | Push stok antre & retry. Pesanan dikejar oleh polling saat pulih. Alert ke Admin | Tinggi |
| EC-10 | API | Webhook terkirim 2× (duplikat) | Satu pesanan saja | Tinggi |
| EC-11 | API | Webhook datang tidak berurutan (cancel sebelum create) | Status akhir benar (cancelled). Reservasi tidak bocor | Tinggi |
| EC-12 | API | Webhook hilang | Polling `order-pull` menemukan pesanan ≤ 5 menit | Tinggi |
| EC-13 | API | Rate limit 429 saat flash sale | Backoff. Coalescing mengurangi panggilan. Tidak ada akun terblokir | Sedang |
| EC-14 | API | Token OAuth kedaluwarsa/dicabut | Refresh otomatis. Jika gagal, status `disconnected` + notifikasi Owner | Sedang |
| EC-15 | API | Signature webhook tidak valid | Ditolak/diabaikan, tetap dicatat, tidak diproses | Tinggi |
| EC-16 | Data | Item pesanan online belum dipetakan ke SKU | Pesanan tetap masuk dengan flag, muncul di Mapping | Sedang |
| EC-17 | Harga | Markup 20% + pembulatan menghasilkan harga berbeda dari harapan | Harga mengikuti rumus. Preview = harga terkirim | Sedang |
| EC-18 | Harga | Harga dasar diubah saat pesanan online sedang berjalan | Pesanan memakai harga snapshot. Harga channel diperbarui untuk pesanan berikutnya | Sedang |
| EC-19 | Harga | Promo platform vs promo merchant pada satu pesanan | Pemisahan `merchant_promo` vs `platform_promo` benar. Laba kotor benar | Sedang |
| EC-20 | Pembayaran | Callback QRIS datang 2× atau setelah transaksi dibatalkan | Idempoten. Jika sudah batal → tandai untuk refund manual + alert | Tinggi |
| EC-21 | Pembayaran | Pembayaran campuran, salah satu metode gagal | Pesanan tetap `partial`, kasir dapat mengganti metode | Sedang |
| EC-22 | Hardware | Printer Bluetooth putus / kertas habis | Transaksi tersimpan, pesan jelas, cetak ulang tersedia | Sedang |
| EC-23 | Hardware | Scanner mengirim karakter ekstra / prefix | Input dinormalisasi (trim, buang suffix Enter) | Rendah |
| EC-24 | Shift | Aplikasi crash / tablet mati saat shift terbuka | Shift tetap terbuka setelah login ulang. Keranjang aktif dipulihkan | Sedang |
| EC-25 | Shift | Perangkat ganti tanggal/jam secara manual | Waktu server dipakai untuk laporan. Waktu perangkat disimpan terpisah | Sedang |
| EC-26 | Stok | Opname diposting saat penjualan berjalan | Selisih dihitung terhadap snapshot + pergerakan selama hitung (atau freeze_sales) | Sedang |
| EC-27 | Stok | Transfer stok diterima kurang dari dikirim | Selisih tercatat, stok asal tidak berubah lagi | Rendah |
| EC-28 | Multi-tenant | Request tanpa konteks tenant / tenant lain | 0 baris (RLS), 403 di API | Tinggi |

### 4.2 Test Cases

Tipe: **U** unit · **I** integrasi · **E2E** end-to-end · **L** load · **M** manual di perangkat.

| TC | Ref | Prasyarat | Langkah | Hasil yang diharapkan | Tipe | Prioritas |
|---|---|---|---|---|---|---|
| TC-01 | EC-01 | Shift terbuka, online | 1. Putuskan jaringan 2. Jual 3 item tunai 3. Sambungkan lagi | Struk tercetak offline. Order tersinkron ≤ 60 dtk. 1 order di server, stok berkurang tepat | E2E/M | P0 |
| TC-02 | EC-04 | 10 transaksi offline | Sinkronkan sambil jaringan diputus-sambung tiap 2 dtk (toxiproxy) | Tepat 10 order di server, tidak ada duplikat `client_txn_id` | I | P0 |
| TC-03 | EC-03 | Perangkat uji | Buat 500 transaksi offline lalu online | Sinkron selesai < 5 mnt. UI tetap ≥ 50 fps | L/M | P1 |
| TC-04 | EC-05 | SKU stok 1, Shopee + GrabFood aktif | Kirim 2 webhook pesanan bersamaan (k6, 50 iterasi) | Setiap iterasi tepat 1 reservasi sukses. `reserved` ≤ `on_hand` | I/L | P0 |
| TC-05 | EC-05 | SKU stok 100 | 200 pesanan paralel @1 unit dari 3 channel | 100 sukses, 100 perlu tindakan. Ledger = 100 | L | P0 |
| TC-06 | EC-06 | SKU stok 1, POS offline | POS jual 1 → pesanan online 1 masuk → POS online | on_hand = −1 (atau 0 + reservasi gagal), alert muncul, stok 0 di-push ke semua channel | E2E | P0 |
| TC-07 | EC-08 | Menu dengan resep, bahan cukup untuk 1 porsi | Jual 1 di POS → kirim pesanan GoFood menu sama | Menu `unavailable` terkirim ke semua aplikasi. Pesanan GoFood perlu tindakan | E2E | P0 |
| TC-08 | EC-09 | Mock API Shopee mengembalikan 503 | Ubah stok 5× dalam 1 menit, lalu pulihkan API | Hanya nilai terakhir yang di-push setelah pulih. Job lama `skipped` | I | P0 |
| TC-09 | EC-10 | – | Kirim webhook identik 3× | 1 order, 1 reservasi, inbox mencatat duplikat | I | P0 |
| TC-10 | EC-11 | – | Kirim `cancelled` lalu `created` untuk order sama (timestamp benar) | Status akhir cancelled, tidak ada reservasi aktif | I | P0 |
| TC-11 | EC-12 | Webhook dimatikan di mock | Buat pesanan di mock, tunggu job polling | Pesanan muncul ≤ 5 mnt | I | P0 |
| TC-12 | EC-13 | Mock rate limit 10 req/dtk | Ubah 1.000 SKU sekaligus | Tidak ada 429 beruntun > 3. Semua SKU sinkron ≤ 10 mnt | L | P1 |
| TC-13 | EC-14 | Token kedaluwarsa | Picu push stok | Token di-refresh, push sukses. Jika refresh gagal → status disconnected + notifikasi | I | P1 |
| TC-14 | EC-15 | – | Kirim webhook dengan signature salah | HTTP sesuai spesifikasi platform, `signature_valid=false`, tidak diproses | U/I | P0 |
| TC-15 | EC-16 | Item channel tanpa mapping | Kirim pesanan | Order masuk, `is_unmapped=true`, muncul di halaman Mapping | I | P1 |
| TC-16 | EC-17 | Harga dasar 22.000, markup 20%, pembulatan 500 | Hitung target harga | 26.500 di preview **dan** di payload ke platform | U | P0 |
| TC-17 | EC-17 | Matriks: markup {0, 15, 20, 25}% × pembulatan {0, 100, 500, 1000} × 50 harga | Bandingkan `v_channel_listing_targets` dengan perhitungan referensi | 100% cocok | U | P1 |
| TC-18 | EC-18 | Pesanan online aktif | Ubah harga dasar | `order_items.unit_price` lama tetap. Push harga baru ke channel | I | P1 |
| TC-19 | EC-19 | Pesanan dengan 2 jenis promo | Lihat laporan laba kotor | Hanya promo merchant mengurangi laba | U | P1 |
| TC-20 | EC-02, EC-20 | QRIS dinamis tampil | Bayar via simulator PG, putuskan jaringan POS, kirim callback 2× | 1 payment `paid`. POS ter-update saat online | I/M | P0 |
| TC-21 | EC-21 | Total 100.000 | Tunai 50.000 + QRIS gagal | Status `partial`, sisa 50.000, ganti ke EDC berhasil | E2E | P1 |
| TC-22 | EC-22 | Printer BT terhubung | Matikan printer, selesaikan transaksi | Transaksi tersimpan, pesan error, cetak ulang sukses setelah printer hidup | M | P1 |
| TC-23 | EC-23 | 3 tipe scanner tersertifikasi | Scan 20 barcode (EAN-13, Code128, QR) | 100% terbaca tanpa karakter ekstra | M | P2 |
| TC-24 | EC-24 | Shift terbuka, keranjang berisi | Force-kill aplikasi, buka lagi | Shift & keranjang pulih | M | P1 |
| TC-25 | EC-26 | Opname berjalan | Jual 2 unit saat menghitung, lalu posting | Variance memperhitungkan penjualan selama hitung | I | P1 |
| TC-26 | EC-28 | 2 tenant | Query API & DB dengan token tenant A untuk data tenant B | 403 / 0 baris | I | P0 |
| TC-27 | – | Shift tutup | Kas awal 500.000, tunai masuk 1.200.000, kas keluar 50.000, hitung fisik 1.640.000 | expected 1.650.000, variance −10.000, wajib catatan | U/E2E | P0 |

### 4.3 Lingkungan & Alat Uji

| Kebutuhan | Alat |
|---|---|
| Mock API platform (Shopee, TikTok, Grab, GoFood) | WireMock / Prism dari kontrak adapter + sandbox resmi jika tersedia |
| Simulasi jaringan buruk | Toxiproxy (latensi, putus-sambung), Network Link Conditioner di perangkat |
| Uji beban & konkurensi | k6 (webhook paralel, pesanan bersamaan) |
| Unit/integrasi backend | Jest + Testcontainers (PostgreSQL, Redis asli) |
| Aplikasi POS | Flutter integration_test + device lab (2 tablet, 3 printer, 2 scanner) |
| Payment | Sandbox/simulator payment gateway |
| Gerbang rilis | Semua TC **P0** lolos, 0 bug kritis terbuka, uji pilot 2 minggu dalam shadow mode |
