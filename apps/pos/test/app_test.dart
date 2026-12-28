import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simpul_pos/src/ui/app.dart';
import 'package:simpul_pos/src/ui/pairing_screen.dart';

import 'support/fakes.dart';

const tablet = Size(1280, 800);
const smallTablet = Size(1024, 600);
const phone = Size(360, 640);
const phoneLandscape = Size(640, 360);

void main() {
  late Harness h;
  setUp(() => h = Harness());

  Future<void> open(WidgetTester tester, {Size size = tablet}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    final container = h.launch();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SimpulPosApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Timer polling harus berhenti sebelum kerangka uji memeriksanya.
  Future<void> close(WidgetTester tester) async {
    final element = tester.element(find.byType(SimpulPosApp));
    final container = ProviderScope.containerOf(element);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  }

  Future<void> pair(WidgetTester tester, [String code = 'abcd-2345']) async {
    await tester.enterText(find.byType(TextField), code);
    await tester.ensureVisible(find.text('Hubungkan'));
    await tester.tap(find.text('Hubungkan'));
    await tester.pumpAndSettle();
  }

  Future<void> enterPin(WidgetTester tester, String pin) async {
    for (final digit in pin.split('')) {
      await tester.ensureVisible(find.text(digit));
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
  }

  Future<void> login(WidgetTester tester, [String pin = sitiPin]) async {
    await tester.tap(find.text('Siti Rahma'));
    await tester.pumpAndSettle();
    await enterPin(tester, pin);
  }

  test('kode pairing dinormalkan', () {
    expect(normalizePairingCode(' abcd - 23 45 '), 'ABCD2345');
  });

  testWidgets('pairing, pilih kasir, PIN, beranda, ganti kasir', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Hubungkan tablet'), findsOneWidget);
    await pair(tester);

    expect(find.text('Pilih kasir'), findsOneWidget);
    expect(find.text('Outlet Kemang'), findsOneWidget);
    expect(find.text('Kopi Senja · Kasir Depan'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);

    await login(tester);
    expect(find.text('Siti Rahma'), findsOneWidget);
    expect(
      find.text('Layar penjualan belum tersedia di versi ini.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Ganti kasir'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih kasir'), findsOneWidget);
    await close(tester);
  });

  testWidgets('pesan gagal pairing', (tester) async {
    await open(tester);
    await pair(tester, 'ABC');
    expect(find.textContaining('8 karakter'), findsOneWidget);
    expect(h.server.requests, isEmpty);

    await pair(tester, 'ZZZZ9999');
    expect(find.textContaining('kedaluwarsa'), findsOneWidget);

    h.server.overrides['devices/register'] = () =>
        problem(429, 'RATE_LIMITED', retryAfter: '90');
    await pair(tester);
    expect(find.textContaining('1 menit 30 detik'), findsOneWidget);

    h.server.overrides['devices/register'] = () =>
        problem(500, 'INTERNAL_ERROR');
    await pair(tester);
    expect(find.textContaining('Server sedang bermasalah'), findsOneWidget);

    h.server.down = true;
    await pair(tester);
    expect(find.textContaining('Periksa koneksi internet'), findsOneWidget);
    await close(tester);
  });

  testWidgets('daftar kasir kosong dan gagal dimuat', (tester) async {
    h.server.cashiers = [];
    await open(tester);
    await pair(tester);
    expect(find.text('Belum ada kasir di outlet ini'), findsOneWidget);
    await close(tester);

    h = Harness();
    h.server.overrides['devices/me/cashiers'] = () =>
        problem(500, 'INTERNAL_ERROR');
    await open(tester);
    await pair(tester);
    expect(find.text('Daftar kasir gagal dimuat'), findsOneWidget);
    expect(find.text('Server bermasalah'), findsOneWidget);
    h.server.overrides.clear();
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Siti Rahma'), findsOneWidget);
    await close(tester);
  });

  testWidgets('PIN disamarkan, dibatasi 4 sampai 6 digit', (tester) async {
    await open(tester);
    await pair(tester);
    await tester.tap(find.text('Siti Rahma'));
    await tester.pumpAndSettle();

    FilledButton submit() =>
        tester.widget(find.widgetWithText(FilledButton, 'Masuk'));
    for (final digit in ['1', '2', '3']) {
      await tester.tap(find.text(digit));
    }
    await tester.pump();
    expect(submit().onPressed, isNull);
    expect(find.bySemanticsLabel('3 digit dimasukkan'), findsOneWidget);
    for (final digit in ['4', '5', '6']) {
      await tester.tap(find.text(digit));
    }
    await tester.pump();
    await tester.tap(find.text('7'), warnIfMissed: false);
    await tester.pump();
    expect(find.bySemanticsLabel('6 digit dimasukkan'), findsOneWidget);
    expect(find.textContaining('123'), findsNothing);
    expect(submit().onPressed, isNotNull);
    await tester.tap(find.text('Hapus'));
    await tester.pump();
    expect(find.bySemanticsLabel('5 digit dimasukkan'), findsOneWidget);
    await close(tester);
  });

  testWidgets('PIN salah, lalu terkunci dengan hitung mundur', (tester) async {
    await open(tester);
    await pair(tester);
    await login(tester, '0000');
    expect(find.text('PIN salah. Coba lagi.'), findsOneWidget);
    expect(find.bySemanticsLabel('0 digit dimasukkan'), findsOneWidget);

    h.server.overrides['auth/pin-login'] = () =>
        problem(429, 'RATE_LIMITED', retryAfter: '5');
    await enterPin(tester, '0000');
    expect(find.textContaining('dalam 5 detik'), findsOneWidget);
    h.clock.advance(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('dalam 3 detik'), findsOneWidget);

    // Keluar masuk layar tidak menghapus kunci.
    await tester.tap(find.text('Pilih kasir lain'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siti Rahma'));
    await tester.pumpAndSettle();
    expect(find.textContaining('dalam 3 detik'), findsOneWidget);

    h.clock.advance(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Terlalu banyak'), findsNothing);
    h.server.overrides.clear();
    await enterPin(tester, sitiPin);
    expect(find.text('Ganti kasir'), findsOneWidget);
    await close(tester);
  });

  testWidgets('login offline setelah aplikasi dibuka ulang', (tester) async {
    await open(tester);
    await pair(tester);
    await login(tester);
    await close(tester);

    h.server.down = true;
    await open(tester);
    expect(find.text('Offline'), findsOneWidget);
    // Budi belum pernah masuk di tablet ini.
    expect(find.text('Harus masuk saat online'), findsOneWidget);
    await login(tester, '0000');
    expect(find.textContaining('Sisa 4 percobaan'), findsOneWidget);
    await enterPin(tester, sitiPin);
    expect(find.text('Tanpa internet'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);

    h.server.down = false;
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('Online'), findsOneWidget);
    expect(find.textContaining('Koneksi sudah kembali'), findsOneWidget);
    await close(tester);
  });

  testWidgets('perangkat dicabut saat di beranda', (tester) async {
    await open(tester);
    await pair(tester);
    await login(tester);
    h.server.revoked = true;
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('Hubungkan tablet'), findsOneWidget);
    expect(find.textContaining('dicabut dari back office'), findsOneWidget);
    await close(tester);
  });

  testWidgets('tombol kembali di layar PIN kembali ke daftar kasir', (
    tester,
  ) async {
    await open(tester);
    await pair(tester);
    await tester.tap(find.text('Siti Rahma'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Pilih kasir'), findsOneWidget);
    await close(tester);
  });

  for (final size in [tablet, smallTablet, phone, phoneLandscape]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('tidak meluap di $size, huruf ${scale}x', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        h.server.cashiers = [
          {...siti, 'full_name': 'Siti Rahma'},
          {'id': 'x', 'full_name': 'Raden Ayu Kusumaningrum Wijayakusuma Hadi'},
        ];
        await open(tester, size: size);
        await pair(tester, 'ZZZZ9999');
        await pair(tester);

        // Kasir tanpa verifier saat offline: petak dan pesan terpanjang.
        h.server.down = true;
        await tester.pump(const Duration(seconds: 15));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Siti Rahma'), 80);
        await tester.tap(find.text('Siti Rahma'));
        await tester.pumpAndSettle();
        await enterPin(tester, sitiPin);
        expect(find.textContaining('harus masuk saat online'), findsOneWidget);
        for (final label in ['5', 'Hapus', 'Masuk']) {
          final button = find.ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          );
          expect(tester.getSize(button).shortestSide, greaterThanOrEqualTo(48));
        }

        h.server.down = false;
        await enterPin(tester, sitiPin);
        expect(find.text('Ganti kasir'), findsOneWidget);
        await close(tester);
      });
    }
  }

  testWidgets('alamat server yang tidak aman ditampilkan sebagai kesalahan', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ConfigErrorApp(message: 'Alamat server harus memakai HTTPS.'),
    );
    expect(find.textContaining('HTTPS'), findsOneWidget);
  });

  testWidgets('kolom kode menolak karakter lain', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'ab!c_d 2-3');
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'abcd 2-3');
    await close(tester);
  });
}
