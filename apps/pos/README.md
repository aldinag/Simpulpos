# Simpul POS (Flutter)

Butuh Flutter 3.47 atau lebih baru, Android SDK, dan Java 17.

```bash
flutter run
```

```bash
flutter build apk --debug
```

APK ada di `build/app/outputs/flutter-apk/app-debug.apk`. CI juga mengunggahnya sebagai artifact `simpul-pos-debug`.

## Alamat API

Bawaannya `http://10.0.2.2:3001/api/v1`, yaitu API di komputer yang menjalankan emulator. Untuk alamat lain:

```bash
flutter build apk --debug --dart-define=SIMPUL_API_URL=http://192.168.1.10:3001/api/v1
```

HTTP hanya diterima di build debug. Build profile dan rilis wajib memakai HTTPS. Jika tidak, aplikasi hanya menampilkan pesan kesalahan.

## Login tanpa internet

- Setelah login online, tablet membuat verifier PIN sendiri (Argon2id, 19 MiB, 2 putaran) dan menyimpannya di penyimpanan yang dikunci Android Keystore. PIN dan access token kasir tidak pernah disimpan.
- Verifier dipakai jika server tidak terjangkau atau menjawab 502, 503, atau 504. Jawaban lain dari server, termasuk 401, 403, 429, dan 500, tidak pernah jatuh ke login offline.
- Verifier dibuang begitu tablet online dan `pin_version` kasirnya berubah, atau kasirnya tidak lagi ada di daftar.
- Berlaku 7 hari sejak login online terakhir. Setelah 5 kali salah, atau jika jam tablet mundur lebih dari 5 menit dari waktu terakhir yang tercatat, kasir harus masuk saat online.
- Aturannya ada di `lib/src/offline/offline_vault.dart`, dan alur sesinya di `lib/src/session/session_controller.dart`.

## Sebelum rilis

- Ganti `com.example.simpul_pos` di `android/app/build.gradle.kts` dan package `MainActivity`. ID ini tidak bisa diubah setelah aplikasi terbit di Play Store.
- Buat kunci rilis dan `signingConfig`. Build rilis sekarang sengaja tidak ditandatangani.
- APK debug dari komputer atau CI yang berbeda memakai kunci debug yang berbeda, jadi versi lama harus dihapus dulu sebelum memasang yang baru.

Drift (SQLite) ditambahkan bersama fitur pertama yang memakainya. Rancangan layar: [pages-kasir.md](../../docs/03-ux/pages-kasir.md).
