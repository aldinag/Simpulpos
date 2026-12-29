# Rencana Implementasi: Auth & Perangkat

| Atribut | Nilai |
|---|---|
| Status | Disetujui Owner 2026-12-28 (K1–K3 sesuai rekomendasi) |
| Tanggal | 2026-12-28 |
| Acuan | [api-spec.md](../07-api/api-spec.md) §1.1 dan §2.1, [0001_foundation.sql](../../database/migrations/0001_foundation.sql), [0008_row_level_security.sql](../../database/migrations/0008_row_level_security.sql) |

## Hasil yang dituju

1. Owner dan Admin Gudang login ke back office dengan email dan password.
2. Owner menghubungkan tablet kasir dengan kode pairing, dan bisa mencabutnya kapan saja.
3. Kasir memilih nama lalu memasukkan PIN, termasuk saat internet mati.
4. Setiap endpoint lain tinggal menyatakan izin yang dibutuhkan. Tenant dan RLS terpasang otomatis.

**Di luar cakupan:** `/auth/pin-verify` (Fase 2), CRUD user, role, dan outlet (rencana terpisah), pendaftaran mandiri, serta lupa password lewat email.

## Keputusan Owner

| # | Pertanyaan | Rekomendasi | Akibatnya |
|---|---|---|---|
| K1 | Boleh satu email dipakai di beberapa bisnis? | **Tidak.** Satu email untuk satu bisnis | Login cukup email dan password. Pemilik dua bisnis terpisah butuh dua email. Banyak outlet dalam satu bisnis tetap bisa |
| K2 | Boleh kasir masuk saat offline? | **Boleh**, jika pernah login online di tablet itu dalam 7 hari terakhir | Kasir yang dinonaktifkan masih bisa masuk di tablet yang tetap offline, paling lama 7 hari |
| K3 | Bagaimana bisnis baru dibuat selama MVP? | **Oleh tim kita** lewat perintah CLI | Tidak ada halaman daftar. Reset password Owner juga lewat CLI |

## Celah di rancangan sekarang

| Celah | Penyelesaian |
|---|---|
| RLS membuat API melihat 0 baris sebelum tenant diketahui, jadi login lewat email tidak mungkin | Dua fungsi `SECURITY DEFINER` yang hanya mengembalikan ID: cari user dari email, cari tenant dari kode pairing. Hash password tetap dibaca di bawah RLS |
| Email hanya unik per tenant | Unique index global pada `users.email` (K1) |
| Belum ada tempat menyimpan sesi, kode pairing, dan token perangkat | Migrasi 0009 |
| Klaim `perms` di JWT tidak bisa membedakan izin per outlet dan tetap berlaku setelah izin dicabut | Izin dibaca dari database di setiap request. `perms` dihapus dari JWT, dan `/me` mengembalikan izin untuk tampilan |
| Token kasir berlaku 12 jam, padahal tablet bisa offline lebih lama | `/pos/sync/*` menerima `device_token`. ID kasir ikut di tiap transaksi dan diperiksa server |
| Kasir harus memilih nama, tetapi belum ada endpoint daftarnya | Tambah `GET /devices/me/cashiers` (nama dan ID saja) |
| Kode pairing 6 digit mudah ditebak karena berlaku lintas tenant | Ganti ke 8 karakter tanpa huruf yang mirip, ditambah rate limit |

## Migrasi `0009_auth.sql`

- `auth_sessions`: user, perangkat (opsional), hash refresh token, hash token sebelumnya, kedaluwarsa, waktu dicabut.
- `device_pairing_codes`: hash kode, outlet, nama perangkat, prefiks struk, pembuat, kedaluwarsa, waktu dipakai.
- `devices.token_hash`.
- Unique index global `users.email` dan dua fungsi pencarian di atas, dengan `search_path` terkunci dan `EXECUTE` dicabut dari `PUBLIC`.
- RLS untuk kedua tabel baru. Tabel didaftarkan di `DOMAINS`, lalu `pnpm db:docs`.

## Desain keamanan

