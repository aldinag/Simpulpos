#!/usr/bin/env python3
"""
Generate docs/02-database/data-dictionary.md dari skema PostgreSQL yang sudah dimigrasi.

Sumber data:
  - Katalog PostgreSQL (tipe, null, default, constraint, index, RLS, fungsi, view)
  - Komentar inline `-- ...` di database/migrations/*.sql (kolom "Keterangan")
  - Deskripsi tabel/fungsi di dict DOMAINS / FUNCTION_DOCS di bawah

Pemakaian (bisa dijalankan dari folder mana pun; path dihitung dari lokasi script):
  # disarankan: database sementara dibuat dari migrasi lalu dihapus lagi
  python3 database/tools/gen_data_dictionary.py --fresh

  # atau pakai database yang sudah berisi migrasi 0001..000N
  python3 database/tools/gen_data_dictionary.py --db pos

  # koneksi khusus: argumen psql setelah '--'
  python3 database/tools/gen_data_dictionary.py --fresh -- -h localhost -p 5432 -U postgres

Script gagal (exit 1) jika ada tabel di database yang belum dipetakan ke domain,
sehingga dokumen tidak bisa diam-diam tertinggal dari skema.
"""
import argparse
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
MIGRATIONS = ROOT / "database" / "migrations"
OUTPUT = ROOT / "docs" / "02-database" / "data-dictionary.md"

