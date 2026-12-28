# Modul backend

Satu folder per domain: `auth`, `catalog`, `inventory`, `order`, `payment`, `shift`, `reporting`, `channel`.
Buat foldernya saat fitur pertamanya dikerjakan.

- Yang boleh dipakai modul lain diekspor dari `index.ts`. Impor ke file dalamnya digagalkan oleh `pnpm lint:boundaries`.
- Modul tidak menulis tabel milik modul lain ([ADR-0001](../../../../docs/06-decisions/ADR-0001-modular-monolith.md)).
- Stok hanya berubah lewat fungsi SQL di [database/README.md](../../../../database/README.md).
- Interface adapter channel ada di [adapter-design.md](../../../../docs/08-integrations/adapter-design.md).
