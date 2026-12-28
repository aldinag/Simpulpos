# ADR-0004: Satu Monorepo untuk Semua Aplikasi

| Atribut | Nilai |
|---|---|
| Status | Accepted |
| Tanggal | 2026-12-28 |
| Pengambil keputusan | Owner |

## Konteks

Simpul terdiri dari POS (Flutter), back office (Next.js), dan backend (NestJS) yang memakai kontrak API yang sama. Tim awalnya kecil.

## Opsi yang Dipertimbangkan

1. **Satu monorepo:** perubahan kontrak, backend, dan back office masuk dalam satu PR. CI perlu dibatasi ke bagian yang berubah saat repo membesar.
2. **Satu repo per aplikasi:** hak akses dan rilis terpisah, tetapi setiap perubahan kontrak harus dikoordinasikan antar repo.

## Keputusan

**Opsi 1**, dengan pnpm workspaces dan Turborepo. Proyek Dart ada di repo yang sama tetapi di luar workspace pnpm.

## Konsekuensi

- **Positif:** kontrak dan pemakainya tidak bisa berbeda versi di `dev`.
- **Negatif / trade-off:** dua toolchain (Node dan Flutter) di satu repo.
- **Tindak lanjut:** `apps/pos` jadi kandidat pertama untuk dipisah jika timnya berdiri sendiri. Batas antar modul backend dijaga oleh `pnpm lint:boundaries`.
