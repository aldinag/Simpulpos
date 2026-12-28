# ADR-0003: Aggregator Dulu untuk Marketplace di MVP

| Atribut | Nilai |
|---|---|
| Status | Proposed |
| Tanggal | 2026-12-15 |
| Pengambil keputusan | Product Manager, System Architect |

## Konteks

Approval API partner marketplace dan food delivery bisa memakan waktu lama, sedangkan MVP harus rilis dalam 3 bulan dengan minimal 1 channel online.

## Opsi yang Dipertimbangkan

1. **Tunggu integrasi langsung:** kontrol penuh, tetapi MVP berisiko mundur.
2. **Aggregator (Jubelio/Ginee/Forstok) sebagai satu adapter:** cepat, tetapi ada biaya per toko dan latensi tambahan.
3. **Hybrid:** aggregator untuk marketplace di MVP, lalu migrasi ke integrasi langsung begitu approval didapat. Food delivery selalu langsung.

## Keputusan

**Opsi 3 (hybrid).** Aggregator diimplementasikan di balik interface `ChannelAdapter` yang sama, sehingga migrasi ke integrasi langsung tidak mengubah modul Order maupun Inventory.

> ⚠️ **Verifikasi:** cek ketersediaan API publik, webhook, harga, dan SLA aggregator yang dipilih. Jika Shopee Open Platform disetujui sebelum development dimulai, gunakan integrasi langsung.

## Konsekuensi

- **Positif:** time-to-market lebih cepat, dan risiko approval tidak memblokir MVP.
- **Negatif:** biaya langganan, latensi sinkron lebih tinggi, dan ketergantungan pada vendor.
- **Tindak lanjut:** migrasi ke integrasi langsung per channel setelah approval, dengan dry-run perbandingan stok sebelum switch-over.
