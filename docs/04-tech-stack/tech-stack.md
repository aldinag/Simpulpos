# Tech Stack

## Ringkasan

| Layer | Pilihan | Alternatif |
|---|---|---|
| Aplikasi POS | **Flutter** + **SQLite (Drift)** | React Native, Kotlin native |
| Back Office Web | **Next.js + TypeScript**, TanStack Query, shadcn/ui | Vue/Nuxt |
| Backend | **NestJS (TypeScript)**, modular monolith | Go (worker sinkron volume tinggi), Laravel |
| Database | **PostgreSQL 16+** | – |
| Cache / lock / rate limit | **Redis** | – |
| Antrean | **BullMQ** (MVP), lalu **Google Pub/Sub / Kafka** | RabbitMQ |
| Realtime | **WebSocket (Socket.IO)** + **FCM** | MQTT |
| Analitik | Read replica (MVP), lalu **BigQuery / ClickHouse** | – |
| Cloud | **GCP Jakarta (asia-southeast2)** | AWS Jakarta (ap-southeast-3) |
| Payment gateway | **Xendit / Midtrans / DOKU** | – |
| WhatsApp | **WhatsApp Business Platform** (langsung atau via BSP lokal) | – |
| Email | Amazon SES / SendGrid | – |
| Aggregator marketplace | Jubelio / Ginee / Forstok (opsional, MVP) | Integrasi langsung |
| Observability | Sentry, OpenTelemetry, Grafana + Loki | Datadog |
| CI/CD | GitHub Actions, Docker, Cloud Run / GKE | – |
| Secret | GCP Secret Manager + KMS | AWS Secrets Manager |

## Alasan Pemilihan

### Aplikasi POS: Flutter
- Satu codebase untuk Android dan Windows, dengan opsi iPad.
- Akses ke Bluetooth/USB untuk printer ESC/POS, scanner, dan laci kas lewat plugin atau platform channel.
- Performa baik di tablet Android kelas menengah ke bawah yang umum dipakai UMKM.
- Drift (SQLite) mendukung query reaktif, cocok untuk arsitektur offline-first.

### Backend: NestJS modular monolith
- Struktur modul eksplisit (`@Module`) yang cocok dengan batas domain.
- Developer TypeScript mudah dicari di Indonesia, dan tipe bisa dibagi dengan back office.
- Ekosistem lengkap untuk BullMQ, WebSocket, validasi, dan OpenAPI.
- Lihat [ADR-0001](../06-decisions/ADR-0001-modular-monolith.md).

### Database: PostgreSQL
- Transaksi ACID dan conditional update untuk reservasi stok atomik.
- `JSONB` untuk payload channel yang beragam.
- Row-Level Security untuk multi-tenancy.
- Partisi tabel untuk `stock_movements` dan `webhook_inbox` saat volume besar.

### Cloud: Region Jakarta
- Latensi rendah ke POS dan platform lokal.
- Kepatuhan lokasi data (PP 71/2019, UU PDP).

### Payment gateway
Pilih berdasarkan:
1. MDR QRIS dan kecepatan settlement ke merchant
2. Dukungan QRIS dinamis + callback yang andal
3. Dukungan e-wallet (OVO, DANA, ShopeePay, GoPay, LinkAja)
4. Kemudahan onboarding sub-merchant (jika produk dijual sebagai SaaS)

> ⚠️ **Verifikasi:** bandingkan MDR dan biaya terkini langsung dengan penyedia.

## Perangkat Keras yang Didukung (MVP)

| Perangkat | Standar | Koneksi |
|---|---|---|
| Thermal printer 58/80 mm | ESC/POS | Bluetooth, LAN (TCP 9100), USB |
| Barcode scanner | HID keyboard mode | USB, Bluetooth |
| Laci kas | Dibuka lewat printer (RJ11) | – |
| Tablet | Android 9+, RAM ≥ 3 GB | – |

Siapkan **daftar perangkat tersertifikasi** yang sudah diuji tim QA.

## Struktur Repository

Lihat [README root](../../README.md) dan [ADR-0004](../06-decisions/ADR-0004-monorepo.md).
