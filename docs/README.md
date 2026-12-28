# Simpul: Blueprint Produk & Arsitektur

Rancangan produk dan arsitektur untuk **aplikasi kasir (POS) dan manajemen stok** yang terintegrasi secara real-time dengan marketplace (TikTok Shop/Tokopedia, Shopee) dan layanan pesan-antar makanan (GoFood, GrabFood, ShopeeFood), untuk bisnis retail dan F&B di Indonesia.

| Atribut | Nilai |
|---|---|
| Status | Draft v0.1, siap direview |
| Tanggal | 15 Desember 2026 |
| Pembaca | Product, Engineering, Design, Stakeholder bisnis |
| Bahasa | Indonesia |

---

## Struktur Folder

```
simpul-platform/                  (folder kode: lihat README.md di root)
├── CHANGELOG.md                  ← Riwayat revisi
├── docs/
│   ├── README.md                 ← Anda di sini (indeks blueprint)
│   ├── 00-overview/
│   │   ├── executive-summary.md  ← Ringkasan untuk stakeholder
│   │   ├── scope-and-requirements.md ← Kebutuhan fitur per modul
│   │   └── glossary.md           ← Istilah & singkatan
│   ├── 01-architecture/
│   │   ├── system-architecture.md    ← Komponen & prinsip desain
│   │   ├── integration-flow.md       ← Alur webhook & sinkronisasi
│   │   ├── anti-overselling.md       ← Strategi konsistensi stok
│   │   ├── fnb-recipe-flow.md        ← Bahan baku → ketersediaan menu
│   │   └── channel-integration-notes.md ← Realitas API tiap platform
│   ├── 02-database/
│   │   ├── erd.md                ← Diagram relasi entitas
│   │   └── data-dictionary.md    ← Detail tabel, kolom, constraint
│   ├── 03-ux/
│   │   ├── user-flows.md         ← Alur pengguna per peran
│   │   ├── pages-kasir.md        ← Daftar halaman: Kasir
│   │   ├── pages-admin-gudang.md ← Daftar halaman: Admin Gudang
│   │   └── pages-owner.md        ← Daftar halaman: Owner
│   ├── 04-tech-stack/
│   │   └── tech-stack.md         ← Rekomendasi teknologi & alasan
│   ├── 05-roadmap/
│   │   ├── roadmap.md            ← Fase 0 → MVP → Fase 2 → Fase 3
│   │   └── risks-and-mitigation.md
│   ├── 06-decisions/             ← Architecture Decision Records (ADR)
│   │   ├── ADR-0001-modular-monolith.md
│   │   ├── ADR-0002-stock-ledger-and-reservation.md
│   │   ├── ADR-0003-aggregator-first-for-marketplace.md
│   │   └── ADR-0004-monorepo.md
│   ├── 07-api/
│   │   ├── api-spec.md           ← Konvensi + katalog endpoint per modul
│   │   ├── examples.md           ← Contoh detail: sync POS offline, QRIS,
│   │   │                           terima pesanan online, posting opname
│   │   └── realtime-events.md    ← Event WebSocket ke POS & back office
│   ├── 08-integrations/
│   │   ├── adapter-design.md     ← Interface adapter, model ternormalisasi,
│   │   │                           retry/rate limit/DLQ, strategi pengujian
│   │   ├── shopee.md
│   │   ├── tiktokshop-tokopedia.md
│   │   ├── grabfood.md
│   │   ├── gofood.md
│   │   ├── shopeefood.md
│   │   └── aggregator.md
│   ├── 09-team-deliverables/
│   │   └── parallel-team-deliverable-v1.md ← PRD & user stories, ERD teks,
│   │                                         queue anti-overselling, sitemap,
│   │                                         wireframe kasir, edge & test cases
│   └── 10-implementation-plans/
│       └── auth.md               ← Rencana login & perangkat
├── database/                     ← Skema PostgreSQL siap jalan (lihat database/README.md)
│   ├── migrations/               ← 0001–0008: tabel, fungsi stok, RLS
│   ├── seeds/                    ← data demo
│   └── tests/                    ← uji fungsi stok, RLS, race condition
├── diagrams/                     ← Sumber diagram Mermaid (.mmd)
│   ├── system-architecture.mmd
│   ├── order-ingestion-sequence.mmd
│   └── erd.mmd
├── templates/
│   └── adr-template.md           ← Template untuk keputusan baru
├── ops/                          ← Alur kerja harian tim agent (lihat ops/README.md)
│   └── daily/                    ← konteks harian, laporan, log approval Owner
└── .claude/
    ├── agents/                   ← backend-engineer, frontend-uiux-engineer,
    │                               qa-integration-specialist (read-only)
    └── skills/daily-standup/     ← Orchestrator harian: /daily-standup
```

## Urutan Membaca yang Disarankan

| Peran | Mulai dari |
|---|---|
| Stakeholder / Owner bisnis | `executive-summary.md` → `roadmap.md` → `ops/README.md` (approval harian) |
| Product Manager | `scope-and-requirements.md` → `03-ux/` → `roadmap.md` |
| Engineer Backend | `system-architecture.md` → `anti-overselling.md` → `database/README.md` → `07-api/` → `08-integrations/` → `06-decisions/` |
| Engineer Mobile / Frontend | `03-ux/` → `tech-stack.md` |
| Designer UI/UX | `user-flows.md` → `pages-*.md` |

## Konvensi

- **Penamaan file:** `kebab-case.md`. Folder diberi prefiks angka sesuai urutan baca.
- **Diagram:** ditulis dalam [Mermaid](https://mermaid.js.org/). Sumber ada di `diagrams/` dan disalin ke dokumen terkait.
- **Keputusan arsitektur:** setiap keputusan penting dicatat sebagai ADR di `docs/06-decisions/` dengan template `templates/adr-template.md`.
- **Perubahan dokumen:** catat di `CHANGELOG.md`.
- **Hal yang perlu diverifikasi** (status API pihak ketiga, biaya, dll.) ditandai dengan label **⚠️ Verifikasi**.
