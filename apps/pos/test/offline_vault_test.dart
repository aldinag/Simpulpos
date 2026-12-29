import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpul_pos/src/api/models.dart';
import 'package:simpul_pos/src/offline/offline_vault.dart';
import 'package:simpul_pos/src/offline/pin_hasher.dart';

import 'support/fakes.dart';

CashierLogin login(Map<String, String> user) => CashierLogin(
  accessToken: 'cashier-secret',
  expiresIn: const Duration(hours: 12),
  cashier: Cashier.fromJson(user),
  permissions: const ['order.create'],
);

Matcher denied(OfflineDenial reason) =>
    isA<OfflineDenied>().having((d) => d.reason, 'reason', reason);

Matcher wrong(int left) =>
    isA<OfflineWrongPin>().having((w) => w.attemptsLeft, 'sisa', left);

void main() {
  late Harness h;
  late OfflineVault vault;

  setUp(() async {
    h = Harness();
    vault = h.newVault();
    await vault.enroll(login(siti), sitiPin);
  });

  Future<OfflineResult> check([String pin = sitiPin]) =>
      vault.check('u-siti', pin);
  void restart() => vault = h.newVault();

  test('PIN benar diterima beserta nama dan izinnya', () async {
    restart();
    final result = await check() as OfflineAccepted;
    expect(result.cashier.fullName, 'Siti Rahma');
    expect(result.permissions, ['order.create']);
  });

  test('kasir yang belum pernah login online ditolak', () async {
    expect(
      await vault.check('u-budi', '1111'),
      denied(OfflineDenial.notEnrolled),
    );
  });

  test('berlaku tepat sampai 7 hari, lalu ditolak', () async {
    h.clock.advance(offlineWindow);
    expect(await check(), isA<OfflineAccepted>());
    h.clock.advance(const Duration(milliseconds: 1));
    expect(await check(), denied(OfflineDenial.expired));
    expect(await vault.available(), isEmpty);
  });

  test('login offline tidak memperpanjang 7 hari', () async {
    h.clock.advance(const Duration(days: 6));
    expect(await check(), isA<OfflineAccepted>());
    h.clock.advance(const Duration(days: 2));
    expect(await check(), denied(OfflineDenial.expired));
  });

  test('jam mundur ditolak, juga setelah aplikasi dibuka ulang', () async {
    h.clock.advance(const Duration(days: 6));
    await vault.observeClock();
    h.clock.advance(const Duration(days: -3));
    restart();
    expect(await check(), denied(OfflineDenial.clockMovedBack));
    expect(await vault.available(), isEmpty);

    // Jam dibetulkan: hitungan 7 hari tetap dari login online terakhir.
    h.clock.advance(const Duration(days: 3));
    expect(await check(), isA<OfflineAccepted>());
    h.clock.advance(const Duration(days: 1, minutes: 1));
    expect(await check(), denied(OfflineDenial.expired));
  });

  test(
    'masa yang sudah habis tidak bisa dihidupkan dengan jam mundur',
    () async {
      h.clock.advance(const Duration(days: 8));
      expect(await check(), denied(OfflineDenial.expired));
      h.clock.advance(const Duration(days: -8));
      restart();
      expect(await check(), denied(OfflineDenial.clockMovedBack));
    },
  );

  test('koreksi jam kecil ditoleransi tanpa menambah masa berlaku', () async {
    h.clock.advance(offlineWindow + const Duration(minutes: 1));
    await vault.observeClock();
    h.clock.advance(const Duration(minutes: -2));
    expect(await check(), denied(OfflineDenial.expired));
  });

  test('5 kali salah mengunci kasir walau aplikasi dibuka ulang', () async {
    expect(await check('0000'), wrong(4));
    expect(await check('0000'), wrong(3));
    restart();
    expect(await check('0000'), wrong(2));
    expect(await check('0000'), wrong(1));
    restart();
    expect(await check('0000'), wrong(0));
    restart();
    expect(await check(), denied(OfflineDenial.tooManyFailures));

    await vault.enroll(login(siti), sitiPin);
    expect(await check(), isA<OfflineAccepted>());
  });

  test('percobaan sudah tersimpan sebelum PIN diperiksa', () async {
    String? storedAtCheck;
    h.hasher.onMatch = () =>
        storedAtCheck = h.store.values['offline_verifiers'];
    await check('0000');
    expect(storedAtCheck, contains('"failures":1'));
  });

  test('percobaan yang gagal disimpan tidak pernah diperiksa', () async {
    var checked = false;
    h.hasher.onMatch = () => checked = true;
    h.store.failWrites = true;
    await expectLater(check(), throwsStateError);
    expect(checked, isFalse);
  });

  test('percobaan bersamaan dihitung satu per satu', () async {
    final results = await Future.wait([
      for (var i = 0; i < 7; i++) check('0000'),
    ]);
    expect(results.whereType<OfflineWrongPin>(), hasLength(5));
    expect(results.whereType<OfflineDenied>(), hasLength(2));
  });

  test('PIN benar mengembalikan jatah percobaan', () async {
    await check('0000');
    await check();
    expect(await check('0000'), wrong(4));
  });

  test('retain menghapus kasir yang tidak lagi terdaftar', () async {
    await vault.enroll(login(budi), '9999');
    await vault.retain({'u-budi': 'v1'});
    restart();
    expect(await check(), denied(OfflineDenial.notEnrolled));
    expect(await vault.available(), {'u-budi'});
  });

  test(
    'verifier yang dihapus tidak ditulis ulang oleh pendaftaran lama',
    () async {
      for (final cancel in [() => vault.remove('u-siti'), vault.wipeStore]) {
        h.hasher.gate = Completer();
        final enrolling = vault.enroll(login(siti), sitiPin);
        await pumpEventQueue();
        await cancel();
        h.hasher.gate!.complete();
        await enrolling;
        expect(await vault.available(), isEmpty);
      }
    },
  );

  test('isi yang rusak dianggap belum terdaftar', () async {
    for (final broken in ['bukan json', '[]', '{"u-siti":{}}']) {
      h.store.values['offline_verifiers'] = broken;
      restart();
      expect(await check(), denied(OfflineDenial.notEnrolled));
    }
  });

  test('PIN dan token kasir tidak ditulis ke penyimpanan', () {
    for (final value in h.store.writes) {
      expect(value, isNot(contains(sitiPin)));
      expect(value, isNot(contains('cashier-secret')));
    }
  });

  test(
    'Argon2id: salt acak, parameter ikut tersimpan, PIN salah ditolak',
    () async {
      const hasher = Argon2PinHasher();
      final first = await hasher.create(sitiPin);
      final second = await hasher.create(sitiPin);
      expect(first.salt, hasLength(16));
      expect(first.salt, isNot(second.salt));
      expect(first.hash, isNot(second.hash));
      final restored = PinHash.fromJson(first.toJson());
      expect(
        (restored.memory, restored.iterations, restored.parallelism),
        (19456, 2, 1),
      );
      expect(await hasher.matches(sitiPin, restored), isTrue);
      expect(await hasher.matches('4822', restored), isFalse);
    },
  );

  group('daftar kasir datang saat verifier masih dibuat', () {
    final sitiV2 = {...siti}..['pin_version'] = 'v2';

    Future<void> enrollDuring(
      Future<void> Function() action, {
      Map<String, String>? user,
    }) async {
      final gate = h.hasher.gate = Completer();
      final enrolling = vault.enroll(login(user ?? sitiV2), '9999');
      await pumpEventQueue();
      await action();
      gate.complete();
      await enrolling;
      restart();
    }

    test('versi PIN sama: verifier tetap tersimpan', () async {
      await enrollDuring(() => vault.retain({'u-siti': 'v2'}));
      expect(await check('9999'), isA<OfflineAccepted>());
    });

    test('versi PIN berbeda: verifier tidak pernah tersimpan', () async {
      await enrollDuring(() => vault.retain({'u-siti': 'v3'}));
      expect(await check('9999'), denied(OfflineDenial.notEnrolled));
    });

    test('login ulang dengan PIN baru menang atas yang lama', () async {
      late Future<void> newer;
      await enrollDuring(() async {
        newer = vault.enroll(login(sitiV2), '9999');
        await vault.retain({'u-siti': 'v2'});
      }, user: siti);
      await newer;
      restart();
      expect(await check('9999'), isA<OfflineAccepted>());
    });
  });
}