# ---------------------------------------------------------------------------
# Domain & deskripsi tabel (urutan = urutan tampil)
# ---------------------------------------------------------------------------
DOMAINS = [
    ("Organisasi & Akses", [
        ("tenants", "Pelanggan SaaS (satu bisnis). Akar dari semua data; zona waktu & mata uang laporan."),
        ("outlets", "Cabang/toko fisik beserta pengaturan pajak (PB1/PPN), service charge, dan teks struk."),
        ("locations", "Lokasi stok di dalam outlet (toko, gudang, dapur, transit). `is_sellable` menentukan apakah stoknya dihitung untuk channel."),
        ("users", "Pengguna: login back office (email + password) dan login kasir (PIN)."),
        ("roles", "Peran per tenant dengan daftar permission (contoh `order.void`, `stock.adjust`)."),
        ("user_roles", "Penugasan peran ke user, opsional dibatasi per outlet (`outlet_id` NULL = semua outlet)."),
        ("devices", "Perangkat POS terdaftar: token push, prefiks & nomor urut struk, cursor sinkron offline."),
        ("auth_sessions", "Sesi login back office (dengan refresh token) dan kasir (terikat perangkat). Token hanya disimpan sebagai hash."),
        ("device_pairing_codes", "Kode sekali pakai untuk menghubungkan tablet kasir ke outlet."),
        ("audit_logs", "Jejak perubahan sensitif (harga, stok manual, void, pengaturan). Append-only."),
    ]),
    ("Katalog", [
        ("categories", "Kategori produk hierarkis (`parent_id`)."),
        ("products", "Induk produk. Varian, opsi, dan grup modifier menggantung di sini."),
        ("product_options", "Dimensi varian per produk, contoh Ukuran, Warna, Rasa."),
        ("product_option_values", "Nilai dari satu opsi, contoh S/M/L."),
        ("product_variants", "**Pusat model data.** SKU/unit terkecil: barang jadi, bahan baku, menu, bundle, atau jasa. Menyimpan harga dasar dan HPP rata-rata bergerak."),
        ("variant_option_values", "Kombinasi nilai opsi yang membentuk satu varian (Hitam + L)."),
        ("variant_outlet_prices", "Override harga & ketersediaan per outlet. Jika tidak ada baris, pakai `base_price`."),
        ("uom_conversions", "Konversi satuan beli/resep ke satuan stok (`qty_stok = qty × factor`)."),
        ("bundle_components", "Komposisi produk paket. Stok bundle dihitung dari komponen (lihat `sellable_qty`)."),
        ("recipe_lines", "Resep menu F&B → bahan baku, qty dalam satuan stok bahan, plus susut (`waste_pct`)."),
        ("modifier_groups", "Grup pilihan tambahan (topping, level gula) dengan aturan min/max pilih."),
        ("modifiers", "Pilihan dalam grup modifier beserta selisih harga."),
        ("product_modifier_groups", "Grup modifier yang berlaku untuk suatu produk."),
        ("modifier_recipe_lines", "Efek modifier ke bahan baku. Qty negatif = mengurangi (contoh *less sugar*)."),
    ]),
    ("Inventaris", [
        ("stock_levels", "Snapshot cepat stok per lokasi × varian. `available = on_hand − reserved`. `version` naik setiap perubahan untuk sinkron channel."),
        ("stock_movements", "**Ledger stok append-only** dan sumber kebenaran. Partisi RANGE bulanan pada `created_at` (buat partisi lewat `create_stock_movement_partition`)."),
        ("stock_reservations", "Stok yang ditahan untuk pesanan online yang belum dikirim. Diselesaikan oleh `consume_reservation` / `release_reservation`."),
        ("stock_opnames", "Sesi stok opname per lokasi (draft → counting → review → posted)."),
        ("stock_opname_lines", "Hasil hitung per varian. `variance` dihitung otomatis (generated column)."),
        ("stock_transfers", "Transfer stok antar lokasi/cabang (draft → in_transit → received)."),
        ("stock_transfer_lines", "Item transfer: qty dikirim vs qty diterima."),
    ]),
    ("Pembelian", [
        ("suppliers", "Data pemasok."),
        ("purchase_orders", "Pesanan pembelian ke pemasok (Fase 3)."),
        ("purchase_order_lines", "Item PO beserta qty yang sudah diterima."),
        ("goods_receipts", "Penerimaan barang (dengan atau tanpa PO). Saat diposting menambah stok & memperbarui HPP."),
        ("goods_receipt_lines", "Item penerimaan. `qty_stock_uom` & `unit_cost` sudah dalam satuan stok."),
    ]),
    ("Kasir & Penjualan", [
        ("cashier_shifts", "Shift kasir per perangkat. Maksimal 1 shift `open` per perangkat. `variance` = kas dihitung − kas seharusnya."),
        ("cash_movements", "Kas masuk/keluar selama shift (beli es batu, setor ke owner)."),
        ("customers", "Data pelanggan minimal (nama, no. HP untuk struk WA) dengan flag consent marketing (UU PDP)."),
        ("sales_orders", "**Satu tabel untuk pesanan semua channel** (POS, marketplace, food delivery). Memuat kunci idempotensi, total, komponen biaya platform, dan payload mentah."),
        ("order_items", "Baris pesanan. Menyimpan snapshot harga & HPP saat terjual. Item channel yang belum dipetakan ditandai `is_unmapped`."),
        ("order_item_modifiers", "Modifier yang dipilih per item pesanan (snapshot nama & harga)."),
        ("bill_splits", "Pembagian tagihan (per item, rata, atau per nominal)."),
        ("bill_split_items", "Item pesanan yang masuk ke suatu bill split."),
        ("payments", "Pembayaran per pesanan/split: tunai, QRIS dinamis/statis, EDC, e-wallet, transfer, atau dibayar platform."),
        ("refunds", "Refund/void yang disetujui supervisor, opsional mengembalikan stok."),
        ("refund_lines", "Item & nominal yang direfund."),
        ("shipments", "Pengiriman pesanan marketplace: kurir, resi, label, status."),
    ]),
    ("Channel", [
        ("channel_accounts", "Satu akun toko di satu channel, terikat ke satu outlet. Setiap outlet punya tepat satu akun `pos`. Menyimpan markup, pembulatan harga, buffer default, dan lokasi sumber stok."),
        ("channel_listings", "Pemetaan varian internal ↔ item/model di channel. `variant_id` NULL = belum terpetakan. Menyimpan nilai terakhir yang di-push dan versinya."),
    ]),
    ("Integrasi & Sistem", [
        ("webhook_inbox", "Payload webhook mentah dari platform. Dedupe per `(channel, dedupe_key)` dan bisa di-replay. Tanpa RLS (diproses worker lintas tenant)."),
        ("outbox_events", "Transactional outbox: event ditulis dalam transaksi yang sama dengan perubahan data, lalu dipublikasikan ke antrean. Tanpa RLS."),
        ("sync_jobs", "Jejak setiap push/pull ke channel beserta request/response, retry, dan status DLQ (`dead`). Tanpa RLS."),
        ("notifications", "Notifikasi in-app/push/WA/email: stok menipis, error sinkron, selisih kas, token kedaluwarsa."),
        ("receipt_deliveries", "Pengiriman struk digital via WhatsApp/Email dengan token link publik."),
    ]),
    ("Keuangan", [
        ("settlements", "Pencairan dana dari platform per periode: bruto, komisi, biaya, payout bersih, dan dana yang diterima bank."),
        ("settlement_lines", "Rincian settlement per pesanan/biaya. `difference` = net aktual − net yang diharapkan."),
    ]),
]

