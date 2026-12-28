# ADR-0002: Ledger Stok + Reservasi Atomik

| Atribut | Nilai |
|---|---|
| Status | Proposed |
| Tanggal | 2026-12-15 |
| Pengambil keputusan | System Architect, Engineering Lead |

## Konteks

Stok dibaca dan diubah oleh POS (termasuk offline), 2–5 channel online, transfer, dan opname. Overselling adalah keluhan utama merchant omnichannel. Kita butuh akurasi, jejak audit, dan dasar perhitungan HPP.

## Opsi yang Dipertimbangkan

1. **Kolom `qty` tunggal yang di-update langsung:** sederhana, tetapi tanpa jejak audit dan rawan race condition.
2. **Ledger append-only + snapshot `stock_levels` + reservasi:** akurat, bisa diaudit, mendukung HPP dan rekonsiliasi.
3. **Event sourcing penuh:** sangat fleksibel, tetapi kompleks untuk tim awal.

## Keputusan

**Opsi 2.**
- `stock_movements` adalah sumber kebenaran (append-only).
- `stock_levels(on_hand, reserved, version)` diperbarui dalam transaksi yang sama dengan insert ledger.
- Pesanan online mereservasi stok via conditional update `WHERE on_hand - reserved >= qty`.
- Perubahan dipublikasikan melalui outbox untuk sinkronisasi channel.

## Konsekuensi

- **Positif:** bebas race condition tanpa lock eksplisit, audit lengkap, snapshot bisa dibangun ulang, dan HPP rata-rata bergerak mudah dihitung.
- **Negatif:** volume tabel ledger besar sehingga perlu partisi per bulan. Reservasi butuh job TTL.
- **Tindak lanjut:** job verifikasi harian yang membandingkan `stock_levels` dengan Σ `stock_movements`.
