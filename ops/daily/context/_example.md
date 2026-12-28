# Konteks Harian: CONTOH (bukan data nyata)

> File contoh untuk menunjukkan cara mengisi template. Salin ke `ops/daily/context/<YYYY-MM-DD>.md` lalu sesuaikan.

## 1. Status Task Kemarin

| ID | Task | Divisi | Status | Catatan |
|---|---|---|---|---|
| BE-01 | Migrasi skema inti 0001–0008 | BE | Sebagian | Uji di PostgreSQL masih berjalan |
| FE-01 | Setup proyek Flutter POS + tema | FE | Selesai | |
| QA-01 | Setup Testcontainers PostgreSQL | QA | Tertunda | Menunggu skema final |

## 2. Backlog Hari Ini

| ID | Item backlog | Divisi | Prioritas | Referensi |
|---|---|---|---|---|
| BE-02 | Webhook ingestor generik + tabel inbox + verifikasi signature | BE | P0 | `docs/01-architecture/integration-flow.md` |
| BE-03 | Endpoint `POST /pos/sync/orders` (idempoten) | BE | P0 | US-K07 |
| FE-02 | Layar Penjualan: grid produk + panel keranjang (data dummy) | FE | P0 | `docs/09-team-deliverables/` §3.4 |
| FE-03 | Banner status online/offline + antrean sinkron | FE | P1 | US-K07 |
| QA-02 | Skenario uji konkurensi reservasi stok (k6) | QA | P0 | EC-05, TC-04, TC-05 |

## 3. Batasan & Informasi Tambahan

- Kapasitas: 2 BE, 1 FE, 1 QA.
- Approval Shopee Open Platform: belum ada kabar.
- Keputusan Owner: MVP memakai Shopee via aggregator (ADR-0003).
