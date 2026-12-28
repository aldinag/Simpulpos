# Realtime Events (WebSocket → POS & Back Office)

## Koneksi

```
wss://api.<domain>/ws?token=<jwt>
```

- Setelah terhubung, server otomatis memasukkan klien ke room `tenant:{tid}`, `outlet:{oid}`, dan `device:{did}`.
- Heartbeat: server mengirim `ping` setiap 25 detik, dan klien wajib membalas `pong`.
- **Fallback:** jika WebSocket putus lebih dari 30 detik, server mengirim event penting (`order.incoming`, `payment.updated`) lewat **FCM** ke `devices.push_token`.
- **Resume:** klien mengirim `{"type":"resume","last_event_id":"..."}` setelah reconnect. Server mengirim ulang event dari buffer 15 menit. Jika gap lebih lama, klien memanggil `GET /pos/changes`.

## Amplop Event

```json
{
  "id": "evt_01JF3Q8Z...",
  "type": "order.incoming",
  "occurred_at": "2026-12-15T05:00:58Z",
  "outlet_id": "20000000-0000-0000-0000-000000000001",
  "data": { }
}
```

Event bersifat **at-least-once**, sehingga klien harus deduplikasi berdasarkan `id`.

## Daftar Event

| Type | Penerima | Pemicu | Aksi klien |
|---|---|---|---|
| `order.incoming` | POS outlet | Pesanan food delivery/marketplace baru | Bunyi berulang + badge sampai di-ack |
| `order.updated` | POS outlet, back office | Status berubah (dibatalkan platform, driver tiba, dll.) | Perbarui kartu pesanan |
| `order.needs_action` | POS outlet, Admin | Reservasi gagal / item tidak terpetakan | Banner merah |
| `payment.updated` | Perangkat pembuat | Callback PG (paid/expired/failed) | Tutup layar QR, cetak struk |
| `stock.changed` | POS outlet | Perubahan stok (di-debounce 2 detik per SKU) | Update badge "Sisa N" / "HABIS" |
| `menu.availability.changed` | POS outlet | Ambang porsi tercapai / toggle manual | Tandai menu habis/tersedia |
| `catalog.changed` | POS outlet | Produk/harga diubah di back office | Panggil `GET /pos/changes` |
| `shift.force_closed` | Perangkat | Admin menutup shift dari back office | Logout kasir |
| `channel.status` | Back office | Akun channel error/terputus/token kedaluwarsa | Notifikasi Owner |
| `sync.failed` | Back office (Admin) | Sync job masuk DLQ | Badge di Log Sinkronisasi |
| `notification.created` | User terkait | Notifikasi baru | Lonceng notifikasi |

## Payload Contoh

### `order.incoming`

```json
{
  "id": "evt_01JF3Q8Z9K...",
  "type": "order.incoming",
  "occurred_at": "2026-12-15T05:00:58Z",
  "outlet_id": "20000000-0000-0000-0000-000000000001",
  "data": {
    "order_id": "2c7e0a51-...",
    "channel": "grabfood",
    "external_order_no": "GF-512",
    "status": "confirmed",
    "auto_accepted": false,
    "accept_deadline": "2026-12-15T05:03:58Z",
    "items": [
      { "name": "Es Kopi Susu Gula Aren", "qty": "2.000",
        "modifiers": ["Extra Shot"], "note": "less ice", "is_unmapped": false }
    ],
    "total": "53000.00",
    "customer_name": "Budi S.",
    "needs_action": false
  }
}
```

### `menu.availability.changed`

```json
{
  "id": "evt_01JF3QA...",
  "type": "menu.availability.changed",
  "occurred_at": "2026-12-15T05:30:02Z",
  "outlet_id": "20000000-0000-0000-0000-000000000001",
  "data": {
    "variant_id": "a0000000-0000-0000-0000-000000000005",
    "available": false,
    "sellable": "0.000",
    "reason": "INGREDIENT_DEPLETED",
    "limiting_ingredient": { "variant_id": "a0000000-0000-0000-0000-000000000007", "name": "Susu Segar" },
    "channels": { "grabfood": "queued", "gofood": "queued", "pos": "applied" }
  }
}
```
