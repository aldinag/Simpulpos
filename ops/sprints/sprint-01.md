# Sprint 01: Perangkat dan kasir

| Atribut | Nilai |
|---|---|
| Mulai / selesai | 2026-12-28 / – |
| Status | Berjalan |
| PR | – |

**Tujuan:** Owner menghubungkan tablet lewat back office, dan kasir masuk dengan PIN di tablet itu, termasuk saat internet mati.

Acuan: [rencana auth](../../docs/10-implementation-plans/auth.md) tahap 3–6. Kontrak: `packages/contracts/openapi.yaml`.

## Task

| ID | Peran | Task | File yang dimiliki | Kriteria selesai | Status |
|---|---|---|---|---|---|
| BE-1 | Backend | Kode pairing, register, daftar, ubah nama, dan cabut perangkat | `apps/api`, `database` | Satu kode yang dipakai dua tablet bersamaan hanya berhasil sekali. Perangkat yang dicabut langsung ditolak | Berjalan |
| BE-2 | Backend | Atur PIN, daftar kasir, login PIN | `apps/api`, `database` | Setelah 5 kali salah, kasir terkunci di perangkat itu. Kasir outlet lain ditolak | Berjalan |
| FE-1 | Frontend | Login, kerangka menu, dan halaman Perangkat di back office | `apps/backoffice` | Sesi bertahan setelah halaman dimuat ulang tanpa menyimpan token di penyimpanan browser | Berjalan |
| FE-2 | Frontend | Pairing, pilih kasir, PIN, dan login offline di POS | `apps/pos` | Kasir yang pernah login online bisa masuk tanpa internet selama 7 hari | Berjalan |
| QA-1 | QA | Uji hasil gabungan | berkas uji | Tidak ada temuan P0 atau P1 yang terbuka | Menunggu |

## Keputusan teknis

- Prefiks struk dipilih server secara berurutan (A, B, …) dan tidak pernah dipakai ulang di outlet yang sama, supaya nomor struk tidak bentrok dengan perangkat lama.
- Satu perangkat hanya punya satu sesi kasir aktif.
- Token perangkat yang tidak berlaku dijawab dengan kode `DEVICE_REVOKED`, supaya tablet bisa membedakannya dari sesi kasir yang habis.
- PIN diatur lewat API di sprint ini. Halaman pengaturannya ikut halaman Pengguna di Sprint 2.

## Temuan QA

| # | Tingkat | Temuan | Status |
|---|---|---|---|

## Hasil dan blocker
