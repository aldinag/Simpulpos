#!/usr/bin/env bash
# Migrasi + seed + semua uji SQL di database sementara, lalu database itu dihapus.
# Butuh user yang boleh CREATEDB dan CREATEROLE (uji RLS membuat role sementara).
# Koneksi memakai variabel standar libpq (PGHOST, PGPORT, PGUSER, PGPASSWORD).
set -euo pipefail
cd "$(dirname "$0")/.."

db="simpul_test_$$"
tmp=$(mktemp -d)
run() { psql -X -q -d "$db" -v ON_ERROR_STOP=1 "$@"; }

createdb "$db"
trap 'dropdb --force --if-exists "$db"; rm -rf "$tmp"' EXIT

for f in migrations/*.sql seeds/*.sql; do run -f "$f" >/dev/null; done
run -f tests/0001_stock_and_rls_test.sql
run -f tests/0003_auth_test.sql

# Dua sesi berebut stok yang sama: tepat satu harus ditolak.
run -At -v no=RACE-A -f tests/0002_concurrent_reservation.sql >"$tmp/a" & a=$!
sleep 0.5
run -At -v no=RACE-B -f tests/0002_concurrent_reservation.sql >"$tmp/b" & b=$!
wait $a
wait $b
rejected=$(cat "$tmp/a" "$tmp/b" | grep -c DITOLAK || true)
if [ "$rejected" -ne 1 ]; then
  echo "GAGAL: uji race, $rejected sesi ditolak (seharusnya 1)" >&2
  cat "$tmp/a" "$tmp/b" >&2
  exit 1
fi
echo "Uji race OK"
