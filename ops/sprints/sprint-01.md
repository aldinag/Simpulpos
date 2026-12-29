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
| BE-1 | Backend | Kode pairing, register, daftar, ubah nama, dan cabut perangkat | `apps/api`, `database` | Satu kode yang dipakai dua tablet bersamaan hanya berhasil sekali. Perangkat yang dicabut langsung ditolak | Selesai |
| BE-2 | Backend | Atur PIN, daftar kasir, login PIN | `apps/api`, `database` | Setelah 5 kali salah, kasir terkunci di perangkat itu. Kasir outlet lain ditolak | Selesai |
| FE-1 | Frontend | Login, kerangka menu, dan halaman Perangkat di back office | `apps/backoffice` | Sesi bertahan setelah halaman dimuat ulang tanpa menyimpan token di penyimpanan browser | Selesai |
| FE-2 | Frontend | Pairing, pilih kasir, PIN, dan login offline di POS | `apps/pos` | Kasir yang pernah login online bisa masuk tanpa internet selama 7 hari | Selesai |
| QA-1 | QA | Uji hasil gabungan | berkas uji | Tidak ada temuan P0 atau P1 yang terbuka | Menunggu |

## Keputusan teknis

- Prefiks struk dipilih server secara berurutan (A, B, …) dan tidak pernah dipakai ulang di outlet yang sama, supaya nomor struk tidak bentrok dengan perangkat lama.
- Satu perangkat hanya punya satu sesi kasir aktif.
- Token perangkat yang tidak berlaku dijawab dengan kode `DEVICE_REVOKED`, supaya tablet bisa membedakannya dari sesi kasir yang habis.
- PIN diatur lewat API di sprint ini. Halaman pengaturannya ikut halaman Pengguna di Sprint 2.

- 502 dan 504 dari proxy juga dianggap server mati, sehingga kasir bisa masuk offline.

## Temuan QA

| # | Tingkat | Temuan | Status |
|---|---|---|---|
| 1 | P1 | PIN lama tetap berlaku offline setelah diganti, walau tablet sudah online lagi | Diperbaiki |
| 2 | P1 | PostgreSQL mati dijawab 500, sehingga tablet tidak beralih ke login offline | Diperbaiki |
| 3 | P1 | Jawaban refresh yang hilang membuat Owner keluar beberapa saat kemudian | Diperbaiki untuk pengulangan dalam 10 detik |
| 4 | P2 | Sesi offline tidak diperiksa lagi setelah tablet online | Diperbaiki |
| 5 | P2 | Verifier kasir yang dihapus bisa tertulis lagi jika sedang dibuat | Diperbaiki |
| 6 | P2 | Penyimpanan yang gagal dihapus menghidupkan lagi tablet yang dicabut | Diperbaiki |
| 7 | P2 | Tab lain keluar saat pengguna yang sama login ulang | Diperbaiki |
| 8 | P2 | Kode pairing tetap berlaku setelah pembuatnya dinonaktifkan | Diperbaiki |
| 9 | P2 | Batas per IP bisa dilewati dengan berganti alamat IPv6 dalam satu blok | Diperbaiki |
| 10 | P2 | Karakter NUL di email menghasilkan 500 | Diperbaiki |
| 11 | P2 | Sesi offline yang dimulai menjelang hari ke-7 tetap berjalan sampai 12 jam | Terbuka, butuh keputusan Owner |
| 12 | P2 | Batas 7 hari bisa diulur dengan memundurkan jam selagi aplikasi tertutup | Risiko diterima: tablet offline tidak punya jam tepercaya |
| 13 | P2 | Tablet di outlet yang diarsipkan tetap bisa dipakai | Ditunda ke Sprint 2, bersama fitur arsip outlet |

## Untuk sprint berikutnya

- Hanya Owner yang boleh mengatur PIN dan peran Owner. Sekarang hanya Owner yang punya `user.manage`, jadi belum berisiko. Wajib sebelum halaman Pengguna di Sprint 2.
- Mengganti PIN belum membuka kunci 5 menit yang sedang berjalan.

## Hasil dan blocker

Dicoba langsung dengan API, browser, dan emulator Android: pairing, login PIN, login offline dalam mode pesawat (PIN salah dan benar), penolakan kasir yang belum pernah login online, dan pencabutan tablet.

Belum diuji: tablet sungguhan, termasuk kecepatan Argon2id di perangkat murah, dan HTTPS di balik proxy. Tidak ada blocker.
