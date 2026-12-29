import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:simpul_pos/src/api/pos_api.dart';
import 'package:simpul_pos/src/offline/offline_vault.dart';
import 'package:simpul_pos/src/offline/pin_hasher.dart';
import 'package:simpul_pos/src/session/session_controller.dart';
import 'package:simpul_pos/src/storage/secure_store.dart';

const siti = {'id': 'u-siti', 'full_name': 'Siti Rahma', 'pin_version': 'v1'};
const budi = {'id': 'u-budi', 'full_name': 'Budi Santoso', 'pin_version': 'v1'};
const sitiPin = '4821';

/// Isinya bertahan saat aplikasi "dibuka ulang" dengan objek lain.
class MemoryStore implements SecureStore {
  final values = <String, String>{};
  final writes = <String>[];
  bool failWrites = false;
  bool failDeletes = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('disk penuh');
    writes.add(value);
    values[key] = value;
  }

  @override
  Future<void> deleteAll() async {
    if (failDeletes) throw StateError('rusak');
    values.clear();
  }
}

/// Cepat dan bisa ditahan, supaya urutan kejadian bisa diuji.
class FakeHasher implements PinHasher {
  Completer<void>? gate;
  void Function()? onMatch;

  static List<int> _hash(String pin) =>
      utf8.encode(pin).map((b) => b ^ 0x5a).toList();

  @override
  Future<PinHash> create(String pin) async {
    await gate?.future;
    return PinHash(
      memory: 8,
      iterations: 1,
      parallelism: 1,
      salt: const [1],
      hash: _hash(pin),
    );
  }

  @override
  Future<bool> matches(String pin, PinHash expected) async {
    onMatch?.call();
    return base64Encode(_hash(pin)) == base64Encode(expected.hash);
  }
}

class FakeClock {
  DateTime now = DateTime.utc(2026, 12, 28, 8);
  void advance(Duration by) => now = now.add(by);
}

/// Server tiruan. `down` berarti tidak ada koneksi.
class FakeServer {
  bool down = false;
  bool revoked = false;
  bool sessionValid = true;

  /// Menahan jawaban daftar kasir yang isinya sudah disusun.
  Completer<void>? holdCashiers;
  String pin = sitiPin;
  List<Map<String, String>> cashiers = [siti, budi];

  /// Mengganti jawaban untuk satu path, misalnya `auth/pin-login`.
  final overrides = <String, http.Response Function()>{};
  final requests = <http.Request>[];

  Iterable<http.Request> to(String path) =>
      requests.where((r) => r.url.path.endsWith(path));

  late final client = MockClient((request) async {
    if (down) throw http.ClientException('mati');
    requests.add(request);
    final path = request.url.path.replaceFirst('/api/v1/', '');
    final override = overrides[path];
    if (override != null) return override();
    final auth = request.headers['Authorization'];
    switch (path) {
      case 'devices/register':
        final code = (jsonDecode(request.body) as Map)['code'];
        if (code != 'ABCD2345') return problem(400, 'PAIRING_CODE_INVALID');
        return json(201, {
          'device_token': 'device-secret',
          'device': _device,
          'outlet': _outlet,
          'tenant': {'id': 't', 'name': 'Kopi Senja'},
        });
      case 'devices/me/cashiers':
        if (revoked || auth != 'Bearer device-secret') {
          return problem(401, 'DEVICE_REVOKED');
        }
        final list = json(200, {
          'device': _device,
          'outlet': _outlet,
          'cashiers': [for (final c in cashiers) _versioned(c)],
        });
        await holdCashiers?.future;
        return list;
      case 'auth/pin-login':
        if (revoked) return problem(401, 'DEVICE_REVOKED');
        final body = jsonDecode(request.body) as Map;
        if (body['pin'] != pin) return problem(401, 'INVALID_PIN');
        sessionValid = true;
        return json(200, {
          'access_token': 'cashier-secret',
          'expires_in': 43200,
          'user': _versioned(
            cashiers.firstWhere((c) => c['id'] == body['user_id']),
          ),
          'permissions': ['order.create'],
        });
      case 'me':
        return sessionValid ? json(200, {}) : problem(401, 'UNAUTHENTICATED');
      case 'auth/logout':
        return http.Response('', 204);
    }
    return problem(404, 'NOT_FOUND');
  });

  Map<String, String> _versioned(Map<String, String> cashier) => {
    ...cashier,
    'pin_version': pin == sitiPin ? 'v1' : 'v2',
  };

  static const _device = {
    'id': 'd',
    'name': 'Kasir Depan',
    'receipt_prefix': 'A',
  };
  static const _outlet = {'id': 'o', 'code': 'KMG', 'name': 'Outlet Kemang'};
}

http.Response json(int status, Object body, {Map<String, String>? headers}) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json', ...?headers},
    );

http.Response problem(int status, String code, {String? retryAfter}) => json(
  status,
  {'type': 'about:blank', 'title': 'x', 'status': status, 'code': code},
  headers: {'retry-after': ?retryAfter},
);

/// Semua lapisan asli kecuali jaringan, penyimpanan, hash, dan jam.
class Harness {
  final store = MemoryStore();
  final server = FakeServer();
  final clock = FakeClock();
  final hasher = FakeHasher();

  OfflineVault newVault() => OfflineVault(
    store: store,
    hasher: hasher,
    now: () => clock.now,
    minimumCheckTime: Duration.zero,
  );

  /// Setiap panggilan setara dengan membuka aplikasi dari awal.
  ProviderContainer launch() => ProviderContainer(
    overrides: [
      secureStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => clock.now),
      offlineVaultProvider.overrideWithValue(newVault()),
      posApiProvider.overrideWithValue(
        PosApi(
          baseUrl: Uri.parse('https://api.test/api/v1'),
          client: server.client,
        ),
      ),
    ],
  );
}