FUNCTION_DOCS = {
    "set_updated_at": "Trigger: mengisi `updated_at = now()` pada setiap UPDATE.",
    "current_tenant_id": "Tenant aktif dari setting sesi `app.tenant_id`. Dipakai sebagai default `tenant_id` dan oleh policy RLS.",
    "auth_find_login": "Mencari tenant dan user dari email sebelum tenant diketahui. `SECURITY DEFINER`, hanya mengembalikan ID, hanya untuk `app_rw`.",
    "auth_find_pairing_tenant": "Mencari tenant dari hash kode pairing. `SECURITY DEFINER`, hanya untuk `app_rw`.",
    "create_stock_movement_partition": "Membuat partisi bulanan `stock_movements_YYYYMM`. Jalankan terjadwal sebelum bulan baru.",
    "record_stock_movement": "**Satu-satunya pintu untuk mengubah `on_hand`.** Mengunci varian, memperbarui HPP rata-rata untuk pemasukan berbiaya, menulis ledger (dengan saldo berjalan) dan outbox `stock.changed`. Mengembalikan `on_hand` setelah pergerakan.",
    "reserve_stock": "Reservasi atomik lewat conditional UPDATE `on_hand − reserved ≥ qty`. Mengembalikan id reservasi, atau NULL jika stok tidak cukup.",
    "consume_reservation": "Pesanan dikirim/diambil: reservasi → `consumed`, potong `reserved` & `on_hand`, catat ledger `sale`. Idempoten (false jika sudah diproses).",
    "release_reservation": "Pesanan batal/kedaluwarsa: reservasi → `released`, kembalikan `reserved`. Idempoten.",
    "release_expired_reservations": "Job berkala: melepas reservasi yang lewat `expires_at` (`FOR UPDATE SKIP LOCKED`). Mengembalikan jumlah yang dilepas.",
    "sellable_qty": "Qty yang bisa dijual untuk varian di satu lokasi: stok biasa, min komponen untuk bundle, min bahan ÷ resep untuk menu. NULL = tidak dilacak (tak terbatas).",
    "consume_recipe": "Memotong bahan baku untuk satu `order_item` menu, termasuk efek modifier. Mengembalikan jumlah bahan yang dipotong.",
}

VIEW_DOCS = {
    "v_stock_available": "Stok tersedia per lokasi × varian beserta flag stok menipis, stok negatif, dan nilai persediaan.",
    "v_channel_listing_targets": "Qty & harga yang **seharusnya** dipublikasikan ke tiap listing aktif (sellable − buffer, harga × markup dengan pembulatan), dibandingkan dengan nilai terakhir yang di-push. Dipakai sync worker & rekonsiliasi.",
}

