import 'package:flutter/foundation.dart';

/// Sama dengan `version` di pubspec.yaml. Dijaga oleh uji.
const appVersion = '0.1.0+1';

const _apiUrl = String.fromEnvironment(
  'SIMPUL_API_URL',
  defaultValue: 'http://10.0.2.2:3001/api/v1',
);

/// Alamat API salah atau tidak aman. Aplikasi menampilkan pesannya dan tidak
/// menghubungi server sama sekali.
class ConfigException implements Exception {
  const ConfigException(this.message);
  final String message;

  @override
  String toString() => 'ConfigException: $message';
}

/// Aturan cleartext di manifest Android tidak berlaku untuk soket Dart, jadi
/// kewajiban HTTPS ditegakkan di sini.
Uri parseApiUrl(String raw, {required bool allowHttp}) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.host.isEmpty) {
    throw const ConfigException('Alamat server (SIMPUL_API_URL) tidak valid.');
  }
  if (uri.scheme != 'https' && !(allowHttp && uri.scheme == 'http')) {
    throw const ConfigException(
      'Alamat server (SIMPUL_API_URL) harus memakai HTTPS.',
    );
  }
  return uri;
}

Uri apiUrlFromEnvironment() => parseApiUrl(_apiUrl, allowHttp: kDebugMode);

/// Nilai `platform` di kontrak API.
String platformName() => switch (defaultTargetPlatform) {
  TargetPlatform.windows => 'windows',
  TargetPlatform.iOS => 'ios',
  _ => 'android',
};
