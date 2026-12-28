# Simpul POS (Flutter)

Folder platform (`android/`) belum dibuat karena butuh Flutter SDK dan application ID final. ID ini tidak bisa diganti setelah aplikasi terbit di Play Store, jadi tentukan setelah domain dibeli:

```bash
flutter create . --platforms=android --project-name simpul_pos --org <domain terbalik, misalnya com.simpulpos>
```

Drift (SQLite) dan state management ditambahkan bersama fitur pertama yang memakainya. Rancangan layar: [pages-kasir.md](../../docs/03-ux/pages-kasir.md).