# ---------------------------------------------------------------------------
# Query katalog (satu JSON per query)
# ---------------------------------------------------------------------------
Q_TABLES = r"""
SELECT json_agg(t ORDER BY t.name) FROM (
  SELECT c.relname AS name, c.relkind = 'p' AS partitioned, c.relrowsecurity AS rls,
         EXISTS (SELECT 1 FROM pg_trigger tg WHERE tg.tgrelid = c.oid
                 AND NOT tg.tgisinternal AND tg.tgname LIKE 'trg_%_updated') AS has_updated_trigger,
         (SELECT json_agg(json_build_object(
             'name', a.attname,
             'type', format_type(a.atttypid, a.atttypmod),
             'notnull', a.attnotnull,
             'default', CASE WHEN a.attgenerated = '' THEN pg_get_expr(d.adbin, d.adrelid) END,
             'generated', CASE WHEN a.attgenerated = 's' THEN pg_get_expr(d.adbin, d.adrelid) END,
             'fk', (SELECT rc.relname || '.' || ra.attname
                    FROM pg_constraint fk
                    JOIN pg_class rc ON rc.oid = fk.confrelid
                    JOIN pg_attribute ra ON ra.attrelid = fk.confrelid AND ra.attnum = fk.confkey[1]
                    WHERE fk.conrelid = c.oid AND fk.contype = 'f'
                      AND array_length(fk.conkey, 1) = 1 AND fk.conkey[1] = a.attnum
                    LIMIT 1)
           ) ORDER BY a.attnum)
          FROM pg_attribute a
          LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
          WHERE a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped) AS columns,
         (SELECT json_agg(json_build_object('type', co.contype, 'def', pg_get_constraintdef(co.oid))
                          ORDER BY co.contype, co.conname)
          FROM pg_constraint co
          WHERE co.conrelid = c.oid
            AND (co.contype IN ('p', 'u', 'c', 'x')
                 OR (co.contype = 'f' AND array_length(co.conkey, 1) > 1))) AS constraints,
         (SELECT json_agg(pg_get_indexdef(i.indexrelid) ORDER BY ic.relname)
          FROM pg_index i JOIN pg_class ic ON ic.oid = i.indexrelid
          WHERE i.indrelid = c.oid
            AND NOT EXISTS (SELECT 1 FROM pg_constraint co WHERE co.conindid = i.indexrelid)) AS indexes
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p') AND NOT c.relispartition
) t
"""

Q_FUNCTIONS = r"""
SELECT json_agg(f ORDER BY f.name) FROM (
  SELECT p.proname AS name, pg_get_function_arguments(p.oid) AS args,
         pg_get_function_result(p.oid) AS result
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND NOT EXISTS (SELECT 1 FROM pg_depend dep WHERE dep.objid = p.oid AND dep.deptype = 'e')
) f
"""

Q_VIEWS = r"""
SELECT json_agg(v ORDER BY v.name) FROM (
  SELECT c.relname AS name,
         (SELECT json_agg(json_build_object('name', a.attname, 'type', format_type(a.atttypid, a.atttypmod))
                          ORDER BY a.attnum)
          FROM pg_attribute a WHERE a.attrelid = c.oid AND a.attnum > 0) AS columns
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relkind = 'v'
) v
"""


def run_query(psql, db, extra, sql):
    out = subprocess.run([psql, "-d", db, "-X", "-At", "-v", "ON_ERROR_STOP=1", *extra, "-c", sql],
                         check=True, capture_output=True, text=True).stdout.strip()
    return json.loads(out) if out else []


# ---------------------------------------------------------------------------
# Komentar inline dari file migrasi
# ---------------------------------------------------------------------------
def parse_sql_sources():
    """-> (table -> migration file, (table, column) -> comment, (table, column, value) -> comment)"""
    table_file, comments, enum_notes = {}, {}, {}
    create_re = re.compile(r"^CREATE TABLE (\w+)\s*\(", re.M)
    col_start_re = re.compile(r"^\s*([a-z_][a-z0-9_]*)\s+[a-z]")
    col_comment_re = re.compile(r"^\s*([a-z_][a-z0-9_]*)\s+[a-z].*?--\s*(.+?)\s*$")
    enum_line_re = re.compile(r"^\s*'([^']+)',?\s*(?:\)\)\s*,?\s*)?--\s*(.+?)\s*$")
    for path in sorted(MIGRATIONS.glob("*.sql")):
        text = path.read_text()
        for m in create_re.finditer(text):
            table = m.group(1)
            table_file[table] = path.name
            # isi blok sampai ')' di awal baris (akhir CREATE TABLE)
            end = re.search(r"^\)", text[m.end():], re.M)
            block = text[m.end(): m.end() + (end.start() if end else 0)]
            current = None
            for line in block.splitlines():
                cs = col_start_re.match(line)
                if cs and cs.group(1).upper() not in ("CHECK", "UNIQUE", "PRIMARY", "FOREIGN"):
                    current = cs.group(1)
                cm = col_comment_re.match(line)
                if cm and cm.group(1) == current:
                    comments[(table, current)] = cm.group(2)
                    continue
                em = enum_line_re.match(line)
                if em and current:
                    enum_notes[(table, current, em.group(1))] = em.group(2)
    return table_file, comments, enum_notes