| Hal | Keputusan |
|---|---|
| Password dan PIN | Argon2id dari `node:crypto`, tanpa dependensi native. Disimpan dalam format PHC agar parameter bisa dinaikkan |
| Access token | JWT HS256 lewat `jose`: 15 menit untuk back office, 12 jam untuk kasir. Isi: `sub`, `tid`, `sid`, `oid`, `did`, `exp` |
| Refresh dan device token | `<tenant_id>.<id sesi/perangkat>.<256-bit acak>`, disimpan sebagai SHA-256. ID tenant di depan membuat pencariannya tetap di bawah RLS |
| Rotasi refresh token | Diganti setiap dipakai. Token lama yang dipakai lagi setelah 10 detik mencabut sesinya. Dalam 10 detik itu, token pengganti yang sama dikirim ulang, sehingga dua tab tidak saling mengeluarkan dan jawaban yang hilang di jaringan bisa diulang |
| Cookie | `HttpOnly`, `Secure`, `SameSite=Strict`, path `/api/v1/auth`, dan pemeriksaan header `Origin`. Back office dan API harus berada di domain induk yang sama |
| Access token di browser | Hanya di memori, tidak di `localStorage` |
| Pencabutan | Status user, sesi, dan perangkat diperiksa di setiap request, jadi berlaku seketika |
| Percobaan gagal | Password: 10 kali per 15 menit per email dan per IP. PIN: 5 kali per kasir per perangkat, lalu terkunci 5 menit. Pairing: 10 kali per 15 menit per IP. Jika Redis mati, login ditolak dengan 503 |
| Pesan gagal | Sama untuk email yang tidak terdaftar dan password salah, dengan waktu respons yang setara |
| PIN offline | Tablet membuat verifier sendiri setelah login online dan menyimpannya di Android Keystore. Hash dari server tidak pernah dikirim, hanya versi PIN-nya, supaya verifier lama dibuang begitu tablet online setelah PIN diganti. Setelah 5 kali salah, kasir wajib online |
| Audit | Login berhasil dan gagal, pairing, pencabutan, dan ubah PIN dicatat di `audit_logs` tanpa menyimpan rahasia |

PIN 4–6 digit tetap lemah jika tablet dicuri dan Keystore-nya berhasil dibongkar. Pencabutan perangkat adalah perlindungan utamanya.

## Tahapan

Setiap tahap adalah satu PR ke `dev` dengan CI lolos.

| # | Isi | Selesai jika |
|---|---|---|
| 1 ✅ | **Fondasi:** migrasi 0009, hashing, token, format error RFC 7807, validasi input | Uji SQL membuktikan fungsi pencarian tidak membocorkan kolom lain |
| 2 ✅ | **Back office API:** login, refresh, logout, `/me`, guard `@RequirePermission`, CLI `tenant:create`, password dev di seed | Request tanpa izin ditolak dan data tenant lain tidak terlihat |
| 3 ✅ | **Perangkat:** kode pairing, register, daftar, ubah, cabut | Kode hanya bisa dipakai sekali, juga saat dua tablet memakainya bersamaan |
| 4 ✅ | **PIN:** `PUT /users/{id}/pin`, daftar kasir, `pin-login` | Penguncian berlaku dan kasir outlet lain ditolak |
| 5 ✅ | **UI back office:** halaman login, perlindungan rute, halaman Perangkat | Owner bisa pairing dan mencabut tablet lewat browser |
| 6 ✅ | **UI POS:** pairing, pilih kasir, keypad PIN, login offline | Berjalan di APK debug, termasuk dalam mode pesawat |

Tahap 5 dan 6 bisa dikerjakan bersamaan. Kontrak di `packages/contracts/openapi.yaml` dan `api-spec.md` diperbarui di tahap yang mengubahnya.

## Uji wajib

- Semua endpoint selain yang terdaftar publik menolak request tanpa token. Uji menelusuri daftar rute, supaya endpoint baru tidak terlewat.
- `*` memberi semua izin. Izin di outlet A tidak berlaku di outlet B.
- User dinonaktifkan, sesi dicabut, atau perangkat dicabut: request berikutnya mendapat 401.
- Refresh token lama yang dipakai ulang mencabut sesi. Dua refresh bersamaan tidak mencabutnya.
- JWT dengan `alg` lain, tanda tangan salah, atau kedaluwarsa ditolak.
- Password, PIN, dan token tidak muncul di log maupun audit.
