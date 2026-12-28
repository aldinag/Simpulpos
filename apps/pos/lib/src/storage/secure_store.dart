import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> deleteAll();
}

/// Nilainya dienkripsi AES-GCM dengan kunci yang dibungkus Android Keystore.
/// Jika kuncinya rusak, plugin menghapus semua isinya dan tablet harus pairing
/// ulang.
class KeystoreSecureStore implements SecureStore {
  const KeystoreSecureStore();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> deleteAll() => _storage.deleteAll();
}