# CHECK (col = ANY (ARRAY['a'::text, 'b'::text]))  ->  ('col', ['a', 'b'])
ENUM_CHECK_RE = re.compile(r"^CHECK \(\(?\(?(\w+) = ANY \(ARRAY\[(.*)\]\)\)?\)?\)$")


def parse_enum_check(defn):
    m = ENUM_CHECK_RE.match(defn)
    if not m:
        return None
    values = re.findall(r"'([^']*)'", m.group(2))
    return (m.group(1), values) if values else None


def tidy_expr(s):
    s = re.sub(r"\((-?\d+(?:\.\d+)?)\)::numeric", r"\1", s)
    s = re.sub(r"'([^']*)'::(text|bpchar|uuid|jsonb|text\[\])", r"'\1'", s)
    s = re.sub(r"::(text|numeric|integer|bigint|date|timestamp with time zone)\b", "", s)
    # (col = ANY (ARRAY['a', 'b']))  ->  col IN ('a', 'b')
    s = re.sub(r"\((\w+) = ANY \(ARRAY\[([^\]]*)\]\)\)", r"\1 IN (\2)", s)
    # buang satu lapis kurung ganda di CHECK ((...))
    s = re.sub(r"^CHECK \(\((.*)\)\)$", r"CHECK (\1)", s)
    return s


# ---------------------------------------------------------------------------
# Format Markdown
# ---------------------------------------------------------------------------
def esc(s):
    return (s or "").replace("|", "\\|").replace("\n", " ")


def short_default(d):
    if d is None:
        return ""
    d = re.sub(r"'([^']*)'::(text|bpchar|character)\b", r"'\1'", d)
    d = d.replace("'{}'::text[]", "'{}'").replace("'{in_app}'::text[]", "'{in_app}'")
    d = d.replace("'{}'::jsonb", "'{}'")
    return d


def short_index(defn):
    # "CREATE [UNIQUE] INDEX name ON public.tbl USING btree (cols) WHERE ..." -> "[UNIQUE] (cols) WHERE ..."
    m = re.match(r"CREATE (UNIQUE )?INDEX (\w+) ON (?:ONLY )?\S+ USING (\w+) (.*)", defn)
    if not m:
        return defn
    unique, name, method, rest = m.groups()
    method = "" if method == "btree" else f"{method} "
    return f"`{name}`: {'UNIQUE ' if unique else ''}{method}`{tidy_expr(rest)}`"


def short_type(t):
    return (t.replace("timestamp with time zone", "timestamptz")
             .replace("character varying", "varchar"))


CONSTRAINT_LABEL = {"p": "PK", "u": "UNIQUE", "c": "CHECK", "x": "EXCLUDE", "f": "FK"}


