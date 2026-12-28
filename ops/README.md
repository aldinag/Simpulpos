# Operasional Tim Agent

Rencana harian berbasis Claude Code: satu **Orchestrator** (Technical Project Lead) membagikan konteks ke tiga **agent spesialis**, lalu menggabungkan hasilnya menjadi laporan untuk Owner. Tidak ada perubahan kode, database, atau desain final sebelum Owner membalas `APPROVE`.

## Dua cara kerja

| Cara | Perintah | Persetujuan Owner |
|---|---|---|
| **Sprint otonom** | `/sprint` | Mandat sekali. Agent menulis kode sampai merge ke `dev` jika CI dan QA lolos. Lihat [aturannya](../.claude/skills/sprint/SKILL.md) dan [backlog](sprints/backlog.md) |
| **Rencana harian** | `/daily-standup` | `APPROVE` setiap hari. Dijelaskan di bawah |

`master`, rilis, biaya, akun, dan kredensial asli selalu butuh Owner di kedua cara.

## Komponen

| Peran | File | Akses |
|---|---|---|
| Orchestrator / Tech Lead | `.claude/skills/daily-standup/SKILL.md` | Menulis hanya ke `ops/daily/` sebelum approval |
| Backend / Architect | `.claude/agents/backend-engineer.md` | Read-only (Read, Grep, Glob) |
| Frontend / UI-UX | `.claude/agents/frontend-uiux-engineer.md` | Read-only |
| QA & Integration | `.claude/agents/qa-integration-specialist.md` | Read-only |

Agent spesialis **secara teknis tidak bisa** menulis file karena tool mereka dibatasi. Ini menjadi lapisan pengaman kedua selain aturan di prompt.

## Alur

```mermaid
flowchart TD
  C[ops/daily/context/YYYY-MM-DD.md<br/>status kemarin + backlog] --> O[Orchestrator<br/>/daily-standup]
  O -->|paralel| BE[backend-engineer]
  O -->|paralel| FE[frontend-uiux-engineer]
  BE --> QA[qa-integration-specialist<br/>meninjau rencana BE & FE]
  FE --> QA
  QA --> R[Laporan ringkas + detail<br/>ops/daily/reports/]
  R --> OW{Owner}
  OW -- APPROVE --> X[Eksekusi task yang disetujui<br/>+ catat di approvals.md]
  OW -- Revisi --> O
```

QA berjalan setelah Backend & Frontend karena tugasnya meninjau rencana keduanya. Backend & Frontend sendiri berjalan paralel.

## Cara Pakai

1. Salin `ops/daily/context/_template.md` ke `ops/daily/context/<YYYY-MM-DD>.md`, lalu isi status kemarin dan backlog (lihat `_example.md`).
2. Di Claude Code, buka sesi di folder root repo `simpul-platform/` lalu ketik:
   ```
   /daily-standup
   ```
3. Baca laporan (juga tersimpan di `ops/daily/reports/<tanggal>.md`).
4. Balas **APPROVE**, **APPROVE kecuali BE-03**, atau tuliskan revisi.

## Struktur

```
ops/
├── README.md
└── daily/
    ├── approvals.md            ← log keputusan Owner
    ├── context/
    │   ├── _template.md
    │   ├── _example.md
    │   └── YYYY-MM-DD.md       ← input harian
    └── reports/
        ├── _template.md
        ├── YYYY-MM-DD.md       ← laporan ringkas untuk Owner
        └── YYYY-MM-DD-detail.md← output lengkap ketiga agent
```
