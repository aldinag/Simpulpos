# ADR-0001: Modular Monolith untuk Backend

| Atribut | Nilai |
|---|---|
| Status | Proposed |
| Tanggal | 2026-12-15 |
| Pengambil keputusan | System Architect, Engineering Lead |

## Konteks

Tim awal kecil (estimasi 4–8 engineer) dengan target MVP dalam 3 bulan. Domain sudah jelas (katalog, inventaris, order, payment, channel), tetapi volume awal masih rendah. Konsistensi stok membutuhkan transaksi lintas tabel yang kuat.

## Opsi yang Dipertimbangkan

1. **Microservices sejak awal:** skalabilitas independen, tetapi overhead operasional tinggi, konsistensi stok butuh saga, dan MVP melambat.
2. **Modular monolith:** satu deployable dan satu database, dengan batas modul ketat. Development cepat dan transaksi ACID lintas modul tetap tersedia.
3. **Monolith tanpa batas modul:** paling cepat di awal, tetapi sulit dipecah nanti.

## Keputusan

**Opsi 2: modular monolith** (NestJS) dengan aturan:
- Modul tidak boleh menulis tabel milik modul lain
- Komunikasi antarmodul lewat interface servis atau event outbox
- Worker (sync, webhook, reconcile) dijalankan sebagai proses terpisah dari codebase yang sama

## Konsekuensi

- **Positif:** MVP lebih cepat, transaksi stok atomik sederhana, operasional ringan.
- **Negatif:** semua modul ikut di-deploy bersama, dan scaling hanya bisa dilakukan per proses (API vs worker).
- **Tindak lanjut:** evaluasi pemecahan modul Channel Integration menjadi service terpisah di Fase 3 jika throughput sinkronisasi menjadi bottleneck.