def render(tables, functions, views, table_file, comments, enum_notes):
    by_name = {t["name"]: t for t in tables}
    mapped = [name for _, items in DOMAINS for name, _ in items]
    missing = sorted(set(by_name) - set(mapped))
    stale = sorted(set(mapped) - set(by_name))
    if missing or stale:
        sys.exit(f"Domain mapping tidak sinkron. Belum dipetakan: {missing}; tidak ada di DB: {stale}")

    L = []
    w = L.append
    w("# Data Dictionary")
    w("")
    w("> **Dokumen ini dibuat otomatis** dari skema PostgreSQL hasil `database/migrations/` oleh "
      "[`database/tools/gen_data_dictionary.py`](../../database/tools/gen_data_dictionary.py). "
      "Jangan edit manual: ubah migrasi (atau deskripsi di script), lalu jalankan ulang generator.")
    w("")
    w(f"Ringkasan: **{len(tables)} tabel**, **{len(views)} view**, **{len(functions)} fungsi**. "
      "Relasi tingkat tinggi: [erd.md](erd.md). Panduan menjalankan skema: [database/README.md](../../database/README.md).")
    w("")
    w("## Konvensi")
    w("")
    w("| Hal | Konvensi |")
    w("|---|---|")
    w("| Primary key | `uuid` dengan default `gen_random_uuid()`. Tabel log volume tinggi memakai `bigint` identity |")
    w("| Uang | `numeric(14,2)` (Rupiah). HPP `numeric(14,4)` |")
    w("| Qty | `numeric(14,3)`, mendukung gram/ml |")
    w("| Enum | `text` + `CHECK`. Nilai yang diizinkan tercantum di kolom Keterangan (\"Nilai: ...\") |")
    w("| Waktu | `timestamptz` |")
    w("| Tenant | Kolom `tenant_id` default `current_tenant_id()`. Kolom ini tidak diulang penjelasannya per tabel |")
    w("| `created_at` / `updated_at` | Default `now()`. `updated_at` diisi trigger `set_updated_at` jika tabel ditandai *auto updated_at* |")
    w("| Soft delete | `archived_at` untuk master data. Data transaksi tidak pernah dihapus |")
    w("| RLS | ✅ = Row-Level Security aktif (isolasi per tenant) |")
    w("")
    w("Legenda kolom tabel: **Null** ✓ = boleh NULL. **→** = foreign key ke tabel.kolom.")
    w("")
    w("## Daftar Isi")
    w("")
    for domain, items in DOMAINS:
        links = ", ".join(f"[`{n}`](#{n})" for n, _ in items)
        w(f"- **{domain}** ({len(items)}): {links}")
    w(f"- **[Fungsi](#fungsi)** · **[View](#view)**")
    w("")

    for domain, items in DOMAINS:
        w("---")
        w("")
        w(f"## {domain}")
        w("")
        for name, desc in items:
            t = by_name[name]
            w(f"### {name}")
            w("")
            w(desc)
            w("")
            meta = [f"Migrasi: `{table_file.get(name, '?')}`",
                    "RLS: ✅" if t["rls"] else "RLS: ❌ (tabel sistem)"]
            if t["partitioned"]:
                meta.append("Partisi: RANGE (`created_at`)")
            if t["has_updated_trigger"]:
                meta.append("auto updated_at")
            w(" · ".join(meta))
            w("")
            # enum CHECK dipindah ke kolom Keterangan
            enums, cons = {}, []
            for co in t["constraints"] or []:
                parsed = parse_enum_check(co["def"]) if co["type"] == "c" else None
                if parsed:
                    enums[parsed[0]] = parsed[1]
                else:
                    cons.append(co)

            w("| Kolom | Tipe | Null | Default | Keterangan |")
            w("|---|---|---|---|---|")
            for c in t["columns"]:
                notes = []
                if c["fk"]:
                    notes.append(f"→ `{c['fk']}`")
                if c["generated"]:
                    notes.append(f"Generated: `{esc(tidy_expr(c['generated']))}`")
                cm = comments.get((name, c["name"]))
                if cm:
                    notes.append(esc(cm))
                if c["name"] in enums:
                    vals = []
                    for v in enums[c["name"]]:
                        note = enum_notes.get((name, c["name"], v))
                        vals.append(f"`{v}`" + (f" ({esc(note)})" if note else ""))
                    notes.append("Nilai: " + ", ".join(vals))
                default = short_default(c["default"])
                w(f"| `{c['name']}` | {esc(short_type(c['type']))} | {'' if c['notnull'] else '✓'} | "
                  f"{('`' + esc(default) + '`') if default else ''} | {'. '.join(notes)} |")
            w("")
            idx = t["indexes"] or []
            if cons or idx:
                w("**Constraint & index**")
                w("")
                for co in cons:
                    w(f"- {CONSTRAINT_LABEL.get(co['type'], co['type'])}: `{esc(tidy_expr(co['def']))}`")
                for i in idx:
                    w(f"- INDEX {short_index(i)}")
                w("")

    w("---")
    w("")
    w("## Fungsi")
    w("")
    w("Didefinisikan di `0001_foundation.sql`, `0003_inventory.sql`, dan `0007_stock_functions.sql`.")
    w("")
    w("| Fungsi | Argumen | Mengembalikan | Keterangan |")
    w("|---|---|---|---|")
    for f in functions:
        w(f"| `{f['name']}` | `{esc(f['args'])}` | `{esc(f['result'])}` | {esc(FUNCTION_DOCS.get(f['name'], ''))} |")
    w("")
    w("## View")
    w("")
    for v in views:
        w(f"### {v['name']}")
        w("")
        w(VIEW_DOCS.get(v["name"], ""))
        w("")
        w("| Kolom | Tipe |")
        w("|---|---|")
        for c in v["columns"]:
            w(f"| `{c['name']}` | {esc(short_type(c['type']))} |")
        w("")
    return "\n".join(L).rstrip() + "\n"


