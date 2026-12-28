-- =============================================================================
-- 0002_catalog.sql
-- Produk, varian, opsi varian, bundle, resep, modifier, konversi satuan.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- categories (hierarkis)
-- -----------------------------------------------------------------------------
CREATE TABLE categories (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id   uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  parent_id   uuid        REFERENCES categories(id),
  name        text        NOT NULL,
  sort_order  int         NOT NULL DEFAULT 0,
  archived_at timestamptz,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_categories_tenant ON categories (tenant_id, parent_id);
CREATE TRIGGER trg_categories_updated BEFORE UPDATE ON categories
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- products
-- -----------------------------------------------------------------------------
CREATE TABLE products (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid        NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  category_id   uuid        REFERENCES categories(id),
  name          text        NOT NULL,
  description   text,
  image_url     text,
  product_type  text        NOT NULL DEFAULT 'goods'
                CHECK (product_type IN ('goods', 'ingredient', 'menu', 'bundle', 'service')),
  has_variants  boolean     NOT NULL DEFAULT false,
  is_sellable   boolean     NOT NULL DEFAULT true,   -- bahan baku: false
  archived_at   timestamptz,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_products_tenant ON products (tenant_id, category_id) WHERE archived_at IS NULL;
CREATE INDEX idx_products_name_fts ON products USING gin (to_tsvector('simple', name));
CREATE TRIGGER trg_products_updated BEFORE UPDATE ON products
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- opsi varian: product_options → product_option_values
-- contoh: Ukuran {S, M, L}, Warna {Hitam, Putih}
-- -----------------------------------------------------------------------------
CREATE TABLE product_options (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id   uuid NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  product_id  uuid NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  name        text NOT NULL,
  position    smallint NOT NULL DEFAULT 1,
  UNIQUE (product_id, name)
);

CREATE TABLE product_option_values (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id   uuid NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  option_id   uuid NOT NULL REFERENCES product_options(id) ON DELETE CASCADE,
  value       text NOT NULL,
  position    smallint NOT NULL DEFAULT 1,
  UNIQUE (option_id, value)
);

-- -----------------------------------------------------------------------------
-- product_variants (unit stok terkecil / SKU)
-- -----------------------------------------------------------------------------
CREATE TABLE product_variants (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id       uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  product_id      uuid          NOT NULL REFERENCES products(id),
  sku             text          NOT NULL,
  barcode         text,
  name            text,                         -- override nama tampil, contoh "Kaos Hitam - L"
  item_type       text          NOT NULL
                  CHECK (item_type IN ('goods', 'ingredient', 'menu', 'bundle', 'service')),
  uom             text          NOT NULL DEFAULT 'pcs',   -- satuan stok
  base_price      numeric(14,2) NOT NULL DEFAULT 0 CHECK (base_price >= 0),
  avg_cost        numeric(14,4) NOT NULL DEFAULT 0 CHECK (avg_cost >= 0),  -- HPP rata-rata bergerak
  track_stock     boolean       NOT NULL DEFAULT true,
  weight_gram     int,                          -- untuk ongkir marketplace
  image_url       text,
  archived_at     timestamptz,
  created_at      timestamptz   NOT NULL DEFAULT now(),
  updated_at      timestamptz   NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, sku),
  -- bundle & menu berbasis resep tidak memiliki stok sendiri
  CHECK (NOT (item_type = 'bundle' AND track_stock))
);
CREATE INDEX idx_variants_product ON product_variants (product_id);
CREATE INDEX idx_variants_barcode ON product_variants (tenant_id, barcode) WHERE barcode IS NOT NULL;
CREATE INDEX idx_variants_type ON product_variants (tenant_id, item_type) WHERE archived_at IS NULL;
CREATE TRIGGER trg_variants_updated BEFORE UPDATE ON product_variants
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE variant_option_values (
  variant_id       uuid NOT NULL REFERENCES product_variants(id) ON DELETE CASCADE,
  option_value_id  uuid NOT NULL REFERENCES product_option_values(id) ON DELETE CASCADE,
  tenant_id        uuid NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  PRIMARY KEY (variant_id, option_value_id)
);

-- Harga per outlet (opsional; jika tidak ada pakai base_price)
CREATE TABLE variant_outlet_prices (
  variant_id   uuid          NOT NULL REFERENCES product_variants(id) ON DELETE CASCADE,
  outlet_id    uuid          NOT NULL REFERENCES outlets(id) ON DELETE CASCADE,
  tenant_id    uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  price        numeric(14,2) NOT NULL CHECK (price >= 0),
  is_available boolean       NOT NULL DEFAULT true,
  updated_at   timestamptz   NOT NULL DEFAULT now(),
  PRIMARY KEY (variant_id, outlet_id)
);

-- -----------------------------------------------------------------------------
-- uom_conversions: satuan beli/resep → satuan stok
-- contoh: 1 'karton' = 12000 'ml' untuk susu (satuan stok ml)
-- -----------------------------------------------------------------------------
CREATE TABLE uom_conversions (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id   uuid           NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  variant_id  uuid           NOT NULL REFERENCES product_variants(id) ON DELETE CASCADE,
  from_uom    text           NOT NULL,
  factor      numeric(18,6)  NOT NULL CHECK (factor > 0),  -- qty_stok = qty_from × factor
  purpose     text           NOT NULL DEFAULT 'any' CHECK (purpose IN ('purchase', 'recipe', 'any')),
  UNIQUE (variant_id, from_uom)
);

-- -----------------------------------------------------------------------------
-- bundle_components
-- -----------------------------------------------------------------------------
CREATE TABLE bundle_components (
  id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id             uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  bundle_variant_id     uuid          NOT NULL REFERENCES product_variants(id) ON DELETE CASCADE,
  component_variant_id  uuid          NOT NULL REFERENCES product_variants(id),
  qty                   numeric(14,3) NOT NULL CHECK (qty > 0),
  UNIQUE (bundle_variant_id, component_variant_id),
  CHECK (bundle_variant_id <> component_variant_id)
);
CREATE INDEX idx_bundle_component ON bundle_components (component_variant_id);

-- -----------------------------------------------------------------------------
-- recipe_lines (menu F&B → bahan baku), qty dalam satuan stok bahan
-- -----------------------------------------------------------------------------
CREATE TABLE recipe_lines (
  id                      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id               uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  menu_variant_id         uuid          NOT NULL REFERENCES product_variants(id) ON DELETE CASCADE,
  ingredient_variant_id   uuid          NOT NULL REFERENCES product_variants(id),
  qty                     numeric(14,3) NOT NULL CHECK (qty > 0),
  waste_pct               numeric(5,2)  NOT NULL DEFAULT 0 CHECK (waste_pct BETWEEN 0 AND 100),
  UNIQUE (menu_variant_id, ingredient_variant_id),
  CHECK (menu_variant_id <> ingredient_variant_id)
);
CREATE INDEX idx_recipe_ingredient ON recipe_lines (ingredient_variant_id);

-- -----------------------------------------------------------------------------
-- modifier_groups → modifiers (topping, level gula, extra shot)
-- -----------------------------------------------------------------------------
CREATE TABLE modifier_groups (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid     NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  name          text     NOT NULL,
  min_select    smallint NOT NULL DEFAULT 0 CHECK (min_select >= 0),
  max_select    smallint NOT NULL DEFAULT 1 CHECK (max_select >= 1),
  archived_at   timestamptz,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  CHECK (max_select >= min_select)
);
CREATE TRIGGER trg_modifier_groups_updated BEFORE UPDATE ON modifier_groups
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE modifiers (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id     uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  group_id      uuid          NOT NULL REFERENCES modifier_groups(id) ON DELETE CASCADE,
  name          text          NOT NULL,
  price_delta   numeric(14,2) NOT NULL DEFAULT 0,
  is_available  boolean       NOT NULL DEFAULT true,
  sort_order    int           NOT NULL DEFAULT 0,
  archived_at   timestamptz
);
CREATE INDEX idx_modifiers_group ON modifiers (group_id);

CREATE TABLE product_modifier_groups (
  product_id  uuid NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  group_id    uuid NOT NULL REFERENCES modifier_groups(id) ON DELETE CASCADE,
  tenant_id   uuid NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  sort_order  int  NOT NULL DEFAULT 0,
  PRIMARY KEY (product_id, group_id)
);

-- modifier yang menambah/mengurangi bahan (qty negatif = mengurangi, contoh "less sugar")
CREATE TABLE modifier_recipe_lines (
  id                      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id               uuid          NOT NULL DEFAULT current_tenant_id() REFERENCES tenants(id),
  modifier_id             uuid          NOT NULL REFERENCES modifiers(id) ON DELETE CASCADE,
  ingredient_variant_id   uuid          NOT NULL REFERENCES product_variants(id),
  qty                     numeric(14,3) NOT NULL CHECK (qty <> 0),
  UNIQUE (modifier_id, ingredient_variant_id)
);

COMMIT;
