# Risks & Mitigation

Skala: **D** = Dampak, **K** = Kemungkinan (Tinggi/Sedang/Rendah).

| # | Risiko | D | K | Mitigasi | Pemilik |
|---|---|---|---|---|---|
| R1 | Approval API food delivery lama atau ditolak | T | T | Ajukan di Fase 0. Fallback input manual cepat di POS. Prioritaskan platform yang paling cepat approve | Product / BD |
| R2 | Perubahan API platform (contoh: migrasi Tokopedia → TikTok Shop) | T | S | Pola adapter, contract test, monitoring error rate per adapter, langganan changelog partner | Engineering |
| R3 | Rate limit API saat flash sale | S | T | Coalescing update, token bucket per shop, prioritas antrean | Engineering |
| R4 | Konflik data offline (stok negatif) | S | S | Idempotency key, ledger append-only, alert stok negatif, push stok 0 ke channel | Engineering |
| R5 | Variasi hardware printer/scanner | S | T | Daftar perangkat tersertifikasi, ESC/POS generik, uji di perangkat pilot | QA |
| R6 | Webhook hilang/terlambat | T | S | Inbox + polling rekonsiliasi 2–5 menit | Engineering |
| R7 | Kebocoran token platform | T | R | Secret Manager + KMS, akses minimum, rotasi, audit | Security |
| R8 | Biaya aggregator membengkak saat skala | S | S | Migrasi bertahap ke integrasi langsung setelah approval | Product |
| R9 | Adopsi kasir rendah (UI rumit) | T | S | Uji kegunaan dengan kasir nyata, target ≤ 3 tap, pelatihan singkat | Design |
| R10 | Kepatuhan data (UU PDP) | T | R | Data minimal, region Indonesia, kebijakan retensi, consent untuk WA | Legal / Product |
| R11 | Selisih settlement sulit dijelaskan | S | T | Simpan biaya per pesanan dari data channel, drill-down per pesanan | Product |
