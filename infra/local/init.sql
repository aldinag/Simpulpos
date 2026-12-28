-- Role dan database untuk DEVELOPMENT dan CI saja. Production: dibuat lewat Terraform dengan secret sendiri.
-- Dijalankan sekali sebagai superuser.
CREATE ROLE app_migrator LOGIN CREATEDB PASSWORD 'simpul_dev';
CREATE ROLE app_rw LOGIN PASSWORD 'simpul_dev';
CREATE ROLE app_worker LOGIN BYPASSRLS PASSWORD 'simpul_dev';
CREATE DATABASE simpul OWNER app_migrator;

\connect simpul
ALTER SCHEMA public OWNER TO app_migrator;
GRANT USAGE ON SCHEMA public TO app_rw, app_worker;

-- Tabel yang dibuat migrasi berikutnya otomatis bisa dipakai API dan worker.
ALTER DEFAULT PRIVILEGES FOR ROLE app_migrator IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app_rw, app_worker;
ALTER DEFAULT PRIVILEGES FOR ROLE app_migrator IN SCHEMA public
  GRANT USAGE ON SEQUENCES TO app_rw, app_worker;
