# Entity Relationship Diagram

Sumber: [`diagrams/erd.mmd`](../../diagrams/erd.mmd). Detail kolom ada di [data-dictionary.md](data-dictionary.md).

```mermaid
erDiagram
  TENANT ||--o{ OUTLET : has
  TENANT ||--o{ USER : has
  OUTLET ||--o{ LOCATION : "gudang/rak"
  USER }o--o{ ROLE : assigned

  PRODUCT ||--o{ PRODUCT_VARIANT : has
  PRODUCT_VARIANT ||--o{ VARIANT_OPTION_VALUE : "ukuran/warna/rasa"
  PRODUCT_VARIANT ||--o{ BUNDLE_COMPONENT : "sebagai paket"
  BUNDLE_COMPONENT }o--|| PRODUCT_VARIANT : "komponen"
  PRODUCT_VARIANT ||--o{ RECIPE_LINE : "menu F&B"
  RECIPE_LINE }o--|| PRODUCT_VARIANT : "bahan baku"
  PRODUCT ||--o{ MODIFIER_GROUP : "topping, level gula"

  LOCATION ||--o{ STOCK_LEVEL : holds
  PRODUCT_VARIANT ||--o{ STOCK_LEVEL : tracked
  STOCK_LEVEL ||--o{ STOCK_MOVEMENT : ledger
  STOCK_LEVEL ||--o{ STOCK_RESERVATION : reserves
  STOCK_OPNAME ||--o{ STOCK_OPNAME_LINE : contains
  STOCK_TRANSFER ||--o{ STOCK_TRANSFER_LINE : contains

  CHANNEL_ACCOUNT ||--o{ CHANNEL_LISTING : maps
  CHANNEL_LISTING }o--|| PRODUCT_VARIANT : "external_sku"
  CHANNEL_ACCOUNT ||--o{ SALES_ORDER : "sumber"
  OUTLET ||--o{ SALES_ORDER : fulfills
  SALES_ORDER ||--o{ ORDER_ITEM : contains
  ORDER_ITEM ||--o{ ORDER_ITEM_MODIFIER : has
  SALES_ORDER ||--o{ BILL_SPLIT : "split bill"
  SALES_ORDER ||--o{ PAYMENT : paid_by
  SALES_ORDER ||--o| SHIPMENT : ships
  SALES_ORDER ||--o{ STOCK_RESERVATION : creates

  OUTLET ||--o{ CASHIER_SHIFT : has
  CASHIER_SHIFT ||--o{ CASH_MOVEMENT : "kas masuk/keluar"
  CASHIER_SHIFT ||--o{ SALES_ORDER : records

  CHANNEL_ACCOUNT ||--o{ SETTLEMENT : payouts
  SETTLEMENT ||--o{ SETTLEMENT_LINE : details
  SETTLEMENT_LINE }o--o| SALES_ORDER : matches

  CHANNEL_ACCOUNT ||--o{ WEBHOOK_INBOX : receives
```

## Kelompok Domain

| Domain | Tabel |
|---|---|
| **Organisasi & akses** | `tenants`, `outlets`, `locations`, `users`, `roles`, `user_roles`, `devices` |
| **Katalog** | `products`, `product_variants`, `variant_option_values`, `bundle_components`, `recipe_lines`, `modifier_groups`, `modifiers`, `modifier_recipe_lines`, `uom_conversions`, `categories` |
| **Inventaris** | `stock_levels`, `stock_movements`, `stock_reservations`, `stock_opnames`, `stock_opname_lines`, `stock_transfers`, `stock_transfer_lines` |
| **Penjualan** | `sales_orders`, `order_items`, `order_item_modifiers`, `bill_splits`, `payments`, `shipments` |
| **Kasir** | `cashier_shifts`, `cash_movements` |
| **Channel** | `channel_accounts`, `channel_listings`, `webhook_inbox`, `sync_jobs` |
| **Keuangan** | `settlements`, `settlement_lines` |
| **Infrastruktur** | `outbox_events`, `audit_logs` |

## Relasi Kunci

1. **`product_variants` adalah pusat.** Barang jadi, bahan baku, menu, dan bundle semuanya adalah varian dengan `item_type` berbeda. Resep dan bundle merupakan relasi *self-referencing* varian → varian.
2. **`stock_levels` memiliki PK komposit** `(location_id, variant_id)` dan menyimpan snapshot cepat. **`stock_movements` adalah kebenaran** (ledger). Snapshot dapat dibangun ulang dari ledger.
3. **`sales_orders` menyatukan semua channel.** Pesanan POS memiliki `channel_account_id` yang menunjuk ke akun channel `pos` milik outlet.
4. **`channel_listings`** menghubungkan satu varian internal ke satu item eksternal per akun channel.
5. **`settlement_lines`** dicocokkan ke `sales_orders` untuk rekonsiliasi pencairan.
