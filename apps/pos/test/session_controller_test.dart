import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:simpul_pos/src/api/models.dart';
import 'package:simpul_pos/src/offline/offline_vault.dart';
import 'package:simpul_pos/src/session/session_controller.dart';
import 'package:simpul_pos/src/session/session_state.dart';

import 'support/fakes.dart';

void main() {
  late Harness h;
  late ProviderContainer app;

  SessionState state() => app.read(sessionControllerProvider);
  SessionController controller() =>
      app.read(sessionControllerProvider.notifier);

  Future<void> launch() async {
    app = h.launch();
    addTearDown(app.dispose);
    state();
    await pumpEventQueue();
  }

  Future<PinResult> enter(String pin, {Map<String, String> user = siti}) async {
    controller().selectCashier(Cashier.fromJson(user));
    final result = await controller().submitPin(pin);
    await controller().enrollment;
    return result;
  }

  setUp(() async {
    h = Harness();
    await launch();
    expect(await controller().pair('ABCD2345'), isA<PairSucceeded>());
    await pumpEventQueue();
  });

  test(
    'pairing dan daftar kasir bertahan setelah dibuka ulang offline',
    () async {
      h.server.down = true;
      await launch();
      expect(state().device!.outletName, 'Outlet Kemang');
      expect(state().device!.businessName, 'Kopi Senja');
      expect(state().cashiers!.map((c) => c.fullName), [
        'Siti Rahma',
        'Budi Santoso',
      ]);
      expect(state().connection, Connection.offline);
    },
  );

  test('login online lalu offline setelah dibuka ulang', () async {
    expect(await enter(sitiPin), isA<PinAccepted>());
    expect(state().session!.accessToken, 'cashier-secret');

    h.server.down = true;
    await launch();
    expect(state().session, isNull);
    expect(state().offlineReady, {'u-siti'});
    expect(await enter(sitiPin), isA<PinAccepted>());
    expect(state().session!.isOffline, isTrue);
    expect(state().session!.permissions, ['order.create']);
  });

  test('PIN dan access token tidak pernah disimpan', () async {
    await enter(sitiPin);
    for (final value in h.store.writes) {
      expect(value, isNot(contains(sitiPin)));
      expect(value, isNot(contains('cashier-secret')));
    }
  });

  test('offline tanpa pernah login online ditolak dengan alasannya', () async {
    h.server.down = true;
    final result = await enter('1111', user: budi) as PinOfflineDenied;
    expect(result.reason, OfflineDenial.notEnrolled);
    expect(result.serverTrouble, isFalse);
  });

  test('hanya 502, 503, dan 504 yang memakai verifier', () async {
    await enter(sitiPin);
    controller().switchCashier();

    for (final (status, code) in [
      (400, 'VALIDATION_FAILED'),
      (401, 'UNAUTHENTICATED'),
      (403, 'FORBIDDEN'),
      (404, 'NOT_FOUND'),
      (429, 'RATE_LIMITED'),
      (500, 'INTERNAL_ERROR'),
    ]) {
      h.server.overrides['auth/pin-login'] = () => problem(status, code);
      expect(
        await enter(sitiPin),
        status == 429 ? isA<PinLocked>() : isA<PinServerError>(),
        reason: '$status',
      );
      expect(state().session, isNull, reason: '$status');
    }

    for (final status in [502, 503, 504]) {
      h.server.overrides['auth/pin-login'] = () => problem(status, 'UNKNOWN');
      expect(await enter(sitiPin), isA<PinAccepted>(), reason: '$status');
      expect(state().session!.isOffline, isTrue, reason: '$status');
      controller().switchCashier();
    }
  });

  test('jawaban 200 yang rusak tidak jatuh ke login offline', () async {
    await enter(sitiPin);
    controller().switchCashier();
    h.server.overrides['auth/pin-login'] = () => http.Response('<html>', 200);
    expect(await enter(sitiPin), isA<PinServerError>());
    expect(state().session, isNull);
  });

  test('INVALID_PIN online menghapus verifier', () async {
    await enter(sitiPin);
    controller().switchCashier();
    expect(await enter('0000'), isA<PinWrong>());
    h.server.down = true;
    final result = await enter(sitiPin) as PinOfflineDenied;
    expect(result.reason, OfflineDenial.notEnrolled);
  });

  test(
    'kasir yang hilang dari daftar kehilangan verifier dan sesinya',
    () async {
      await enter(sitiPin);
      h.server.cashiers = [budi];
      await controller().refresh();
      expect(state().session, isNull);
      expect(state().notice, SessionNotice.cashierRemoved);
      h.server.down = true;
      expect(await enter(sitiPin), isA<PinOfflineDenied>());
    },
  );

  test('429 menyimpan waktu tunggu per kasir', () async {
    h.server.overrides['auth/pin-login'] = () =>
        problem(429, 'RATE_LIMITED', retryAfter: '300');
    final result = await enter(sitiPin) as PinLocked;
    expect(result.retryAfter, const Duration(minutes: 5));
    h.clock.advance(const Duration(minutes: 2));
    expect(controller().lockRemaining('u-siti'), const Duration(minutes: 3));
    expect(controller().lockRemaining('u-budi'), Duration.zero);
    h.clock.advance(const Duration(minutes: 4));
    expect(controller().lockRemaining('u-siti'), Duration.zero);
  });

  group('perangkat dicabut menghapus semua data', () {
    Future<void> expectWiped() async {
      expect(state().device, isNull);
      expect(state().session, isNull);
      expect(state().notice, SessionNotice.deviceRevoked);
      await pumpEventQueue();
      expect(h.store.values, isEmpty);
      await launch();
      expect(state().device, isNull);
    }

    setUp(() => enter(sitiPin));

    test('saat memuat daftar', () async {
      h.server.revoked = true;
      await controller().refresh();
      await expectWiped();
    });

    test('saat login PIN', () async {
      controller().switchCashier();
      h.server.revoked = true;
      expect(await enter(sitiPin), isA<PinCancelled>());
      await expectWiped();
    });

    test('saat memeriksa sesi kasir', () async {
      h.server.overrides['me'] = () => problem(401, 'DEVICE_REVOKED');
      await controller().refresh();
      await expectWiped();
    });
  });

  test('sesi yang habis kembali ke pilih kasir, bukan pairing', () async {
    await enter(sitiPin);
    h.server.down = true;
    h.clock.advance(const Duration(hours: 12));
    await controller().refresh();
    expect(state().session, isNull);
    expect(state().device, isNotNull);
    expect(state().notice, SessionNotice.sessionEnded);
  });

  test('sesi yang dicabut server kembali ke pilih kasir', () async {
    await enter(sitiPin);
    h.server.sessionValid = false;
    await controller().refresh();
    expect(state().session, isNull);
    expect(state().device, isNotNull);
    expect(state().notice, SessionNotice.sessionEnded);
    expect(state().offlineReady, {'u-siti'});
  });

  test(
    'kasir yang dihapus saat bekerja offline keluar begitu online',
    () async {
      await enter(sitiPin);
      controller().switchCashier();
      h.server.down = true;
      await enter(sitiPin);
      expect(state().session!.isOffline, isTrue);

      h.server.down = false;
      h.server.cashiers = [budi];
      await controller().refresh();
      expect(state().session, isNull);
      expect(state().notice, SessionNotice.cashierRemoved);
      expect(state().offlineReady, isEmpty);
    },
  );

  test('sesi offline berakhir setelah 12 jam walau tetap offline', () async {
    await enter(sitiPin);
    controller().switchCashier();
    h.server.down = true;
    await enter(sitiPin);
    h.clock.advance(const Duration(hours: 11, minutes: 59));
    await controller().refresh();
    expect(state().session, isNotNull);
    h.clock.advance(const Duration(minutes: 1));
    await controller().refresh();
    expect(state().session, isNull);
    expect(state().notice, SessionNotice.sessionEnded);
  });

  test('login yang ditinggalkan dicabut dan tidak membuat verifier', () async {
    controller().selectCashier(Cashier.fromJson(siti));
    final pending = controller().submitPin(sitiPin);
    controller().backToCashiers();
    expect(await pending, isA<PinCancelled>());
    await controller().enrollment;
    await pumpEventQueue();
    expect(state().session, isNull);
    expect(h.server.to('auth/logout'), hasLength(1));
    h.server.down = true;
    expect(await enter(sitiPin), isA<PinOfflineDenied>());
  });

  test(
    'perangkat dicabut saat verifier dibuat tidak menyisakan data',
    () async {
      h.hasher.gate = Completer();
      controller().selectCashier(Cashier.fromJson(siti));
      expect(await controller().submitPin(sitiPin), isA<PinAccepted>());
      h.server.revoked = true;
      await controller().refresh();
      h.hasher.gate!.complete();
      await controller().enrollment;
      await pumpEventQueue();
      expect(state().device, isNull);
      expect(h.store.values, isEmpty);
    },
  );

  test('ganti kasir mengakhiri sesi di server', () async {
    await enter(sitiPin);
    controller().switchCashier();
    await pumpEventQueue();
    expect(state().session, isNull);
    expect(
      h.server.to('auth/logout').single.headers['Authorization'],
      'Bearer cashier-secret',
    );
  });

  test('token yang gagal disimpan tidak dianggap terhubung', () async {
    h = Harness()..store.failWrites = true;
    await launch();
    expect(await controller().pair('ABCD2345'), isA<PairNotSaved>());
    expect(state().device, isNull);
  });

  test('PIN lama ditolak offline setelah tablet tahu PIN diganti', () async {
    // Tidak sedang login saat PIN diganti.
    await enter(sitiPin);
    controller().switchCashier();
    h.server.pin = '9999';
    await controller().refresh();
    h.server.down = true;
    expect(await enter(sitiPin), isA<PinOfflineDenied>());
  });

  test('sesi offline berakhir jika PIN-nya sudah diganti di server', () async {
    await enter(sitiPin);
    controller().switchCashier();
    h.server.down = true;
    expect(await enter(sitiPin), isA<PinAccepted>());
    h.server.down = false;
    await controller().refresh();
    expect(state().session, isNotNull);
    h.server.pin = '9999';
    await controller().refresh();
    expect(state().session, isNull);
    expect(state().notice, SessionNotice.sessionEnded);
  });

  test('kasir yang dihapus selama verifier dibuat tidak mendapatnya', () async {
    h.hasher.gate = Completer();
    controller().selectCashier(Cashier.fromJson(siti));
    await controller().submitPin(sitiPin);
    h.server.cashiers = [budi];
    await controller().refresh();
    expect(state().notice, SessionNotice.cashierRemoved);
    h.hasher.gate!.complete();
    await controller().enrollment;
    h.server.down = true;
    expect(await enter(sitiPin), isA<PinOfflineDenied>());
  });

  test(
    'penghapusan yang gagal tidak menghidupkan tablet yang dicabut',
    () async {
      await enter(sitiPin);
      h.store.failDeletes = true;
      h.server.revoked = true;
      await controller().refresh();
      h.server.down = true;
      await launch();
      expect(state().device, isNull);
    },
  );

  test(
    'daftar kasir yang lebih lama dari login tidak membuang verifier',
    () async {
      final hold = h.server.holdCashiers = Completer();
      final poll = controller().refresh();
      await pumpEventQueue();
      h.server.pin = '9999';
      expect(await enter('9999'), isA<PinAccepted>());
      hold.complete();
      await poll;
      h.server.holdCashiers = null;
      controller().switchCashier();
      h.server.down = true;
      expect(await enter('9999'), isA<PinAccepted>());
    },
  );
}