def build_fresh_db(psql, extra):
    """Buat database sementara dan jalankan semua migrasi. Mengembalikan nama database."""
    name = f"dd_tmp_{os.getpid()}"
    run_sql(psql, "postgres", extra, f'CREATE DATABASE "{name}"')
    try:
        for path in sorted(MIGRATIONS.glob("*.sql")):
            subprocess.run([psql, "-d", name, "-X", "-q", "-v", "ON_ERROR_STOP=1", *extra, "-f", str(path)],
                           check=True, capture_output=True, text=True)
    except subprocess.CalledProcessError as e:
        drop_db(psql, extra, name)
        sys.exit(f"Migrasi gagal di {path.name}:\n{e.stderr.strip()}")
    return name


def run_sql(psql, db, extra, sql):
    subprocess.run([psql, "-d", db, "-X", "-q", "-v", "ON_ERROR_STOP=1", *extra, "-c", sql],
                   check=True, capture_output=True, text=True)


def drop_db(psql, extra, name):
    run_sql(psql, "postgres", extra, f'DROP DATABASE IF EXISTS "{name}"')


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    src = ap.add_mutually_exclusive_group(required=True)
    src.add_argument("--fresh", action="store_true",
                     help="buat database sementara, jalankan semua migrasi, lalu hapus lagi (disarankan)")
    src.add_argument("--db", help="nama database yang sudah dimigrasi")
    ap.add_argument("--psql", default="psql", help="path ke psql")
    ap.add_argument("--out", default=str(OUTPUT))
    ap.add_argument("extra", nargs="*", help="argumen tambahan psql setelah '--' (host, port, user)")
    a = ap.parse_args()

    if shutil.which(a.psql) is None:
        sys.exit(f"psql tidak ditemukan: {a.psql}. Pasang PostgreSQL atau beri --psql /path/ke/psql")

    db = build_fresh_db(a.psql, a.extra) if a.fresh else a.db
    try:
        tables = run_query(a.psql, db, a.extra, Q_TABLES)
        functions = run_query(a.psql, db, a.extra, Q_FUNCTIONS)
        views = run_query(a.psql, db, a.extra, Q_VIEWS)
    except subprocess.CalledProcessError as e:
        sys.exit(f"Gagal membaca database '{db}':\n{e.stderr.strip()}")
    finally:
        if a.fresh:
            drop_db(a.psql, a.extra, db)
    if not tables:
        sys.exit(f"Database '{db}' tidak berisi tabel. Jalankan migrasi dulu, atau pakai --fresh.")

    table_file, comments, enum_notes = parse_sql_sources()
    md = render(tables, functions, views, table_file, comments, enum_notes)
    pathlib.Path(a.out).write_text(md)
    try:
        shown = pathlib.Path(a.out).resolve().relative_to(ROOT)
    except ValueError:
        shown = a.out
    print(f"Ditulis: {shown} ({len(tables)} tabel, {len(views)} view, {len(functions)} fungsi)")


if __name__ == "__main__":
    main()
