# Channel Integration Notes

Catatan realitas integrasi tiap platform di Indonesia.

> ⚠️ **Verifikasi:** status program partner, cakupan API, dan syarat akses berubah dari waktu ke waktu. Konfirmasi ke portal developer/partner masing-masing sebelum estimasi final.

## Ringkasan

| Platform | Jalur akses | Kemampuan yang dibutuhkan | Tingkat kesulitan | Catatan |
|---|---|---|---|---|
| **Shopee** | Shopee Open Platform (pendaftaran ISV/partner) | Pesanan, stok, harga, logistik/resi, webhook push | Sedang | Rate limit per shop perlu dikelola |
| **Tokopedia** | **TikTok Shop Partner API** (setelah merger Tokopedia–TikTok Shop) | Pesanan, stok, harga, pengiriman | Sedang | Pastikan status migrasi API Tokopedia lama |
| **GoFood** | Program partner integrasi POS GoBiz/GoTo | Terima pesanan, update status, menu sync, toggle availability | Tinggi | Butuh kemitraan resmi dengan lead time panjang |
| **GrabFood** | Grab Partner API (integrasi POS/menu) | Webhook pesanan, menu sync, toggle availability | Tinggi | Butuh approval |
| **ShopeeFood** | Akses partner terbatas | Idem | Sangat tinggi | Siapkan fallback input manual cepat di POS |

## Pola Adapter

Setiap channel diimplementasikan sebagai adapter dengan interface yang sama:

```ts
interface ChannelAdapter {
  // inbound
  verifyWebhook(headers: Headers, rawBody: Buffer): boolean;
  parseWebhook(rawBody: Buffer): ChannelEvent;
  fetchOrder(externalOrderId: string): Promise<NormalizedOrder>;
  listOrdersSince(cursor: string): Promise<{ orders: NormalizedOrder[]; next: string }>;

  // outbound
  pushStock(listing: ChannelListing, qty: number): Promise<void>;
  pushPrice(listing: ChannelListing, price: number): Promise<void>;
  setAvailability(listing: ChannelListing, available: boolean): Promise<void>;
  updateOrderStatus(externalOrderId: string, status: InternalStatus): Promise<void>;

  // marketplace only
  arrangeShipment?(externalOrderId: string): Promise<ShipmentInfo>;
  getShippingLabel?(externalOrderIds: string[]): Promise<Buffer>; // cetak resi massal

  // finance
  listSettlements?(from: Date, to: Date): Promise<NormalizedSettlement[]>;

  // auth
  refreshToken(account: ChannelAccount): Promise<Tokens>;
}
```

Keuntungannya, perubahan API satu platform hanya menyentuh satu adapter. Contract test dijalankan per adapter terhadap sandbox platform.

## Strategi Aggregator (MVP)

Untuk mempercepat rilis marketplace sebelum integrasi langsung siap, gunakan aggregator seperti **Jubelio, Ginee, atau Forstok** sebagai satu adapter. Lihat [ADR-0003](../06-decisions/ADR-0003-aggregator-first-for-marketplace.md).

| Aspek | Aggregator | Integrasi langsung |
|---|---|---|
| Time-to-market | Cepat | Lambat (approval + development) |
| Biaya | Biaya langganan per toko | Biaya development + maintenance |
| Kontrol & latensi | Terbatas, ada lapisan tambahan | Penuh |
| Food delivery | Umumnya tidak tercakup | Harus langsung |

## Fallback Tanpa API (Food Delivery)

Jika akses API belum didapat:

1. Kasir menginput pesanan dari tablet platform ke POS lewat **tombol cepat per channel**. Harga markup otomatis terisi.
2. Stok dan bahan baku tetap terpotong dengan benar.
3. Toggle ketersediaan menu tetap manual di aplikasi platform, tetapi POS menampilkan **daftar menu yang harus dimatikan**.

## Checklist Onboarding Channel per Merchant

- [ ] Hubungkan akun (OAuth/authorization flow)
- [ ] Tarik daftar item dari channel
- [ ] Auto-match SKU, lalu review manual untuk item yang tidak cocok
- [ ] Set markup & safety buffer
- [ ] Dry-run: bandingkan stok tanpa push
- [ ] Aktifkan sinkronisasi
- [ ] Pantau log sinkron selama 48 jam pertama
