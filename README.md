# Simpul

Aplikasi kasir (POS) dan manajemen stok yang tersambung real-time ke TikTok Shop/Tokopedia, Shopee, GoFood, GrabFood, dan ShopeeFood. Rancangan produk dan arsitekturnya ada di [docs/README.md](docs/README.md).

## Isi repo

| Folder | Isi |
|---|---|
| `apps/api` | Backend NestJS. Satu codebase, dua proses: `main` (HTTP) dan `worker` (antrean & job terjadwal) |
| `apps/backoffice` | Web Owner & Admin Gudang (Next.js) |
| `apps/pos` | Aplikasi kasir (Flutter), lihat [README-nya](apps/pos/README.md) |
| `packages/contracts` | `openapi.yaml` + klien TypeScript yang dibuat darinya |
| `packages/escpos` | Format struk printer thermal (paket Dart, dipakai `apps/pos`) |
| `database` | Migrasi, seed, dan uji SQL, lihat [README-nya](database/README.md) |
| `infra` | Setup lokal |
| `docs`, `diagrams`, `templates`, `ops`, `.claude` | Blueprint dan alur kerja harian |

## Branch

Pengembangan dilakukan di `dev`. `master` sengaja dibiarkan kosong sampai ada rilis pertama.

## Menjalankan secara lokal

Butuh Node 24, Docker, dan `psql`. Jika `pnpm` belum ada, jalankan `corepack enable`.

```bash
cp .env.example .env
```

```bash
pnpm install
```

```bash
docker compose up -d --wait
```

```bash
pnpm db:migrate
```

```bash
psql postgres://app_migrator:simpul_dev@localhost:5442/simpul -v ON_ERROR_STOP=1 -f database/seeds/0001_dev_seed.sql
```

```bash
pnpm dev
```

Akun demo: `owner@demo.test` dan `gudang@demo.test`, password `simpul-dev`.

Back office: http://localhost:3000. API: http://localhost:3001/api/v1/health/ready.

## Perintah lain

| Perintah | Kegunaan |
|---|---|
| `pnpm turbo run build typecheck test` | Build dan unit test |
| `pnpm test:int` | Uji API terhadap database dan Redis sungguhan (butuh seed) |
| `pnpm cli tenant:create …` | Membuat bisnis baru beserta Owner. Password tampil sekali |
| `pnpm cli user:reset-password --email …` | Mengganti password dan mengeluarkan semua sesinya |
| `pnpm db:test` | Uji fungsi stok, RLS, dan race condition di database sementara. Koneksi lewat `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD` |
| `pnpm db:docs` | Menulis ulang data dictionary setelah menambah migrasi |
| `pnpm lint` · `pnpm lint:boundaries` | ESLint · batas antar modul ([aturan modul](apps/api/src/modules/README.md)) |
| `pnpm format` | Prettier |
