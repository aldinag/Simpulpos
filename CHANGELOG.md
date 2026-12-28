# Changelog

Semua perubahan penting pada dokumen blueprint dicatat di sini.
Format mengikuti [Keep a Changelog](https://keepachangelog.com/id-ID/1.1.0/).

## [Unreleased] - Monorepo, tim paralel & alur kerja harian

### Ditambahkan
- Monorepo `simpul-platform`: kerangka API, worker, back office, POS, kontrak OpenAPI, penerap migrasi, dan CI. Blueprint disalin ke repo ini (ADR-0004).
- `docs/09-team-deliverables/parallel-team-deliverable-v1.md`: PRD (user stories Kasir/Admin Gudang/Owner + matriks prioritas), ERD tabel teks + topologi antrean anti-overselling, sitemap + user flow + spesifikasi wireframe layar kasir, 28 edge case + 27 test case.
- Tim agent Claude Code: `.claude/agents/` (backend-engineer, frontend-uiux-engineer, qa-integration-specialist; read-only) dan skill Orchestrator `.claude/skills/daily-standup/` dengan gerbang approval Owner.
- `ops/`: template konteks harian, template laporan, log approval.
- `database/tools/gen_data_dictionary.py`: generator data dictionary dari katalog PostgreSQL + komentar migrasi.

### Diubah
- `docs/02-database/data-dictionary.md` ditulis ulang dari skema SQL terbaru: 55 tabel dalam 8 domain, 637 kolom (tipe, null, default, FK, keterangan), 41 enum dengan daftar nilainya, constraint & index, status RLS, 10 fungsi, dan 2 view.

## [0.2.0] - 2026-12-15

### Ditambahkan
- `database/`: skema PostgreSQL lengkap dalam 8 migrasi (55 tabel, ledger stok berpartisi bulanan, 10 fungsi termasuk `reserve_stock`/`consume_reservation`/`release_reservation`/`consume_recipe`/`sellable_qty`, view `v_stock_available` & `v_channel_listing_targets`, isolasi tenant dengan RLS), seed demo, dan uji fungsional. Semua migrasi, seed, 13 uji fungsi/RLS, dan uji race condition reservasi lolos di PostgreSQL 14.
- `docs/07-api/`: spesifikasi API v1 (auth JWT & PIN perangkat, Idempotency-Key, cursor pagination, error RFC 7807, katalog endpoint per modul), contoh alur kritis, dan event realtime WebSocket.
- `docs/08-integrations/`: desain adapter channel (interface, model ternormalisasi, debounce/batch, retry/rate limit/DLQ, strategi pengujian) dan satu dokumen per channel: Shopee, TikTok Shop/Tokopedia, GrabFood, GoFood, ShopeeFood, aggregator.

## [0.1.0] - 2026-12-15

### Ditambahkan
- Draft awal blueprint: arsitektur, alur integrasi, strategi anti-overselling, ERD, data dictionary, user flow, daftar halaman per peran, tech stack, roadmap, risiko.
- ADR-0001 sampai ADR-0003.
- Sumber diagram Mermaid dan template ADR.
