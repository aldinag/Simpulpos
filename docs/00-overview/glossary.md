# Glossary

| Istilah | Arti |
|---|---|
| **POS** | Point of Sale, aplikasi kasir |
| **Channel** | Sumber pesanan: POS, Shopee, TikTok Shop/Tokopedia, GoFood, GrabFood, ShopeeFood |
| **Channel account** | Satu akun toko di satu channel, terhubung ke satu outlet |
| **Listing** | Item di channel eksternal yang dipetakan ke SKU internal |
| **SKU / Varian** | Unit barang terkecil yang dilacak stoknya (misalnya Kaos Hitam L) |
| **Bundle** | Produk paket yang stoknya dihitung dari komponen |
| **Resep** | Komposisi bahan baku untuk satu menu F&B |
| **HPP / COGS** | Harga Pokok Penjualan / Cost of Goods Sold |
| **On hand** | Stok fisik yang tercatat di lokasi |
| **Reserved** | Stok yang ditahan untuk pesanan yang belum selesai |
| **Available** | `on_hand − reserved` |
| **Safety buffer** | Jumlah stok yang disembunyikan dari channel online untuk meredam latensi sinkronisasi |
| **Ledger** | Catatan pergerakan stok yang hanya ditambah (append-only) |
| **Webhook** | Notifikasi HTTP dari platform ke sistem kita saat ada event |
| **Inbox pattern** | Menyimpan webhook mentah sebelum diproses, agar bisa di-replay |
| **Outbox pattern** | Menyimpan event di database dalam transaksi yang sama dengan perubahan data, lalu dipublikasikan ke antrean |
| **Idempotensi** | Operasi yang aman diulang tanpa efek ganda |
| **Settlement** | Pencairan dana dari platform ke rekening merchant |
| **QRIS dinamis** | QR yang dibuat per transaksi dengan nominal tertentu, dan status pembayarannya dikonfirmasi otomatis |
| **QRIS statis** | QR tetap tanpa nominal, sehingga konfirmasi dilakukan manual |
| **EDC** | Electronic Data Capture, mesin gesek/tap kartu |
| **ESC/POS** | Bahasa perintah standar untuk thermal printer |
| **KDS** | Kitchen Display System |
| **ADR** | Architecture Decision Record |
| **PB1** | Pajak Barang dan Jasa Tertentu (pajak restoran daerah) |
