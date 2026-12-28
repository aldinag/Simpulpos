-- Uji 0009_auth.sql. Semua perubahan, termasuk role uji, di-rollback.
BEGIN;
CREATE ROLE auth_test_app NOLOGIN;
GRANT USAGE ON SCHEMA public TO auth_test_app;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO auth_test_app;

INSERT INTO tenants (id, name) VALUES ('10000000-0000-0000-0000-0000000000ee', 'Bisnis Lain');
INSERT INTO device_pairing_codes (tenant_id, outlet_id, code_hash, device_name, receipt_prefix, created_by, expires_at)
VALUES ('10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', '\x01', 'Tablet', 'Z',
        '50000000-0000-0000-0000-000000000001', now() + interval '10 minutes');

DO $$
BEGIN
  INSERT INTO users (tenant_id, full_name, email)
  VALUES ('10000000-0000-0000-0000-0000000000ee', 'Kembar', 'OWNER@demo.test');
  RAISE EXCEPTION 'A1 gagal: email yang sama diterima di bisnis lain';
EXCEPTION WHEN unique_violation THEN
  RAISE NOTICE 'A1 OK  satu email hanya untuk satu bisnis, tanpa membedakan huruf besar';
END;
$$;

SET LOCAL ROLE auth_test_app;
DO $$
BEGIN
  PERFORM * FROM auth_find_login('owner@demo.test');
  RAISE EXCEPTION 'A2 gagal: role tanpa izin bisa mencari user';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'A2 OK  fungsi pencarian tertutup untuk role lain';
END;
$$;
RESET ROLE;

GRANT EXECUTE ON FUNCTION auth_find_login(citext), auth_find_pairing_tenant(bytea) TO auth_test_app;
SET LOCAL ROLE auth_test_app;
DO $$
DECLARE r jsonb; n int;
BEGIN
  PERFORM set_config('app.tenant_id', '', true);

  SELECT to_jsonb(f) INTO r FROM auth_find_login('Owner@Demo.test') f;
  IF r IS DISTINCT FROM jsonb_build_object(
       'tenant_id', '10000000-0000-0000-0000-000000000001',
       'user_id',   '50000000-0000-0000-0000-000000000001') THEN
    RAISE EXCEPTION 'A3 gagal: hasil auth_find_login = %', r;
  END IF;
  IF auth_find_pairing_tenant('\x01') IS DISTINCT FROM '10000000-0000-0000-0000-000000000001'::uuid
     OR auth_find_pairing_tenant('\x02') IS NOT NULL THEN
    RAISE EXCEPTION 'A3 gagal: auth_find_pairing_tenant';
  END IF;
  RAISE NOTICE 'A3 OK  pencarian hanya mengembalikan ID';

  SELECT (SELECT count(*) FROM users) + (SELECT count(*) FROM device_pairing_codes) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'A4 gagal: % baris terlihat tanpa tenant', n; END IF;
  PERFORM set_config('app.tenant_id', '10000000-0000-0000-0000-0000000000ee', true);
  SELECT count(*) INTO n FROM device_pairing_codes;
  IF n <> 0 THEN RAISE EXCEPTION 'A4 gagal: kode pairing bisnis lain terlihat'; END IF;
  RAISE NOTICE 'A4 OK  tabel tetap terlindungi RLS';
END;
$$;
ROLLBACK;
