# Simpul POS (Flutter)

Butuh Flutter 3.47 atau lebih baru, Android SDK, dan Java 17.

```bash
flutter run
```

```bash
flutter build apk --debug
```

APK ada di `build/app/outputs/flutter-apk/app-debug.apk`. CI juga mengunggahnya sebagai artifact `simpul-pos-debug`.

## Sebelum rilis

- Ganti `com.example.simpul_pos` di `android/app/build.gradle.kts` dan package `MainActivity`. ID ini tidak bisa diubah setelah aplikasi terbit di Play Store.
- Buat kunci rilis dan `signingConfig`. Build rilis sekarang sengaja tidak ditandatangani.
- APK debug dari komputer atau CI yang berbeda memakai kunci debug yang berbeda, jadi versi lama harus dihapus dulu sebelum memasang yang baru.

Drift (SQLite) dan state management ditambahkan bersama fitur pertama yang memakainya. Rancangan layar: [pages-kasir.md](../../docs/03-ux/pages-kasir.md).
